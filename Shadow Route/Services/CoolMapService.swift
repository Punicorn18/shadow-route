import CoreLocation
import Foundation

/// Pulls the three cool-spot layers from the Taiwan Ministry of Environment
/// **Cool Map** platform (`taiwancoolmap.moenv.gov.tw`).
///
/// The site backs two POST endpoints:
///
/// - `Service/ajax_AllPoint` returns every "outdoor shade" + "indoor cool"
///   point (≈8 000 rows, 2–3 MB). Records carry a `DatasetID` of either
///   `"室內"` (indoor) or any other string (treated as outdoor).
/// - `Service/ajax_WaterDispenser` returns every drinking-water dispenser
///   (≈2 700 rows, ~850 KB).
///
/// Both responses already use WGS84 lat/lng, so we can pin them on MapKit
/// without reprojection.
///
/// The endpoints are slow and occasionally drop sockets, so we use a dedicated
/// `URLSession` with generous timeouts plus an in-`post(...)` retry loop with
/// backoff. JSON parsing runs in a detached background task.
enum CoolMapService {
    static let allPointEndpoint = URL(
        string: "https://taiwancoolmap.moenv.gov.tw/CoolMap/Service/ajax_AllPoint"
    )!
    static let waterDispenserEndpoint = URL(
        string: "https://taiwancoolmap.moenv.gov.tw/CoolMap/Service/ajax_WaterDispenser"
    )!

    /// How many attempts the retry loop in `post(...)` makes before giving up.
    /// Each attempt gets the full per-request timeout configured on `session`.
    /// Explicitly `nonisolated` so the `nonisolated` `post(...)` callers and
    /// detached parsing tasks can read it without crossing actor boundaries.
    nonisolated static let maxAttempts = 3

    enum ServiceError: LocalizedError {
        case invalidResponse(Int)
        case decodingFailed
        case allRetriesFailed(label: String, attempts: Int, underlying: URLError)

        var errorDescription: String? {
            switch self {
            case .invalidResponse(let code):
                return "Cool Map server responded with HTTP \(code)."
            case .decodingFailed:
                return "Cool Map response could not be parsed."
            case let .allRetriesFailed(label, attempts, underlying):
                return "\(label) failed after \(attempts) attempts: \(underlying.localizedDescription)"
            }
        }
    }

    /// Shared session configured for the slow MoE endpoints. URLSession's
    /// default timeouts are too aggressive for a 2.5 MB synchronous payload
    /// streamed from Taiwan, especially during peak hours where the
    /// `ajax_AllPoint` endpoint has been observed to take 60–75 s.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        // 90 s per individual request (the slow endpoint frequently sits at
        // 30–60 s and we've seen excursions to ~75 s).
        config.timeoutIntervalForRequest = 90
        // 180 s overall ceiling per URLSessionTask — gives the retry loop
        // room to back off and try again without the session aborting us.
        config.timeoutIntervalForResource = 180
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    /// Fetch outdoor-shade + indoor-cool points (one combined call). On
    /// success the raw JSON body is persisted to `CoolMapCache` so the next
    /// cold launch can hydrate the map instantly while we refresh in the
    /// background.
    nonisolated static func fetchAllCoolPoints() async throws -> [MapMarker] {
        let data = try await post(to: allPointEndpoint, label: "AllPoint")
        CoolMapCache.store(data, for: .allPoint)
        return try await Task.detached(priority: .userInitiated) {
            try decodeCoolPoints(from: data)
        }.value
    }

    /// Fetch drinking-water dispenser points. Caches the raw JSON on success.
    nonisolated static func fetchWaterDispensers() async throws -> [MapMarker] {
        let data = try await post(to: waterDispenserEndpoint, label: "WaterDispenser")
        CoolMapCache.store(data, for: .waterDispenser)
        return try await Task.detached(priority: .userInitiated) {
            try decodeWaterDispensers(from: data)
        }.value
    }

    // MARK: - Cache hydration

