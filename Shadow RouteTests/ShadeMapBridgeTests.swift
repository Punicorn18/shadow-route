import XCTest
@testable import Shadow_Route

final class ShadeMapBridgeTests: XCTestCase {

    @MainActor
    func testBridgeWith10HardcodedPoints() async throws {
        // Points along Market Street, San Francisco
        let points: [[String: Double]] = [
            ["lat": 37.7749, "lng": -122.4194],
            ["lat": 37.7750, "lng": -122.4185],
            ["lat": 37.7751, "lng": -122.4176],
            ["lat": 37.7752, "lng": -122.4167],
            ["lat": 37.7753, "lng": -122.4158],
            ["lat": 37.7754, "lng": -122.4149],
            ["lat": 37.7755, "lng": -122.4140],
            ["lat": 37.7756, "lng": -122.4131],
            ["lat": 37.7757, "lng": -122.4122],
            ["lat": 37.7758, "lng": -122.4113],
        ]

        // Replace with real keys for integration testing
        let mapboxKey = ProcessInfo.processInfo.environment["MAPBOX_API_KEY"] ?? "YOUR_MAPBOX_KEY"
        let shadeMapKey = ProcessInfo.processInfo.environment["SHADEMAP_API_KEY"] ?? "YOUR_SHADEMAP_KEY"

        let bridge = ShadeMapBridge(mapboxKey: mapboxKey, shadeMapKey: shadeMapKey)

        // Wait for bridge to become ready (HTML load + key injection)
        try await Task.sleep(for: .seconds(3))

        let date = Date()
        let results = try await bridge.calculateShade(points: points, date: date)

        print("=== ShadeMapBridge Test Results ===")
        print("Date: \(date)")
        print("Points tested: \(points.count)")
        print("Results count: \(results.count)")
        for (i, shaded) in results.enumerated() {
            let coord = points[i]
            print("  Point \(i): (\(coord["lat"]!), \(coord["lng"]!)) -> \(shaded ? "SHADE" : "SUN")")
        }
        let shadedCount = results.filter { $0 }.count
        print("Shade score: \(shadedCount)/\(results.count) (\(Int(Double(shadedCount) / Double(results.count) * 100))%)")
        print("===================================")

        XCTAssertEqual(results.count, 10, "Expected 10 shade results, got \(results.count)")
    }
}
