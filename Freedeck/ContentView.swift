import SwiftUI
import WebKit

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