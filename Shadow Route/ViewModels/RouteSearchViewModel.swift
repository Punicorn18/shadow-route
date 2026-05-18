import SwiftUI
import MapKit

@Observable
final class RouteSearchViewModel {
    var origin: CLLocationCoordinate2D?
    var originName: String = "Current Location"
    var destination: MKMapItem?
    var selectedDate: Date = .now
    var routes: [ShadedRoute] = []
    var isLoading = false
    var selectedRouteID: UUID?
    var errorMessage: String?

    /// Construction-site warnings shown on the map. Loaded from the bundled
    /// `construction_sites.json` resource.
    var constructionSites: [ConstructionSite]

    /// Outdoor shade, indoor cool spots and water dispensers fetched from the
    /// Taiwan Ministry of Environment Cool Map platform.
    var coolMapMarkers: [MapMarker] = []

    /// Which sign kinds the user has currently enabled on the map.
    var visibleMarkerKinds: Set<MapMarkerKind> = Set(MapMarkerKind.allCases)

    var isLoadingConstructionSites = false
    var isLoadingCoolMapMarkers = false
    var constructionDataError: String?
    var coolMapDataError: String?

    /// Timestamp of the most recent successful Cool Map fetch (network or
    /// cache hydration). Surfaced in the layers sheet as "上次更新…".
    var coolMapLastUpdated: Date?

    var sunAzimuth: Double = 0
    var sunAltitude: Double = 0

    private let routeService = RouteService()
    private var shadeMapBridge: ShadeMapBridge?

    init(constructionSites: [ConstructionSite]? = nil) {
        self.constructionSites = constructionSites ?? ConstructionSiteLoader.loadBundled()
    }

    // MARK: - Marker layers

    /// All markers from every loaded source, regardless of visibility.
    var allMarkers: [MapMarker] {
        constructionSites.map { $0.toMapMarker() } + coolMapMarkers
    }

    /// Markers the map should currently render, filtered by the user toggles.
    var visibleMarkers: [MapMarker] {
        allMarkers.filter { visibleMarkerKinds.contains($0.kind) }
    }

    /// Count of markers per kind across all loaded sources.
    func markerCount(for kind: MapMarkerKind) -> Int {
        switch kind {
        case .construction:
            return constructionSites.count
        default:
            return coolMapMarkers.lazy.filter { $0.kind == kind }.count
        }
    }

    /// Flip a single kind on / off in the visibility set.
    func toggleKind(_ kind: MapMarkerKind, isOn: Bool) {
        if isOn {
            visibleMarkerKinds.insert(kind)
        } else {
            visibleMarkerKinds.remove(kind)
        }
    }

    /// Re-read the bundled `construction_sites.json` resource. Provided so the
    /// "Refresh all" control in the layers sheet has a no-op equivalent for the
    /// construction layer.
    func refreshConstructionSites() async {
        isLoadingConstructionSites = true
        constructionDataError = nil
        defer { isLoadingConstructionSites = false }

        let sites = ConstructionSiteLoader.loadBundled()
        if !sites.isEmpty {
            constructionSites = sites
        }
    }

    /// Hydrate `coolMapMarkers` from disk if we haven't loaded any yet and a
    /// cached payload exists. Cheap to call repeatedly — bails immediately
    /// once we have data in-memory. Designed to be invoked from `onAppear`
    /// alongside the network refresh so the user sees pins instantly while
    /// the live fetch races behind it.
    func hydrateCoolMapMarkersFromCache() async {
        guard coolMapMarkers.isEmpty else { return }

        async let cachedCool = CoolMapService.cachedCoolPoints()
        async let cachedWater = CoolMapService.cachedWaterDispensers()
        let (cool, water) = await (cachedCool, cachedWater)

        var hydrated: [MapMarker] = []
        if let cool { hydrated.append(contentsOf: cool) }
        if let water { hydrated.append(contentsOf: water) }

        guard !hydrated.isEmpty else { return }

        // Only commit if the network refresh hasn't beaten us to it.
        if coolMapMarkers.isEmpty {
            coolMapMarkers = hydrated
            coolMapLastUpdated = CoolMapCache.mostRecentUpdate()
            print("[RouteSearchViewModel] Hydrated \(hydrated.count) Cool Map markers from disk cache")
        }
    }

