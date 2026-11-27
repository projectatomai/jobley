import SwiftUI
import WebKit
import JobsleyKit

/// The result from jobsley.ai/app/turnstile/ (PRD "Turnstile from the apps").
public enum TurnstileResult: Equatable, Sendable {
    case token(String)
    case notNeeded
    case expired
    case error(String)
}

/// Loads the site's small Turnstile page in a web view. The page posts to the `turnstile` script
/// message handler; tokens are single use, so each submit gets a fresh one.
public struct TurnstileView: View {
    let page: URL
    let onResult: (TurnstileResult) -> Void

    public init(page: URL, onResult: @escaping (TurnstileResult) -> Void) {
        self.page = page; self.onResult = onResult
    }

    public var body: some View {
        TurnstileWebView(page: page, onResult: onResult)
            .frame(height: 90)
            .accessibilityLabel("Checking you're a person")
    }
}

final class TurnstileBridge: NSObject, WKScriptMessageHandler {
    var onResult: (TurnstileResult) -> Void
    init(onResult: @escaping (TurnstileResult) -> Void) { self.onResult = onResult }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        let result: TurnstileResult
        switch type {
        case "token": result = .token(body["token"] as? String ?? "")
        case "not_needed": result = .notNeeded
        case "expired": result = .expired
        default: result = .error(body["message"] as? String ?? "The check did not load.")
        }
        DispatchQueue.main.async { self.onResult(result) }
    }

    static func makeWebView(page: URL, bridge: TurnstileBridge) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(bridge, name: "turnstile")
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        #if os(iOS)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        #else
        view.setValue(false, forKey: "drawsBackground")
        #endif
        view.load(URLRequest(url: page))
        return view
    }
}

#if os(iOS)
struct TurnstileWebView: UIViewRepresentable {
    let page: URL
    let onResult: (TurnstileResult) -> Void
    func makeCoordinator() -> TurnstileBridge { TurnstileBridge(onResult: onResult) }
    func makeUIView(context: Context) -> WKWebView { TurnstileBridge.makeWebView(page: page, bridge: context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) { context.coordinator.onResult = onResult }
}
#else
struct TurnstileWebView: NSViewRepresentable {
    let page: URL
    let onResult: (TurnstileResult) -> Void
    func makeCoordinator() -> TurnstileBridge { TurnstileBridge(onResult: onResult) }
    func makeNSView(context: Context) -> WKWebView { TurnstileBridge.makeWebView(page: page, bridge: context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) { context.coordinator.onResult = onResult }
}
#endif

/// Holds the current Turnstile state for a form and hands out the token once.
@MainActor
public final class TurnstileGate: ObservableObject {
    @Published public private(set) var state: TurnstileResult?
    /// Changing this reloads the web view for a fresh, single-use token.
    @Published public private(set) var generation = 0

    public init() {}

    /// Local development servers run without Turnstile, like the site's dev server.
    public static func isNeeded(for base: URL) -> Bool {
        !["localhost", "127.0.0.1"].contains(base.host() ?? "")
    }

    public func receive(_ result: TurnstileResult) { state = result }

    public var isReady: Bool {
        switch state { case .token, .notNeeded: true; default: false }
    }

    public var token: String? { if case .token(let t) = state { t } else { nil } }

    public var statusText: String {
        switch state {
        case nil: "Checking you're a person…"
        case .token, .notNeeded: "Check passed."
        case .expired: "The check expired. Reloading it…"
        case .error(let message): message
        }
    }

    public func reset() { state = nil; generation += 1 }
}
