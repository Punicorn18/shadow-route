import SwiftUI

@main
struct Shadow_RouteApp: App {
    @State private var viewModel = RouteSearchViewModel()
    @State private var locationService = LocationService()

    init() {
        // ⚠️ API KEYS REQUIRED — see README.md for setup instructions.
        //
        // Paste your own ShadeMap and Mapbox tokens into the two strings below.
        // The first launch will use whatever you put here; subsequent launches
        // read the persisted value from UserDefaults, so you only have to set
        // them once. Leave both empty to be prompted by the in-app `SetupView`.
        //
        //   • ShadeMap key:  free at https://shademap.app/about
        //   • Mapbox token:  free at https://account.mapbox.com/access-tokens/
        let shadeMapKey = "" // TODO: paste your ShadeMap key here
        let mapboxKey   = "" // TODO: paste your Mapbox token here

        let defaults = UserDefaults.standard
        if defaults.string(forKey: "shademapAPIKey")?.isEmpty != false,
           !shadeMapKey.isEmpty {
            defaults.set(shadeMapKey, forKey: "shademapAPIKey")
        }
        if defaults.string(forKey: "mapboxAPIKey")?.isEmpty != false,
           !mapboxKey.isEmpty {
            defaults.set(mapboxKey, forKey: "mapboxAPIKey")
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(viewModel)
                .environment(locationService)
        }
    }
}