    /// Decode the most recently cached `ajax_AllPoint` payload, if any. Runs
    /// the JSON work on a detached background task so cold-launch hydration
    /// never blocks the main thread.
    nonisolated static func cachedCoolPoints() async -> [MapMarker]? {
        guard let data = CoolMapCache.read(.allPoint) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            try? decodeCoolPoints(from: data)
        }.value
    }

    /// Decode the most recently cached `ajax_WaterDispenser` payload, if any.
    nonisolated static func cachedWaterDispensers() async -> [MapMarker]? {
        guard let data = CoolMapCache.read(.waterDispenser) else { return nil }
        return await Task.detached(priority: .userInitiated) {
            try? decodeWaterDispensers(from: data)
        }.value
    }

    // MARK: - Decoding

    private nonisolated static func decodeCoolPoints(from data: Data) throws -> [MapMarker] {
        guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw ServiceError.decodingFailed
        }

        var markers: [MapMarker] = []
        markers.reserveCapacity(entries.count)

        for entry in entries {
            guard
                let lat = (entry["Latitude"] as? NSNumber)?.doubleValue,
                let lng = (entry["Longitude"] as? NSNumber)?.doubleValue,
                CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lng))
            else { continue }

            let datasetID = (entry["DatasetID"] as? String) ?? ""
            let kind: MapMarkerKind = (datasetID == "室內") ? .indoorCool : .outdoorShade

            let placeName = (entry["PlaceName"] as? String)?.trimmingCharacters(in: .whitespaces)
                ?? "Cool spot"
            let coolingType = (entry["CoolingType"] as? String)?.trimmingCharacters(in: .whitespaces)
            let district = (entry["District"] as? String) ?? ""
            let city = (entry["City"] as? String) ?? ""
            let address = (entry["Address"] as? String) ?? ""

            var subtitleParts: [String] = []
            if let coolingType, !coolingType.isEmpty { subtitleParts.append(coolingType) }
            let locality = [city, district].filter { !$0.isEmpty }.joined()
            if !locality.isEmpty { subtitleParts.append(locality + address) }
            else if !address.isEmpty { subtitleParts.append(address) }

            markers.append(MapMarker(
                id: stableID(prefix: "cool", raw: entry["RecordID"]),
                kind: kind,
                title: placeName,
                subtitle: subtitleParts.isEmpty ? nil : subtitleParts.joined(separator: " — "),
                latitude: lat,
                longitude: lng
            ))
        }

        print("[CoolMapService] Decoded \(markers.count) cool-point markers")
        return markers
    }

    private nonisolated static func decodeWaterDispensers(from data: Data) throws -> [MapMarker] {
        guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw ServiceError.decodingFailed
        }

        var markers: [MapMarker] = []
        markers.reserveCapacity(entries.count)

        for entry in entries {
            guard
                let lat = (entry["Latitude"] as? NSNumber)?.doubleValue,
                let lng = (entry["Longitude"] as? NSNumber)?.doubleValue,
                CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lng))
            else { continue }

            let name = (entry["Name"] as? String)?.trimmingCharacters(in: .whitespaces)
                ?? "Water dispenser"
            let county = (entry["County"] as? String) ?? ""
            let area = (entry["Area"] as? String) ?? ""
            let placeType = (entry["PlaceType"] as? String) ?? ""
            let address = (entry["Address"] as? String) ?? ""

            var subtitleParts: [String] = []
            if !placeType.isEmpty { subtitleParts.append(placeType) }
            let locality = [county, area].filter { !$0.isEmpty }.joined()
            if !locality.isEmpty { subtitleParts.append(locality + address) }
            else if !address.isEmpty { subtitleParts.append(address) }

            markers.append(MapMarker(
                id: stableID(prefix: "water", raw: entry["SerialNumber"]),
                kind: .waterDispenser,
                title: name,
                subtitle: subtitleParts.isEmpty ? nil : subtitleParts.joined(separator: " — "),
                latitude: lat,
                longitude: lng
            ))
        }

        print("[CoolMapService] Decoded \(markers.count) water-dispenser markers")
        return markers
    }

    // MARK: - Networking

    /// POST `{}` to the given Cool Map endpoint and return the raw response
    /// body. Retries transient network failures (timeouts, dropped sockets,
    /// DNS, etc.) up to `maxAttempts` times with linear backoff, since the
    /// MoE endpoints have been observed to time out under load.
    private nonisolated static func post(to url: URL, label: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // The server hangs without a JSON body — sending `{}` is what the
        // official Cool Map web client does and what the API expects.
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json;charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "https://taiwancoolmap.moenv.gov.tw/CoolMap/zh-TW/Cool_GIS",
            forHTTPHeaderField: "Referer"
        )

        var lastNetworkError: URLError?

        for attempt in 1...maxAttempts {
            let start = Date()
            print("[CoolMapService] POST \(label) → attempt \(attempt)/\(maxAttempts)")

            do {
                let (data, response) = try await session.data(for: request)
                let elapsed = Date().timeIntervalSince(start)

                if let http = response as? HTTPURLResponse {
                    print("[CoolMapService] \(label) HTTP \(http.statusCode) · \(data.count) bytes · \(String(format: "%.1f", elapsed))s")
                    guard (200..<300).contains(http.statusCode) else {
                        // 5xx is technically transient, but most server-side
                        // errors here aren't going to be cured by a retry. Bail
                        // and surface the status code.
                        throw ServiceError.invalidResponse(http.statusCode)
                    }
                } else {
                    print("[CoolMapService] \(label) completed in \(String(format: "%.1f", elapsed))s, \(data.count) bytes (non-HTTP response)")
                }
                return data
            } catch let error as URLError where isRetryable(error) {
                let elapsed = Date().timeIntervalSince(start)
                lastNetworkError = error
                print("[CoolMapService] \(label) attempt \(attempt) failed after \(String(format: "%.1f", elapsed))s: \(error.code.rawValue) \(error.localizedDescription)")

                if attempt < maxAttempts {
                    // Linear backoff: 1.5 s, 3.0 s. Total worst-case wall time
                    // for AllPoint = 3 × 90 s + 1.5 + 3 = ~275 s, but the
                    // common case finishes on attempt 1 or 2 well under 60 s.
                    let backoffSeconds = Double(attempt) * 1.5
                    print("[CoolMapService] \(label) backing off \(backoffSeconds)s before retry…")
                    try? await Task.sleep(nanoseconds: UInt64(backoffSeconds * 1_000_000_000))
                }
            }
        }

        let underlying = lastNetworkError ?? URLError(.timedOut)
        throw ServiceError.allRetriesFailed(label: label, attempts: maxAttempts, underlying: underlying)
    }

    /// URLError codes worth retrying on. Permanent failures (bad URL, cancelled,
    /// unsupported scheme, etc.) are left to propagate.
    private nonisolated static func isRetryable(_ error: URLError) -> Bool {
        switch error.code {
        case .timedOut,
             .networkConnectionLost,
             .notConnectedToInternet,
             .cannotConnectToHost,
             .cannotFindHost,
             .dnsLookupFailed,
             .resourceUnavailable,
             .secureConnectionFailed:
            return true
        default:
            return false
        }
    }

    /// Build a deterministic UUID per upstream record so successive refreshes
    /// don't churn the map's annotation diffing.
    private nonisolated static func stableID(prefix: String, raw: Any?) -> UUID {
        let seed: String
        switch raw {
        case let string as String:
            seed = "\(prefix):\(string)"
        case let number as NSNumber:
            seed = "\(prefix):\(number.stringValue)"
        default:
            return UUID()
        }
        return UUID.fromSeed(seed)
    }
}

private extension UUID {
    /// Map a string deterministically onto a UUID using the first 16 bytes of
    /// its UTF-8 representation, zero-padded. Pure local utility — does not
    /// need to be cryptographically strong, just stable across runs.
    nonisolated static func fromSeed(_ seed: String) -> UUID {
        var bytes = Array(seed.utf8)
        if bytes.count < 16 {
            bytes.append(contentsOf: Array(repeating: 0, count: 16 - bytes.count))
        } else if bytes.count > 16 {
            bytes = Array(bytes.prefix(16))
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
