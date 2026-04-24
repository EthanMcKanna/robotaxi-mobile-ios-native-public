//
//  TeslaWebView.swift
//  Robotaxi Tracker
//

import SwiftUI
import WebKit

/// A WebView that handles Tesla OAuth and automatically captures the callback URL
struct TeslaWebView: UIViewRepresentable {
    let url: URL
    let onCallback: (URL) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCallback: onCallback, onCancel: onCancel)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent() // Don't persist cookies

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        // Load the auth URL
        webView.load(URLRequest(url: url))

        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate {
        let onCallback: (URL) -> Void
        let onCancel: () -> Void
        private var hasCalledBack = false

        init(onCallback: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onCallback = onCallback
            self.onCancel = onCancel
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            // Check if this is the Tesla callback URL
            if TeslaAuthService.shared.isCallbackURL(url) && !hasCalledBack {
                hasCalledBack = true
                decisionHandler(.cancel) // Don't navigate to the void callback
                onCallback(url)
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            // Ignore cancelled loads (happens when we intercept the callback)
            if (error as NSError).code == NSURLErrorCancelled {
                return
            }
            print("[TeslaWebView] Navigation failed: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            // Check if this is a failure to load the void callback (expected)
            if let url = webView.url, TeslaAuthService.shared.isCallbackURL(url) {
                return
            }

            // Ignore cancelled loads
            if (error as NSError).code == NSURLErrorCancelled {
                return
            }

            print("[TeslaWebView] Provisional navigation failed: \(error.localizedDescription)")
        }
    }
}

/// Container view for Tesla auth with navigation bar
struct TeslaAuthWebView: View {
    let authURL: URL
    let onSuccess: (String) -> Void  // Called with the auth code
    let onCancel: () -> Void

    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ZStack {
                TeslaWebView(
                    url: authURL,
                    onCallback: { callbackURL in
                        if let code = TeslaAuthService.shared.extractCode(from: callbackURL) {
                            onSuccess(code)
                        }
                    },
                    onCancel: onCancel
                )

                if isLoading {
                    ProgressView()
                        .scaleEffect(1.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.Colors.background.opacity(0.8))
                }
            }
            .navigationTitle("Sign in with Tesla")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.Colors.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                    }
                }
            }
            .onAppear {
                // Hide loading after a brief moment
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    isLoading = false
                }
            }
        }
    }
}
