import WebKit
import Foundation

enum ShadeMapError: Error, LocalizedError {
    case bridgeNotReady
    case javaScriptError(String)
    case timeout
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .bridgeNotReady: return "ShadeMap bridge is not ready"
        case .javaScriptError(let msg): return "JavaScript error: \(msg)"
        case .timeout: return "ShadeMap calculation timed out"
        case .invalidResponse: return "Invalid response from ShadeMap"
        }
    }
}

@MainActor
final class ShadeMapBridge: NSObject {
    private var webView: WKWebView!
    private var continuation: CheckedContinuation<[Bool], any Error>?
    private var isReady = false
    private let mapboxKey: String
    private let shadeMapKey: String

    init(mapboxKey: String, shadeMapKey: String) {
        self.mapboxKey = mapboxKey
        self.shadeMapKey = shadeMapKey
        super.init()
        setupWebView()
    }

    private func setupWebView() {
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()
        contentController.add(self, name: "shadeResult")
        contentController.add(self, name: "shadeError")
        config.userContentController = contentController
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 512, height: 512), configuration: config)
        webView.isHidden = true

        attachToWindow()
        loadBridgeHTML()
    }

    private func attachToWindow() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else { return }
        window.addSubview(webView)
    }

    private func loadBridgeHTML() {
        guard let htmlURL = Bundle.main.url(forResource: "ShadeMapBridge", withExtension: "html") else {
            print("[ShadeMapBridge] ShadeMapBridge.html not found in bundle")
            return
        }

        webView.navigationDelegate = self
        webView.loadFileURL(htmlURL, allowingReadAccessTo: htmlURL.deletingLastPathComponent())
    }

    func calculateShade(points: [[String: Double]], date: Date) async throws -> [Bool] {
        guard isReady else { throw ShadeMapError.bridgeNotReady }

        let pointsData = try JSONSerialization.data(withJSONObject: points)
        let pointsJSON = String(data: pointsData, encoding: .utf8)!
        let isoDate = ISO8601DateFormatter().string(from: date)

        let escaped = pointsJSON
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")

        return try await withThrowingTaskGroup(of: [Bool].self) { group in
            group.addTask { @MainActor in
                try await withCheckedThrowingContinuation { continuation in
                    self.continuation = continuation
                    let js = "calculateRouteShade('\(escaped)', '\(isoDate)')"
                    self.webView.evaluateJavaScript(js) { result, error in
                        if let error {
                            let msg = error.localizedDescription
                            if !msg.contains("unsupported") {
                                if self.continuation != nil {
                                    self.continuation = nil
                                    continuation.resume(throwing: ShadeMapError.javaScriptError(msg))
                                }
                            }
                        }
                    }
                }
            }

            group.addTask { @MainActor in
                try await Task.sleep(for: .seconds(30))
                if self.continuation != nil {
                    self.continuation?.resume(throwing: ShadeMapError.timeout)
                    self.continuation = nil
                }
                throw ShadeMapError.timeout
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }
}

extension ShadeMapBridge: WKNavigationDelegate {
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            let js = "setApiKeys('\(mapboxKey)', '\(shadeMapKey)');"
            do {
                try await webView.evaluateJavaScript(js)
                self.isReady = true
                print("[ShadeMapBridge] Ready")
            } catch {
                print("[ShadeMapBridge] Key injection error: \(error)")
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        print("[ShadeMapBridge] Navigation failed: \(error)")
    }
}

extension ShadeMapBridge: WKScriptMessageHandler {
    nonisolated func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        Task { @MainActor in
            switch message.name {
            case "shadeResult":
                guard let jsonString = message.body as? String,
                      let data = jsonString.data(using: .utf8),
                      let values = try? JSONSerialization.jsonObject(with: data) as? [Int] else {
                    continuation?.resume(throwing: ShadeMapError.invalidResponse)
                    continuation = nil
                    return
                }
                let boolValues = values.map { $0 == 0 }
                continuation?.resume(returning: boolValues)
                continuation = nil

            case "shadeError":
                let errorMsg = (message.body as? String) ?? "Unknown JS error"
                continuation?.resume(throwing: ShadeMapError.javaScriptError(errorMsg))
                continuation = nil

            default:
                break
            }
        }
    }
}
