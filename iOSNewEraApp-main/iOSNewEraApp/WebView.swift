import SwiftUI
import WebKit
import Network
import UIKit

// MARK: - WebView Wrapper
struct WebView: UIViewRepresentable {
    let url: URL
    @ObservedObject var coordinator: WebViewCoordinator

    func makeCoordinator() -> WebViewCoordinator { coordinator }

    func makeUIView(context: Context) -> WKWebView {
        let webViewConfig = WKWebViewConfiguration()
        webViewConfig.websiteDataStore = .default()
        webViewConfig.preferences.javaScriptEnabled = true
        webViewConfig.preferences.javaScriptCanOpenWindowsAutomatically = true

        let webView = WKWebView(frame: .zero, configuration: webViewConfig)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator            // <- handle popups / target=_blank
        context.coordinator.webView = webView

        // cosmetic: avoid black flashes on transparent pages
        webView.isOpaque = true
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white
        if #available(iOS 13.0, *) { webView.overrideUserInterfaceStyle = .light }

        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // No-op
    }
}

// MARK: - WebView Coordinator
final class WebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, ObservableObject {
    @Published var hasError: Bool = false
    weak var webView: WKWebView?

    // Reachability (debounced) so we only show the banner when truly offline
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "nwpath.monitor")
    private var pathIsSatisfied: Bool = true
    private var offlineWorkItem: DispatchWorkItem?

    override init() {
        super.init()
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pathIsSatisfied = (path.status == .satisfied)
                self.setOffline(path.status != .satisfied)
            }
        }
        monitor.start(queue: queue)
    }

    deinit { monitor.cancel() }

    private func setOffline(_ offline: Bool) {
        if offline {
            offlineWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in self?.hasError = true }
            offlineWorkItem = item
            // debounce brief flips so the banner doesn’t flash
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: item)
        } else {
            offlineWorkItem?.cancel()
            if hasError { hasError = false }
        }
    }

    // MARK: - Navigation success
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hasError = false
    }

    // MARK: - Handle target=_blank / window.open inside same view
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)  // keep cookies/session in this view
        }
        return nil
    }

    // MARK: - Keep http/https in-webview; open only real app schemes outside
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }

        let scheme = (url.scheme ?? "").lowercased()
        let externalSchemes: Set<String> = ["tel","mailto","sms","maps","itms-apps","intent"]
        if externalSchemes.contains(scheme) {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }

        // Load target=_blank inside the same view
        if (scheme == "http" || scheme == "https"), navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
            decisionHandler(.cancel)
            return
        }

        // If you want to keep your original domain restriction, uncomment:
        // if let host = url.host?.lowercased(), !host.contains("neweracap.ph") {
        //     UIApplication.shared.open(url); decisionHandler(.cancel); return
        // }

        decisionHandler(.allow)
    }

    // MARK: - Error handling (only show offline if *actually* offline)
    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView,
                 didFail navigation: WKNavigation!,
                 withError error: Error) {
        handle(error)
    }

    private func handle(_ error: Error) {
        let ns = error as NSError
        // print("WK Error:", ns.domain, ns.code)

        // Benign during redirects/login: ignore
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return } // -999
        if ns.domain == "WebKitErrorDomain" && ns.code == 102 { return }              // frame interrupted

        // Transient hiccups (Simulator loves these): do NOT show offline
        if ns.domain == NSURLErrorDomain &&
           (ns.code == NSURLErrorNetworkConnectionLost || ns.code == NSURLErrorTimedOut) {
            return
        }

        // Only treat as offline if the system says we are offline
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorNotConnectedToInternet {
            if pathIsSatisfied {
                // Device reports online → treat as transient; don't flip your banner
                return
            } else {
                hasError = true
            }
            return
        }

        // Everything else: don’t claim “No Internet”; let the page show its own error.
    }
}