    /// Pull outdoor-shade, indoor-cool and water-dispenser points from the
    /// Ministry of Environment Cool Map platform. The two endpoints are
    /// fetched in parallel; partial success is kept on the model. Successful
    /// responses are also persisted to disk by `CoolMapService` so subsequent
    /// cold launches can hydrate instantly via
    /// `hydrateCoolMapMarkersFromCache()`.
    func refreshCoolMapMarkers() async {
        isLoadingCoolMapMarkers = true
        coolMapDataError = nil
        defer { isLoadingCoolMapMarkers = false }

        print("[RouteSearchViewModel] Refreshing Cool Map markers…")
        async let coolPoints = CoolMapService.fetchAllCoolPoints()
        async let waterPoints = CoolMapService.fetchWaterDispensers()

        var merged: [MapMarker] = []
        var failedLayers: [String] = []
        var anyLayerSucceeded = false

        do {
            let points = try await coolPoints
            merged.append(contentsOf: points)
            anyLayerSucceeded = true
            print("[RouteSearchViewModel] Cool points: \(points.count) loaded")
        } catch {
            failedLayers.append(L10n.coolMapLayerNameCoolPoints)
            print("[RouteSearchViewModel] Cool points fetch failed: \(error)")
            // Fall back to the most recently cached cool-point payload so a
            // transient outage doesn't blank the layer.
            if let cached = await CoolMapService.cachedCoolPoints() {
                merged.append(contentsOf: cached)
                print("[RouteSearchViewModel] Restored \(cached.count) cool points from cache")
            }
        }

        do {
            let points = try await waterPoints
            merged.append(contentsOf: points)
            anyLayerSucceeded = true
            print("[RouteSearchViewModel] Water dispensers: \(points.count) loaded")
        } catch {
            failedLayers.append(L10n.coolMapLayerNameWaterDispensers)
            print("[RouteSearchViewModel] Water dispenser fetch failed: \(error)")
            if let cached = await CoolMapService.cachedWaterDispensers() {
                merged.append(contentsOf: cached)
                print("[RouteSearchViewModel] Restored \(cached.count) water dispensers from cache")
            }
        }

        if !merged.isEmpty {
            coolMapMarkers = merged
            print("[RouteSearchViewModel] Total Cool Map markers in view-model: \(merged.count)")
        }
        if anyLayerSucceeded {
            coolMapLastUpdated = Date()
        } else if coolMapLastUpdated == nil {
            // Network failed and we never had a real update — try to surface
            // whatever the cache thinks "last updated" was.
            coolMapLastUpdated = CoolMapCache.mostRecentUpdate()
        }
        if !failedLayers.isEmpty {
            coolMapDataError = L10n.coolMapPartialFailure(
                failedLayers.joined(separator: "、")
            )
        }
    }

    var mapboxKey: String {
        UserDefaults.standard.string(forKey: "mapboxAPIKey") ?? ""
    }

    var shadeMapKey: String {
        UserDefaults.standard.string(forKey: "shademapAPIKey") ?? ""
    }

    var sunPositionText: String {
        guard sunAltitude > 0 else { return "Sun: below horizon" }

        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((sunAzimuth + 22.5).truncatingRemainder(dividingBy: 360) / 45)
        let dir = directions[index % 8]
        return "Sun: \(dir) at \(Int(sunAltitude))°"
    }

    func ensureBridge() {
        guard shadeMapBridge == nil else { return }
        let mk = mapboxKey
        let sk = shadeMapKey
        guard !mk.isEmpty, !sk.isEmpty else { return }
        shadeMapBridge = ShadeMapBridge(mapboxKey: mk, shadeMapKey: sk)
    }

