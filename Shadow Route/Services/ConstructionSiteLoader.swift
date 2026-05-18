import Foundation

enum ConstructionSiteLoader {
    static func loadBundled() -> [ConstructionSite] {
        guard let url = Bundle.main.url(forResource: "construction_sites", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else {
            return []
        }
        do {
            return try JSONDecoder().decode([ConstructionSite].self, from: data)
        } catch {
            print("[ConstructionSiteLoader] Decode failed: \(error)")
            return []
        }
    }
}
