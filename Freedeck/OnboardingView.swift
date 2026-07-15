//
//  OnboardingView.swift
//  Freedeck
//
//  Created by Server on 7/11/26.
//
import SwiftUI
import CodeScanner
import Foundation
internal import AVFoundation

struct OnboardingView: View {
    @State private var isPresentingScanner = false
    @State private var scannedCode: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Welcome to Freedeck!")
                    .font(.title)
                    .fontWeight(.regular)
                
                Spacer()
                
                Text("Let's connect to your Freedeck Server.")
                
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 80))
                    .foregroundColor(.accentColor)

                Button(action: { isPresentingScanner = true }) {
                    Text("Scan QR Code")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.accentColor)
                        .cornerRadius(12)
                }
                .padding(.horizontal, 40)
                
                Text("On your computer, go through the setup or press 'Pair Mobile Device' on the left.")
                    .font(.title3)
                
                Spacer()
            }
            .padding()
            // Triggers navigation automatically when scannedCode is no longer nil
            .navigationDestination(item: $scannedCode) { code in
                NextView(scannedCode: code)
            }
            .sheet(isPresented: $isPresentingScanner) {
                CodeScannerView(codeTypes: [.qr]) { response in
                    if case let .success(result) = response {
                        scannedCode = result.string
                        isPresentingScanner = false
                    }
                }
            }
        } .onAppear {
            setOrientation(to: .portrait)
        }
    }
       
    
    func setOrientation(to orientation: UIInterfaceOrientationMask) {
        guard let window = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        window.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { error in
        print("Failed: \(error.localizedDescription)") }
    }
}


struct DiscoverResponse: Codable {
    let title: String
    let version: String
    // add other keys as needed
}

struct NextView: View {
    let scannedCode: String
    
    // Track the status of our network request
    @AppStorage("url") private var appUrl = "";
    @State private var loadingState: LoadingState = .loading

    enum LoadingState {
        case loading
        case success(DiscoverResponse)
        case failed(String)
    }

    var body: some View {
        VStack(spacing: 20) {
            switch loadingState {
            case .loading:
                ProgressView("Connecting to Freedeck...")
                    .scaleEffect(1.2)
                
            case .success(let discoverData):
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 50))
                        .foregroundColor(.green)
                    
                    Text("Connected to \(discoverData.title)")
                        .font(.title2)
                        .bold()
                    
                    Text("Server Version: \(discoverData.version)")
                        .foregroundColor(.secondary)
                    
                    Button {
                        appUrl = scannedCode
                    } label: {
                        Text("Continue")
                    }
                }

            case .failed(let errorMessage):
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 50))
                        .foregroundColor(.red)
                    
                    Text("Connection Failed")
                        .font(.title2)
                        .bold()
                    
                    Text(errorMessage)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            }
        }
        .padding()
        // Runs automatically when the view appears or if scannedCode changes
        .task(id: scannedCode) {
            await fetchDiscoverEndpoint()
        }
    }

    private func fetchDiscoverEndpoint() async {
        // Sanitize string to handle cases where the QR includes or omits the protocol/trailing slash
        var baseString = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !baseString.lowercased().hasPrefix("http://") && !baseString.lowercased().hasPrefix("https://") {
            baseString = "http://\(baseString)" // Default to http if omitted
        }
        
        guard var url = URL(string: baseString) else {
            loadingState = .failed("Invalid URL string generated from QR code.")
            return
        }
        
        // Append the API path safely
        url.appendPathComponent("api")
        url.appendPathComponent("discover")

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                loadingState = .failed("Invalid server response.")
                return
            }
            
            guard httpResponse.statusCode == 200 else {
                loadingState = .failed("Server returned status code: \(httpResponse.statusCode)")
                return
            }
            
            // Decode the data into our model
            let decodedData = try JSONDecoder().decode(DiscoverResponse.self, from: data)
            
            // Update UI on the main actor
            await MainActor.run {
                self.loadingState = .success(decodedData)
            }
            
        } catch {
            await MainActor.run {
                self.loadingState = .failed(error.localizedDescription)
            }
        }
    }
}
