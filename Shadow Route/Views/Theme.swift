import SwiftUI
import UIKit

/// Design tokens distilled from the official TaipeiPASS (台北通) style guide:
/// a primary cyan-teal (`#5AB4C5`), warm secondary amber (`#F5BA4B`),
/// grayscale neutrals (`#0B0D0E`, `#738995`), error red (`#D45251`), plus
/// a typography scale anchored on SemiBold (600) headings.
enum TaipeiTheme {
    // MARK: - Brand palette (matches the style guide hex codes)

    /// `primary500` — `#5AB4C5`. Brand color, primary buttons, active states.
    static let brand = Color(red: 0.353, green: 0.706, blue: 0.773)

    /// Slightly darker version of the primary, used for pressed states and
    /// strong foreground text on the brand-tinted surfaces.
    static let brandDark = Color(red: 0.247, green: 0.561, blue: 0.627)

    /// Light tint of the brand for selected-row fills, info chips and pill
    /// chip "off" states.
    static let brandTint = Color(red: 0.882, green: 0.945, blue: 0.961)

    /// `secondary500` — `#F5BA4B`. Warm amber, used for caution, the sun chip
    /// and the construction-warning marker.
    static let secondary = Color(red: 0.961, green: 0.729, blue: 0.294)

    /// `red500` — `#D45251`. Error and destructive messages.
    static let error = Color(red: 0.831, green: 0.322, blue: 0.318)

    // MARK: - Resource-marker accents (mirrors the green/blue pins in the
    // reference screenshot).

    /// Green used for "outdoor shade & cooling" markers.
    static let shadeGreen = Color(red: 0.357, green: 0.706, blue: 0.439)
    /// Indigo used for "indoor cool spot" markers — keeps them distinct from
    /// the primary cyan-teal.
    static let indoor = Color(red: 0.353, green: 0.471, blue: 0.773)
    /// A subdued steel-blue used for night/moon icons.
    static let night = Color(red: 0.36, green: 0.40, blue: 0.72)

    // MARK: - Grayscale (style guide neutrals)

    /// `grayscale950` — `#0B0D0E`. Headlines and primary body text.
    static let textPrimary = Color(red: 0.043, green: 0.051, blue: 0.055)
    /// `grayscale500` — `#738995`. Hints, disabled text, secondary captions.
    static let textSecondary = Color(red: 0.451, green: 0.537, blue: 0.584)

    // MARK: - Surfaces

    static let surface = Color.white
    static let surfaceSecondary = Color(.secondarySystemBackground)
    static let surfaceTertiary = Color(.tertiarySystemBackground)
    static let divider = Color(red: 0.88, green: 0.91, blue: 0.93)

    // MARK: - UIKit bridges (for MKMarkerAnnotationView)

    static let brandUI = UIColor(red: 0.353, green: 0.706, blue: 0.773, alpha: 1.0)
    static let secondaryUI = UIColor(red: 0.961, green: 0.729, blue: 0.294, alpha: 1.0)
    static let shadeGreenUI = UIColor(red: 0.357, green: 0.706, blue: 0.439, alpha: 1.0)
    static let indoorUI = UIColor(red: 0.353, green: 0.471, blue: 0.773, alpha: 1.0)

    // MARK: - Typography (style-guide pixel sizes / weights)

    enum Typography {
        static let h1        = Font.system(size: 36, weight: .semibold)
        static let h2        = Font.system(size: 24, weight: .semibold)
        static let title     = Font.system(size: 18, weight: .semibold)
        static let h3        = Font.system(size: 16, weight: .semibold)
        static let h3Regular = Font.system(size: 16, weight: .regular)
        static let body      = Font.system(size: 14, weight: .regular)
        static let caption   = Font.system(size: 12, weight: .semibold)
    }
}

/// Bilingual strings used throughout the UI. Traditional Chinese is treated
/// as the primary label, with English kept as a smaller subtitle.
enum L10n {
    // App bar
    static let appBarTitle = "陰影路線"
    static let appBarSubtitle = "Walk Shady in Taipei"

    // Search card
    static let originPlaceholder = "您的位置"
    static let destinationPlaceholder = "輸入目的地"
    static let goButton = "出發"
    static let goSubtitle = "Go"

    static let todayPrefix = "今天"

    // Sun
    static let sunBelowHorizon = "太陽：地平線下"
    static func sunDirection(_ chineseDir: String, _ altitude: Int) -> String {
        "太陽：\(chineseDir) \(altitude)°"
    }

    // Route results
    static let routesTitle = "推薦路線"
    static let routesSubtitle = "Recommended walks"
    static let shadiestBadge = "最蔭涼"
    static let shadedSuffix = "% 樹蔭"
    static func routeRank(_ n: Int) -> String { "路線 \(n)" }

    // Loading / errors
    static let loadingRoutes = "路線計算中…"
    static let datePickerTitle = "您預計何時出發？"
    static let datePickerLabel = "選擇日期與時間"
    static let done = "完成"

    // Layers
    static let layersTitle = "圖層"
    static let layersSheetSection = "Map signs · 圖層套疊"
    static let filterRowTitle = "圖層選擇"
    static let layersFooter = "施工警示資料來自臺北市道路挖掘管理中心 (dig.taipei)；涼適點與飲水機來自環境部抗高溫涼適地圖。"
    static let refreshAll = "重新載入全部圖層"
    static let refreshing = "重新整理中…"

    static let noPointsLoaded = "尚未載入"
    static func pointsOnMap(_ count: Int) -> String { "\(count) 個" }

    // Sticky "Start walking" call-to-action shown once a route is selected.
    static let startWalkingChinese = "出發"
    static let startWalkingSubtitle = "於 Apple Maps 開始步行導航"

    // Cool Map fetch error messages, surfaced in the floating banner.
    static let coolMapLayerNameCoolPoints = "涼適地點"
    static let coolMapLayerNameWaterDispensers = "飲水機"
    static func coolMapPartialFailure(_ layers: String) -> String {
        "無法更新\(layers) — 請稍後重試。"
    }

    // "Last updated" timestamp surfaced in the Layers sheet footer.
    static func coolMapLastUpdated(_ relative: String) -> String {
        "上次更新：\(relative)"
    }
    static let coolMapLastUpdatedNever = "上次更新：尚未載入"
}

/// Helper translating an English compass direction to the Taipei-style
/// Traditional Chinese label used in the sun-position chip.
func chineseDirection(for english: String) -> String {
    switch english {
    case "N":  return "北"
    case "NE": return "東北"
    case "E":  return "東"
    case "SE": return "東南"
    case "S":  return "南"
    case "SW": return "西南"
    case "W":  return "西"
    case "NW": return "西北"
    default:   return english
    }
}