    func findRoutes() async {
        guard let origin, let destination else {
            errorMessage = "Please set both origin and destination"
            return
        }

        ensureBridge()

        isLoading = true
        errorMessage = nil
        routes = []
        selectedRouteID = nil

        defer { isLoading = false }

        updateSunPosition()

        do {
            let mkRoutes = try await routeService.fetchRoutes(from: origin, to: destination)

            if mkRoutes.isEmpty {
                errorMessage = "No walking routes found"
                return
            }

            var shadedRoutes: [ShadedRoute] = []

            for mkRoute in mkRoutes {
                let sampled = routeService.samplePoints(along: mkRoute)

                var shadeResults: [Bool]

                if sunAltitude < 0 {
                    // Night: everything is shaded
                    shadeResults = Array(repeating: true, count: sampled.count)
                } else if let bridge = shadeMapBridge {
                    let points = sampled.map { coord in
                        ["lat": coord.latitude, "lng": coord.longitude]
                    }
                    // Wait a moment for bridge readiness on first call
                    try await Task.sleep(for: .seconds(1))
                    shadeResults = try await bridge.calculateShade(
                        points: points,
                        date: selectedDate
                    )
                } else {
                    // No bridge available, mark unknown as 50/50
                    shadeResults = Array(repeating: false, count: sampled.count)
                }

                let segments = buildSegments(coordinates: sampled, shadeValues: shadeResults)
                let shadedCount = shadeResults.filter { $0 }.count
                let score = sampled.isEmpty ? 0 : Double(shadedCount) / Double(shadeResults.count)

                shadedRoutes.append(ShadedRoute(
                    mkRoute: mkRoute,
                    shadeScore: score,
                    segments: segments
                ))
            }

            shadedRoutes.sort { $0.shadeScore > $1.shadeScore }
            routes = shadedRoutes
            selectedRouteID = shadedRoutes.first?.id

        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func buildSegments(
        coordinates: [CLLocationCoordinate2D],
        shadeValues: [Bool]
    ) -> [RouteSegment] {
        guard coordinates.count >= 2 else { return [] }

        var segments: [RouteSegment] = []
        let count = min(coordinates.count - 1, shadeValues.count)

        for i in 0..<count {
            segments.append(RouteSegment(
                startCoordinate: coordinates[i],
                endCoordinate: coordinates[i + 1],
                isShaded: shadeValues[i]
            ))
        }

        return segments
    }

    // MARK: - Solar Position (simplified algorithm)

    private func updateSunPosition() {
        guard let origin else { return }
        let (azimuth, altitude) = solarPosition(
            date: selectedDate,
            latitude: origin.latitude,
            longitude: origin.longitude
        )
        sunAzimuth = azimuth
        sunAltitude = altitude
    }

    /// Simplified solar position calculation
    private func solarPosition(
        date: Date,
        latitude: Double,
        longitude: Double
    ) -> (azimuth: Double, altitude: Double) {
        let calendar = Calendar(identifier: .gregorian)
        let dayOfYear = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let components = calendar.dateComponents(in: TimeZone(identifier: "UTC")!, from: date)
        let hour = Double(components.hour ?? 12)
        let minute = Double(components.minute ?? 0)
        let utcHours = hour + minute / 60.0

        let latRad = latitude * .pi / 180

        // Solar declination
        let declination = 23.45 * sin((360.0 / 365.0 * (dayOfYear - 81)) * .pi / 180)
        let decRad = declination * .pi / 180

        // Equation of time (minutes)
        let b = (360.0 / 365.0 * (dayOfYear - 81)) * .pi / 180
        let eot = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)

        // Solar time
        let solarTime = utcHours + longitude / 15.0 + eot / 60.0
        let hourAngle = (solarTime - 12.0) * 15.0
        let haRad = hourAngle * .pi / 180

        // Altitude
        let sinAlt = sin(latRad) * sin(decRad) + cos(latRad) * cos(decRad) * cos(haRad)
        let altitude = asin(sinAlt) * 180 / .pi

        // Azimuth
        let cosAz = (sin(decRad) - sin(latRad) * sinAlt) / (cos(latRad) * cos(altitude * .pi / 180))
        var azimuth = acos(max(-1, min(1, cosAz))) * 180 / .pi
        if hourAngle > 0 { azimuth = 360 - azimuth }

        return (azimuth, altitude)
    }
}
