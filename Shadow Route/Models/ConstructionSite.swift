import CoreLocation
import Foundation

struct ConstructionSite: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var subtitle: String?
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
