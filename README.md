# Shadow Route · 陰影路線

A Taipei walking-navigation iOS app that picks the **shadiest** among
several alternative walking routes between two points — using the actual
sun position at a chosen date/time and real building heights — then
overlays four kinds of city resource pins on top of Apple MapKit:

| Layer | Source |
| --- | --- |
| 🚧 Construction warnings (`施工警示`) | Bundled snapshot from [dig.taipei](https://dig.taipei/Tpdig/) |
| 🌳 Outdoor shade points (`戶外遮蔭點`) | [Taiwan MoE Cool Map](https://taiwancoolmap.moenv.gov.tw/CoolMap/zh-TW/Cool_GIS) |
| ❄️ Indoor cool spots (`室內涼爽點`) | Taiwan MoE Cool Map |
| 💧 Water dispensers (`飲水機點位`) | Taiwan MoE Cool Map |

The visible map is **Apple MapKit**. The sun/shade simulation runs
invisibly inside a hidden `WKWebView` using **Mapbox GL JS** (for building
geometry) + the **[ShadeMap](https://shademap.app) shadow simulator**.
Tap **出發** on the selected route to hand off to Apple Maps for
turn-by-turn walking navigation.

---

## Requirements

- **Xcode 16+** (project uses Swift 6 concurrency + `@Observable`)
- **iOS 17+** deployment target
- A free **Mapbox access token** — get one at <https://account.mapbox.com/access-tokens/>
- A free **ShadeMap API key** — request one at <https://shademap.app/about>

---

## ⚠️ API keys — read this first

The repository **does not include** working API tokens. Before the app
can compute shaded routes, you must paste your own keys into the project.

### Option 1 — Edit `Shadow_RouteApp.swift` (quickest)

Open `Shadow Route/Shadow_RouteApp.swift` and fill in the two empty
strings:

```swift
init() {
    // ⚠️ API KEYS REQUIRED — paste your own values below.
    let shadeMapKey = ""   // ← paste your ShadeMap key here
    let mapboxKey   = ""   // ← paste your Mapbox token here
    ...
}
```

These get persisted to `UserDefaults` on first launch.

> **Do not commit your keys back to git.** If you fork this repo, please
> scrub the strings before pushing, or move them into a `Secrets.swift`
> file that is already covered by `.gitignore`.

### Option 2 — Use the in-app Setup screen

Leave the two strings empty. On first launch the app will show a
`SetupView` with two `SecureField`s where you can paste the tokens
interactively; they're saved to `UserDefaults` the same way.

---

## Build & run

```sh
git clone https://github.com/Punicorn18/<repo-name>.git
cd <repo-name>
open "Shadow Route.xcodeproj"
```

In Xcode:

1. Select the **Shadow Route** scheme.
2. Choose any iOS Simulator (e.g. iPhone 16 Pro) or your own device.
3. ⌘R.

Optional — build an unsigned `.ipa` from the command line:

```sh
xcodebuild -project "Shadow Route.xcodeproj" \
  -scheme "Shadow Route" \
  -configuration Release -sdk iphoneos \
  -derivedDataPath /tmp/Build \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  build
```

---

## Project structure

```
Shadow Route/
├── Shadow_RouteApp.swift          # @main entry point + key bootstrap
├── ViewModels/
│   └── RouteSearchViewModel.swift # State, routes, layers, sun position
├── Views/
│   ├── HomeView.swift             # Map + search card + layers
│   ├── RouteMapView.swift         # UIViewRepresentable (MKMapView)
│   ├── RouteCardView.swift        # Bottom sheet + route cards + 出發 button
│   ├── SearchBarView.swift        # MKLocalSearchCompleter autocomplete
│   ├── SetupView.swift            # First-run API-key entry
│   └── Theme.swift                # TaipeiPASS-style design tokens + L10n
├── Models/
│   ├── MapMarker.swift            # Unified marker type + kinds
│   ├── ShadedRoute.swift          # MKRoute + shadeScore + segments
│   ├── RouteSegment.swift         # 2-point segment with isShaded flag
│   └── ConstructionSite.swift     # Bundled-data record
├── Services/
│   ├── RouteService.swift         # MKDirections walking routes
│   ├── ShadeMapBridge.swift       # Hidden WKWebView → Mapbox + ShadeMap
│   ├── CoolMapService.swift       # MoE Cool Map HTTP client (retries)
│   ├── CoolMapCache.swift         # Disk cache for the JSON above
│   ├── ConstructionSiteLoader.swift
│   └── LocationService.swift      # CLLocationManager wrapper
└── Resources/
    ├── ShadeMapBridge.html        # Hidden Mapbox + ShadeMap host page
    └── construction_sites.json    # Bundled fallback data
```

---

## How the shade calculation works

1. The user enters origin + destination via `MKLocalSearchCompleter`.
2. `RouteService.fetchRoutes` asks `MKDirections` for up to 3 alternate
   walking routes.
3. For each route, sample points are emitted every **15 m** along the
   `MKPolyline`.
4. Sample points are sent to a hidden 512×512 `WKWebView` running
   Mapbox GL JS + ShadeMap. The JS library uses the user's chosen date
   to compute the sun position, queries the visible Mapbox tile data
   for building footprints with heights, optionally consults the
   Terrarium DEM tiles on AWS Open Data for terrain, and returns one
   `0` (shade) / `1` (sun) value per point.
5. Each route gets a **shade score** (% of samples in shade). Routes
   are sorted descending; the shadiest is auto-selected.
6. Per-segment overlays (green = shaded, orange = sunny) are drawn on
   the visible MapKit map.

See `Services/ShadeMapBridge.swift` + `Resources/ShadeMapBridge.html`
for the bridge implementation.

---

## Data caching

The Cool Map JSON payloads (~3 MB combined) are persisted to
`~/Library/Caches/CoolMap/` after each successful fetch, using a
**stale-while-revalidate** pattern:

- **Cold launch (2nd onward):** decoded markers hydrate the map
  instantly from disk.
- **In parallel:** a fresh network request fires, with up to 3 retries
  and a 90 s per-request timeout to absorb the MoE server's occasional
  slowness.
- **On success:** cache + view-model are overwritten.
- **On failure:** cached markers stay rendered and a banner offers a
  retry button. The Layers sheet footer shows "上次更新：X 前" so the
  user knows the freshness.

---

## Acknowledgments

- **ShadeMap** — <https://shademap.app> · sun & shadow simulator library
- **Mapbox** — <https://mapbox.com> · used as the building-geometry source
- **Taiwan Ministry of Environment** — <https://taiwancoolmap.moenv.gov.tw>
- **Taipei City Government** — <https://dig.taipei>
- **Apple MapKit / Core Location** — base map, directions, geocoding
- **AWS Open Data — Terrain Tiles** — <https://registry.opendata.aws/terrain-tiles/>

---

## License

No license is currently attached. Treat the code as
**all-rights-reserved** until one is added. The bundled data files
remain subject to their original sources' terms of use.
