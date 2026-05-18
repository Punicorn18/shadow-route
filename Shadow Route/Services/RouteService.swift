import MapKit

struct RouteService {

    func fetchRoutes(
        from origin: CLLocationCoordinate2D,
        to destination: MKMapItem
    ) async throws -> [MKRoute] {
        let request = MKDirections.Request()
        let originLocation = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        request.source = MKMapItem(location: originLocation, address: nil)
        request.destination = destination
        request.transportType = .walking
        request.requestsAlternateRoutes = true

        let directions = MKDirections(request: request)
        let response = try await directions.calculate()
        return response.routes
    }

    func samplePoints(
        along route: MKRoute,
        every interval: CLLocationDistance = 15
    ) -> [CLLocationCoordinate2D] {
        let polyline = route.polyline
        let pointCount = polyline.pointCount
        guard pointCount >= 2 else { return [] }

        let mapPoints = polyline.points()
        var sampled: [CLLocationCoordinate2D] = []
        var accumulated: CLLocationDistance = 0

        sampled.append(mapPoints[0].coordinate)

        for i in 1..<pointCount {
            let prev = mapPoints[i - 1]
            let curr = mapPoints[i]
            let segmentDistance = prev.distance(to: curr)

            let remaining = interval - accumulated

            if segmentDistance < remaining {
                accumulated += segmentDistance
                continue
            }

            var offset = remaining
            while offset <= segmentDistance {
                let fraction = offset / segmentDistance
                let lat = prev.coordinate.latitude
                    + fraction * (curr.coordinate.latitude - prev.coordinate.latitude)
                let lng = prev.coordinate.longitude
                    + fraction * (curr.coordinate.longitude - prev.coordinate.longitude)
                sampled.append(CLLocationCoordinate2D(latitude: lat, longitude: lng))
                offset += interval
            }

            accumulated = segmentDistance - (offset - interval)
        }

        let lastCoord = mapPoints[pointCount - 1].coordinate
        if let lastSampled = sampled.last,
           CLLocation(latitude: lastSampled.latitude, longitude: lastSampled.longitude)
            .distance(from: CLLocation(latitude: lastCoord.latitude, longitude: lastCoord.longitude)) > 1 {
            sampled.append(lastCoord)
        }

        return sampled
    }
}
