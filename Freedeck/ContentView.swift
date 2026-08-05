//
//  ContentView.swift
//  Freedeck
//
//  Created by Server on 7/11/26.
//

import SwiftUI
import WebKit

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

struct ContentView: View {
    @AppStorage("url") private var userUrl = ""
    @State private var isLandscape = UIDevice.current.orientation.isLandscape
    @State private var page: WebPage = {
        var config = WebPage.Configuration()
        config.applicationNameForUserAgent = "FDMobileIOS/6.0.0-rc7"
        return WebPage(configuration: config)
    }()

    var body: some View {
        Group {
            if let validURL = URL(string: userUrl), !userUrl.isEmpty {
                if isLandscape {
                    WebView(page)
                        .onAppear {
                            page.load(URLRequest(url: validURL))
                            setOrientation(to: .landscape)
                        }
                } else {
                    SettingsView()
                }
            } else {
                OnboardingView()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            isLandscape = UIDevice.current.orientation.isLandscape
        }
        .onOpenURL { url in
            // Route fdmobile:// deep links if opened while app is running
            if url.scheme?.lowercased() == "fdmobile" {
                userUrl = "" // Reset to trigger onboarding flow for re-pairing
            }
        }
    }

    private func setOrientation(to orientation: UIInterfaceOrientationMask) {
        guard let window = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        window.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { error in
            print("Failed orientation update: \(error.localizedDescription)")
        }
    }
}

struct SettingsView: View {
    @AppStorage("url") private var userUrl = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Server Configuration")) {
                    TextField("Server URL", text: $userUrl)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                                    NavigationLink(destination: OnboardingView()) {
                                        Text("Re-pair QR")
                                    }
                                }
            }
        }
    }
}
#Preview {
    ContentView()
}
