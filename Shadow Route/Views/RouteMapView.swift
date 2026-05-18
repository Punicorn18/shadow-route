import SwiftUI
import MapKit

final class ShadePolyline: MKPolyline {
    var isShaded: Bool = true
    var isSelected: Bool = true
}

/// Annotation backed by a `MapMarker`. The associated kind drives all styling
/// inside the coordinator's `viewFor` callback.
final class KindedAnnotation: MKPointAnnotation {
    let kind: MapMarkerKind
    let markerID: UUID

    init(marker: MapMarker) {
        self.kind = marker.kind
        self.markerID = marker.id
        super.init()
        coordinate = marker.coordinate
        title = marker.title
        subtitle = marker.subtitle
    }
}

struct RouteMapView: UIViewRepresentable {
    @Environment(RouteSearchViewModel.self) private var viewModel

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.pointOfInterestFilter = .includingAll
        mapView.mapType = .standard
        mapView.showsBuildings = true
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let selectedID = viewModel.selectedRouteID
        let routes = viewModel.routes
        let markers = viewModel.visibleMarkers

        let routesChanged = context.coordinator.lastRouteIDs != routes.map(\.id)
            || context.coordinator.lastSelectedID != selectedID

        let markerSignature = markerSignature(for: markers)
        let markersChanged = context.coordinator.lastMarkerSignature != markerSignature

        guard routesChanged || markersChanged else { return }

        if markersChanged {
            context.coordinator.lastMarkerSignature = markerSignature

            for ann in mapView.annotations where ann is KindedAnnotation {
                mapView.removeAnnotation(ann)
            }
            for marker in markers {
                mapView.addAnnotation(KindedAnnotation(marker: marker))
            }
        }

        guard routesChanged else { return }

        context.coordinator.lastRouteIDs = routes.map(\.id)
        context.coordinator.lastSelectedID = selectedID

        mapView.removeOverlays(mapView.overlays)

        guard !routes.isEmpty else { return }

        // Draw unselected routes first (behind), then selected on top
        let sorted = routes.sorted { $0.id != selectedID && $1.id == selectedID }

        for route in sorted {
            let isSelected = route.id == selectedID
            for segment in route.segments {
                var coords = [segment.startCoordinate, segment.endCoordinate]
                let polyline = ShadePolyline(coordinates: &coords, count: 2)
                polyline.isShaded = segment.isShaded
                polyline.isSelected = isSelected
                mapView.addOverlay(polyline, level: .aboveRoads)
            }
        }

        // Fit to show all routes
        var combined = MKMapRect.null
        for route in routes {
            combined = combined.union(route.mkRoute.polyline.boundingMapRect)
        }
        if !combined.isNull {
            let insets = UIEdgeInsets(top: 200, left: 50, bottom: 350, right: 50)
            mapView.setVisibleMapRect(combined, edgePadding: insets, animated: true)
        }
    }

    /// Cheap signature of the currently-visible markers used to skip work when
    /// nothing changed between SwiftUI updates.
    private func markerSignature(for markers: [MapMarker]) -> Int {
        var hasher = Hasher()
        hasher.combine(markers.count)
        for marker in markers {
            hasher.combine(marker.id)
            hasher.combine(marker.kind)
        }
        return hasher.finalize()
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        static let shadedColor = UIColor(red: 0.176, green: 0.416, blue: 0.310, alpha: 1)
        static let sunnyColor = UIColor(red: 0.906, green: 0.435, blue: 0.318, alpha: 1)

        var lastRouteIDs: [UUID] = []
        var lastSelectedID: UUID?
        var lastMarkerSignature: Int = 0
        var didSetInitialRegion = false

        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }

            if let cluster = annotation as? MKClusterAnnotation {
                return makeClusterView(for: cluster, in: mapView)
            }

            guard let kinded = annotation as? KindedAnnotation else { return nil }
            return makeMarkerView(for: kinded, in: mapView)
        }

        private func makeMarkerView(for annotation: KindedAnnotation, in mapView: MKMapView) -> MKAnnotationView {
            let reuseID = "kinded.\(annotation.kind.rawValue)"
            let marker = mapView.dequeueReusableAnnotationView(withIdentifier: reuseID) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: reuseID)

            marker.annotation = annotation
            marker.canShowCallout = true
            marker.markerTintColor = annotation.kind.tintColor
            marker.glyphTintColor = annotation.kind.glyphTintColor
            marker.glyphImage = UIImage(systemName: annotation.kind.symbolName)
            marker.displayPriority = annotation.kind.displayPriority
            marker.collisionMode = .circle
            marker.clusteringIdentifier = annotation.kind.clusteringIdentifier
            return marker
        }

        private func makeClusterView(for cluster: MKClusterAnnotation, in mapView: MKMapView) -> MKAnnotationView {
            // All members of a cluster share a kind (we cluster per-kind).
            let kind: MapMarkerKind = (cluster.memberAnnotations.first as? KindedAnnotation)?.kind
                ?? .outdoorShade

            let reuseID = "cluster.\(kind.rawValue)"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseID) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: cluster, reuseIdentifier: reuseID)

            view.annotation = cluster
            view.markerTintColor = kind.tintColor
            view.glyphTintColor = kind.glyphTintColor
            view.glyphText = "\(cluster.memberAnnotations.count)"
            view.displayPriority = kind.displayPriority
            view.collisionMode = .circle
            return view
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard !didSetInitialRegion else { return }
            didSetInitialRegion = true
            let region = MKCoordinateRegion(
                center: userLocation.coordinate,
                latitudinalMeters: 2000,
                longitudinalMeters: 2000
            )
            mapView.setRegion(region, animated: false)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? ShadePolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }

            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = polyline.isShaded
                ? Self.shadedColor.withAlphaComponent(polyline.isSelected ? 1.0 : 0.3)
                : Self.sunnyColor.withAlphaComponent(polyline.isSelected ? 1.0 : 0.3)
            renderer.lineWidth = polyline.isSelected ? 7 : 4
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }
    }
}
