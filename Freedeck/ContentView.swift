//
//  ContentView.swift
//  Freedeck
//
//  Created by Server on 7/11/26.
//

import SwiftUI
import WebKit
import AVFoundation
import Network
import Combine
import VisionKit
import Vision
import OSLog

// MARK: - Logger Extension

extension Logger {
    static let freedeck = Logger(subsystem: "com.freedeck", category: "WebView")
}

// MARK: - Shake Gesture Extensions

extension UIDevice {
    static let deviceDidShake = Notification.Name(rawValue: "deviceDidShake")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with: UIEvent?) {
        guard motion == .motionShake else { return }
        NotificationCenter.default.post(name: UIDevice.deviceDidShake, object: nil)
    }
}

struct ShakeGestureViewModifier: ViewModifier {
    let action: () -> Void
    
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UIDevice.deviceDidShake)) { _ in
            action()
        }
    }
}

extension View {
    func onDeviceShake(perform action: @escaping () -> Void) -> some View {
        self.modifier(ShakeGestureViewModifier(action: action))
    }
}

// MARK: - Main Content View

struct ContentView: View {
    @AppStorage("targetServerName") private var targetServerName = ""
    
    @StateObject private var bonjourManager = BonjourManager()
    @State private var isLandscape = UIDevice.current.orientation.isLandscape

    var activeURL: URL? {
        if targetServerName.lowercased().hasPrefix("http") {
            return URL(string: targetServerName)
        }
        
        if let resolved = bonjourManager.resolvedURLs[targetServerName] {
            return resolved
        }
        
        if targetServerName.starts(with: "Freedeck (") && targetServerName.hasSuffix(")") {
            let start = targetServerName.index(targetServerName.startIndex, offsetBy: 10)
            let end = targetServerName.index(targetServerName.endIndex, offsetBy: -1)
            let hostname = String(targetServerName[start..<end])
            
            return URL(string: "http://\(hostname).local:5754")
        }
        
        return nil
    }

    var body: some View {
        Group {
            if targetServerName.isEmpty {
                OnboardingView(bonjourManager: bonjourManager)
            } else if let validURL = activeURL {
                if isLandscape {
                    ZStack(alignment: .topLeading) {
                        WebViewWrapper(url: validURL)
                            .onAppear {
                                setOrientation(to: .landscape)
                            }
                            .ignoresSafeArea()
                        
                        // Back Button Overlay in Landscape View
                        // Button(action: {
                        //     targetServerName = ""
                        // }) {
                        //     HStack(spacing: 6) {
                        //         Image(systemName: "chevron.left")
                        //         Text("Back")
                        //     }
                        //     .padding(.horizontal, 12)
                        //     .padding(.vertical, 8)
                        //     .background(.ultraThinMaterial)
                        //     .cornerRadius(8)
                        //     .foregroundColor(.primary)
                        // }
                        // .padding(.leading, 16)
                        // .padding(.top, 12)
                    }
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)
                        Text("Please rotate to landscape.")
                            .font(.headline)
                        
                        Button("Back to Servers") {
                            targetServerName = ""
                        }
                        .buttonStyle(.bordered)
                        .padding(.top, 20)
                    }
                    .padding()
                    .onAppear {
                        setOrientation(to: .landscape)
                    }
                }
            } else {
                VStack(spacing: 20) {
                    ProgressView()
                        .scaleEffect(1.5)
                    
                    Text("Searching network for\n\(targetServerName)...")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    
                    Button("Cancel") {
                        targetServerName = ""
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 10)
                }
                .padding()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            isLandscape = UIDevice.current.orientation.isLandscape
        }
        .onOpenURL { url in
            if url.scheme?.lowercased() == "fdmobile" {
                targetServerName = ""
            }
        }
        .onAppear {
            bonjourManager.startDiscovery()
        }
    }

    private func setOrientation(to orientation: UIInterfaceOrientationMask) {
        guard let window = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        window.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { error in
            print("Failed orientation update: \(error.localizedDescription)")
        }
    }
}

// MARK: - WebView Wrapper with Process Termination Handling

