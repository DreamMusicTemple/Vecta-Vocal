// VocalWebView.swift — WKWebView host for the bundled web engine.
//
// index.html is loaded with an https://localhost base URL rather than as a
// file:// URL. That makes the page a secure context, which AudioWorklet and
// getUserMedia (Live input) both require, and gives localStorage (user
// presets, settings) a stable origin. The page makes no network requests.
import SwiftUI
import UIKit
import WebKit

struct VocalWebView: UIViewRepresentable {
    static let origin = URL(string: "https://localhost/")!

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()          // keeps localStorage between launches

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = UIColor(named: "LaunchBackground") ?? .black
        web.scrollView.backgroundColor = web.backgroundColor
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsLinkPreview = false
        #if DEBUG
        web.isInspectable = true   // Safari ▸ Develop
        #endif
        context.coordinator.webView = web

        if let url = Bundle.main.url(forResource: "index", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            web.loadHTMLString(html, baseURL: Self.origin)
        } else {
            web.loadHTMLString("<body style='background:#121110;color:#eee;font:17px -apple-system;padding:40px'>index.html is missing from the app bundle.</body>",
                               baseURL: Self.origin)
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    // MARK: - Delegates

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        weak var webView: WKWebView?
        private var downloadDestinations: [ObjectIdentifier: URL] = [:]

        // Microphone for Live input / Vocoder. iOS still shows its own
        // permission prompt the first time (NSMicrophoneUsageDescription).
        func webView(_ webView: WKWebView,
                     requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo,
                     type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(origin.host == VocalWebView.origin.host && type == .microphone ? .grant : .deny)
        }

        // Preset / recording exports are <a download> clicks on blob: URLs.
        // External links open in Safari; nothing else navigates away.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            switch url.scheme?.lowercased() {
            case "about", "blob", "data":
                decisionHandler(.allow)
            case "https" where url.host == VocalWebView.origin.host:
                decisionHandler(.allow)
            case "http", "https", "mailto":
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            default:
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        // window.open() from the page (e.g. a help link): open in Safari.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                UIApplication.shared.open(url)
            }
            return nil
        }

        // alert() / confirm() from the page.
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            present(alert, orElse: completionHandler)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            present(alert, orElse: { completionHandler(false) })
        }

        // If the web content process ends (memory pressure), reload the engine.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        // MARK: WKDownloadDelegate — save to a temporary file, then offer the share sheet
        // (Save to Files, AirDrop, another app).

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let name = suggestedFilename.isEmpty ? "Vektur Vocal export" : suggestedFilename
            let url = dir.appendingPathComponent(name)
            downloadDestinations[ObjectIdentifier(download)] = url
            completionHandler(url)
        }

        func downloadDidFinish(_ download: WKDownload) {
            guard let url = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = sheet.popoverPresentationController, let web = webView {
                pop.sourceView = web
                pop.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 1, height: 1)
                pop.permittedArrowDirections = []
            }
            present(sheet, orElse: {})
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
            NSLog("Vektur Vocal: export failed: \(error.localizedDescription)")
        }

        private func present(_ controller: UIViewController, orElse fallback: @escaping () -> Void) {
            guard var top = webView?.window?.rootViewController else { fallback(); return }
            while let next = top.presentedViewController { top = next }
            top.present(controller, animated: true)
        }
    }
}
