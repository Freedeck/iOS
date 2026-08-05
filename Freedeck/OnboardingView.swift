import SwiftUI
import CodeScanner

struct OnboardingView: View {
    @StateObject private var bonjourBrowser = BonjourBrowser()
    @State private var isPresentingScanner = false
    @State private var targetHostname: String?
    @State private var matchedServerUrl: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Welcome to Freedeck")
                    .font(.largeTitle)
                    .bold()
                
                if let target = targetHostname {
                    HStack {
                        ProgressView()
                            .padding(.trailing, 8)
                        Text("Locating **\(target)** on local network...")
                            .font(.subheadline)
                    }
                    .padding()
                    .background(Color.accentColor.opacity(0.1))
                    .cornerRadius(10)
                }

                Spacer()

                // Discovered Local Servers List
                if !bonjourBrowser.discoveredServers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nearby Servers")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .textCase(.uppercase)

                        ForEach(bonjourBrowser.discoveredServers) { server in
                            Button {
                                connectTo(server: server)
                            } label: {
                                HStack {
                                    Image(systemName: "desktopcomputer")
                                        .font(.title2)
                                        .foregroundColor(.accentColor)
                                    VStack(alignment: .leading) {
                                        Text(server.hostname ?? server.name)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Text(server.urlString)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(.secondary)
                                }
                                .padding()
                                .background(Color(UIColor.secondarySystemBackground))
                                .cornerRadius(12)
                            }
                        }
                    }
                    .padding(.horizontal)
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Searching for local Freedeck servers...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Button(action: { isPresentingScanner = true }) {
                    Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.accentColor)
                        .cornerRadius(12)
                }
                .padding(.horizontal, 40)

                Text("Scan the QR code from the Freedeck desktop application.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                Spacer()
            }
            .padding()
            .navigationDestination(item: $matchedServerUrl) { url in
                NextView(scannedCode: url)
            }
            .sheet(isPresented: $isPresentingScanner) {
                CodeScannerView(codeTypes: [.qr]) { response in
                    if case let .success(result) = response {
                        handleScannedCode(result.string)
                        isPresentingScanner = false
                    }
                }
            }
            .onOpenURL { url in
                handleScannedCode(url.absoluteString)
            }
            .onReceive(bonjourBrowser.$discoveredServers) { _ in
                attemptAutoMatch()
            }
        }
        .onAppear {
            setOrientation(to: .portrait)
            bonjourBrowser.startBrowsing()
        }
        .onDisappear {
            bonjourBrowser.stopBrowsing()
        }
    }

    private func handleScannedCode(_ code: String) {
        if let hostname = URIParser.extractHostname(from: code) {
            self.targetHostname = hostname
            attemptAutoMatch()
        }
    }

    private func attemptAutoMatch() {
        guard let target = targetHostname else { return }
        if let match = bonjourBrowser.matchServer(forHostname: target) {
            connectTo(server: match)
        }
    }

    private func connectTo(server: BonjourBrowser.DiscoveredServer) {
        matchedServerUrl = server.urlString
    }

    private func setOrientation(to orientation: UIInterfaceOrientationMask) {
        guard let window = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        window.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { error in
            print("Failed orientation change: \(error.localizedDescription)")
        }
    }
}