struct WebViewWrapper: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let preferences = WKWebpagePreferences()
        preferences.allowsContentJavaScript = true
        
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences = preferences
        configuration.applicationNameForUserAgent = "FDMobileIOS/6.0.0-rc7"
        configuration.allowsInlineMediaPlayback = true
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        
        // Ensure background doesn't default to black on dark mode systems
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        
        loadRequest(on: webView, with: url)
        
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.url != url {
            loadRequest(on: uiView, with: url)
        }
    }

    private func loadRequest(on webView: WKWebView, with targetURL: URL) {
        let request = URLRequest(url: targetURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15.0)
        webView.load(request)
    }

    class Coordinator: NSObject, WKNavigationDelegate {
        var parent: WebViewWrapper

        init(_ parent: WebViewWrapper) {
            self.parent = parent
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            Logger.freedeck.fault("⚠️ WebContent Process Terminated. Reloading...")
            webView.reload()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            Logger.freedeck.error("❌ Navigation Failed: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let failingURL = webView.url?.absoluteString ?? "Unknown URL"
            Logger.freedeck.error("❌ Provisional Navigation Failed for URL: \(failingURL) | Error: \(error.localizedDescription)")
        }

        // CRITICAL: Ensure local network / HTTP navigation requests are never accidentally cancelled
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(.allow)
        }
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    @AppStorage("targetServerName") private var targetServerName = ""
    @ObservedObject var bonjourManager: BonjourManager
    
    @State private var showingQRScanner = false
    @State private var manualUrlInput = ""

    var body: some View {
        NavigationStack {
            Group {
                if showingQRScanner {
                    QRCodeScannerView { scannedCode in
                        if URL(string: scannedCode) != nil {
                            targetServerName = scannedCode
                        }
                        showingQRScanner = false
                    }
                    .ignoresSafeArea(.all, edges: .bottom)
                } else {
                    List {
                        Section(
                            header: Text("Discovered Servers"),
                            footer: Text("Ensure Local Network permissions are enabled for this app in iOS Settings.")
                        ) {
                            if bonjourManager.discoveredServices.isEmpty {
                                HStack {
                                    ProgressView()
                                        .padding(.trailing, 8)
                                    Text("Searching for Freedeck...")
                                        .foregroundColor(.secondary)
                                }
                            } else {
                                ForEach(bonjourManager.discoveredServices, id: \.self) { service in
                                    Button(action: {
                                        targetServerName = service.name
                                    }) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(service.name)
                                                    .font(.headline)
                                                    .foregroundColor(.primary)
                                                
                                                if let url = bonjourManager.resolvedURLs[service.name] {
                                                    Text(url.absoluteString)
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                } else {
                                                    Text("Tap to connect")
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .foregroundColor(.secondary)
                                        }
                                        .padding(.vertical, 4)
                                    }
                                }
                            }
                        }
                        
                        Section(header: Text("Manual Entry")) {
                            HStack {
                                TextField("http://192.168.1.5:5754", text: $manualUrlInput)
                                    .keyboardType(.URL)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                
                                Button("Connect") {
                                    if !manualUrlInput.isEmpty {
                                        targetServerName = manualUrlInput
                                    }
                                }
                                .disabled(manualUrlInput.isEmpty)
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            }
            .navigationTitle(showingQRScanner ? "Scan QR Code" : "Connect Freedeck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        withAnimation {
                            showingQRScanner.toggle()
                        }
                    }) {
                        Label("Scan QR", systemImage: showingQRScanner ? "list.dash" : "qrcode.viewfinder")
                    }
                }
            }
        }
    }
}

// MARK: - Bonjour Discovery Manager
// MARK: - Bonjour Discovery Manager

struct DiscoveredService: Hashable {
    let name: String
}

class BonjourManager: ObservableObject {
    @Published var discoveredServices: [DiscoveredService] = []
    @Published var resolvedURLs: [String: URL] = [:]
    
    private var browser: NWBrowser?

    func startDiscovery() {
        let descriptor = NWBrowser.Descriptor.bonjour(type: "_freedeck._tcp", domain: "local.")
        browser = NWBrowser(for: descriptor, using: .tcp)
        
        browser?.browseResultsChangedHandler = { [weak self] results, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                
                self.discoveredServices.removeAll()
                self.resolvedURLs.removeAll()
                
                for result in results {
                    // CORRECTED: NWEndpoint uses .service for Bonjour discoveries, not .bonjour
                    if case let .service(name, _, _, _) = result.endpoint {
                        let service = DiscoveredService(name: name)
                        self.discoveredServices.append(service)
                        
                        if let url = URL(string: "http://\(name).local:5754") {
                            self.resolvedURLs[name] = url
                        }
                    }
                }
            }
        }
        
        browser?.start(queue: .main)
    }

    func stopDiscovery() {
        browser?.cancel()
        browser = nil
    }
}
// MARK: - QR Code Scanner

struct QRCodeScannerView: UIViewControllerRepresentable {
    var didFindCode: (String) -> Void
    
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }
    
    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: QRCodeScannerView
        init(_ parent: QRCodeScannerView) { self.parent = parent }
        
        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case let .barcode(barcode) = item, let payload = barcode.payloadStringValue {
                parent.didFindCode(payload)
            }
        }
    }
}