import Foundation
import MapKit

struct ShadedRoute: Identifiable {
    let id = UUID()
    let mkRoute: MKRoute
    let shadeScore: Double
    let segments: [RouteSegment]

    var distance: CLLocationDistance {
        mkRoute.distance
    }

    var expectedTravelTime: TimeInterval {
        mkRoute.expectedTravelTime
    }

    var formattedDistance: String {
        let formatter = MKDistanceFormatter()
        formatter.unitStyle = .abbreviated
        return formatter.string(fromDistance: distance)
    }

    var formattedWalkTime: String {
        let minutes = Int(expectedTravelTime / 60)
        if minutes < 60 {
            return "\(minutes) min"
        }
        let hours = minutes / 60
        let remaining = minutes % 60
        return remaining > 0 ? "\(hours) hr \(remaining) min" : "\(hours) hr"
    }

    var shadePercentage: Int {
        Int(shadeScore * 100)
    }

    var scoreColor: String {
        switch shadePercentage {
        case 70...100: return "shadeGreen"
        case 40..<70: return "shadeYellow"
        default: return "shadeOrange"
        }
    }
}
