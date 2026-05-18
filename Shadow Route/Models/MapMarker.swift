import CoreLocation
import Foundation
import MapKit
import UIKit

/// Categories of map overlay sign supported by the app. Each kind has its own
/// styling so the user can identify warnings vs. resource points at a glance.
enum MapMarkerKind: String, CaseIterable, Identifiable, Sendable, Hashable {
    case construction
    case outdoorShade
    case indoorCool
    case waterDispenser

    var id: String { rawValue }

    /// Localized name (Traditional Chinese, matching TaipeiPASS style).
    var displayName: String {
        switch self {
        case .construction:     return "施工警示"
        case .outdoorShade:     return "戶外遮蔭點"
        case .indoorCool:       return "室內涼爽點"
        case .waterDispenser:   return "飲水機點位"
        }
    }

    /// Secondary English subtitle shown below the Chinese name in the layers
    /// sheet, kept consistent with the Cool Map and dig.taipei portals.
    var subtitleName: String {
        switch self {
        case .construction:     return "Construction warning"
        case .outdoorShade:     return "Outdoor shade & cooling"
        case .indoorCool:       return "Indoor cool spot"
        case .waterDispenser:   return "Water dispenser"
        }
    }

    /// SF Symbol used as the marker glyph.
    var symbolName: String {
        switch self {
        case .construction:     return "exclamationmark.triangle.fill"
        case .outdoorShade:     return "tree.fill"
        case .indoorCool:       return "snowflake"
        case .waterDispenser:   return "drop.fill"
        }
    }

    /// Background tint of the `MKMarkerAnnotationView`. Mirrors the green /
    /// blue / amber pin style shown in the TaipeiPASS reference screenshot.
    var tintColor: UIColor {
        switch self {
        case .construction:     return TaipeiTheme.secondaryUI    // #F5BA4B amber
        case .outdoorShade:     return TaipeiTheme.shadeGreenUI   // green pin
        case .indoorCool:       return TaipeiTheme.indoorUI       // indigo
        case .waterDispenser:   return TaipeiTheme.brandUI        // #5AB4C5 cyan-teal
        }
    }

    /// Glyph tint sitting on top of the marker tint.
    var glyphTintColor: UIColor {
        switch self {
        case .construction:     return .black
        default:                return .white
        }
    }

    /// Construction warnings should never be culled; cool spots use the default
    /// priority so MapKit can drop them at low zooms.
    var displayPriority: MKFeatureDisplayPriority {
        switch self {
        case .construction:     return .required
        default:                return .defaultLow
        }
    }

    /// Annotations sharing a clustering id will combine into a single bubble at
    /// low zooms. Construction warnings stay unclustered so they're always
    /// visible.
    var clusteringIdentifier: String? {
        switch self {
        case .construction:     return nil
        default:                return "cool.\(rawValue)"
        }
    }
}

/// A single map overlay point — the unified value used for every annotation
/// regardless of which feed it originated from.
struct MapMarker: Identifiable, Hashable, Sendable {
    let id: UUID
    let kind: MapMarkerKind
    let title: String
    let subtitle: String?
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension ConstructionSite {
    /// Promote a construction-site record into the unified map-marker type.
    func toMapMarker() -> MapMarker {
        MapMarker(
            id: id,
            kind: .construction,
            title: title,
            subtitle: subtitle,
            latitude: latitude,
            longitude: longitude
        )
    }
}
