import Foundation
import Network
import Combine

@MainActor
final class BonjourBrowser: ObservableObject {
    @Published var discoveredServers: [DiscoveredServer] = []
    private var browser: NWBrowser?

    struct DiscoveredServer: Identifiable, Hashable {
        let id: String
        let name: String
        let hostname: String?
        let host: String
        let port: Int
        let version: String?

        var urlString: String {
            return "http://\(host):\(port)"
        }
    }

    func startBrowsing() {
        let parameters = NWParameters.tcp
        // Match the Node.js published type: _freedeck._tcp
        let browser = NWBrowser(for: .bonjour(type: "_freedeck._tcp", domain: "local."), using: parameters)

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                self?.discoveredServers = results.compactMap { result in
                    var resolvedHost: String?
                    var resolvedPort: Int?
                    var serverHostname: String?
                    var serverVersion: String?

                    // Parse Endpoint
                    if case let .hostPort(host, port) = result.endpoint {
                        switch host {
                        case .name(let hostName, _):
                            resolvedHost = hostName
                        case .ipv4(let ip4):
                            resolvedHost = "\(ip4)"
                        case .ipv6(let ip6):
                            resolvedHost = "[\(ip6)]"
                        @unknown default:
                            break
                        }
                        resolvedPort = Int(port.rawValue)
                    }

                    // Parse TXT Record Metadata
                    if case let .bonjour(txtRecord) = result.metadata {
                        serverHostname = txtRecord["hostname"]
                        serverVersion = txtRecord["version"]
                    }

                    let serviceName = result.endpoint.debugDescription
                        .components(separatedBy: ".").first?
                        .replacingOccurrences(of: "\"", with: "") ?? "Server"

                    guard let host = resolvedHost, let port = resolvedPort else {
                        return nil
                    }

                    return DiscoveredServer(
                        id: result.endpoint.debugDescription,
                        name: serviceName,
                        hostname: serverHostname,
                        host: host,
                        port: port,
                        version: serverVersion
                    )
                }
            }
        }

        browser.start(queue: .main)
        self.browser = browser
    }

    func stopBrowsing() {
        browser?.cancel()
        browser = nil
    }

    /// Finds a server matching the target hostname parsed from `fdmobile://pairing/HOSTNAME`
    func matchServer(forHostname targetHostname: String) -> DiscoveredServer? {
        let cleanTarget = targetHostname.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return discoveredServers.first { server in
            if let serverHost = server.hostname?.lowercased(), serverHost == cleanTarget {
                return true
            }
            if server.name.lowercased() == cleanTarget {
                return true
            }
            return false
        }
    }
}

// Helper to extract hostname from custom URI or raw URLs
struct URIParser {
    static func extractHostname(from codeString: String) -> String? {
        let trimmed = codeString.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Handle fdmobile://pairing/HOSTNAME
        if let url = URL(string: trimmed), url.scheme?.lowercased() == "fdmobile" {
            if url.host == "pairing" {
                return url.pathComponents.first(where: { $0 != "/" })
            } else if let host = url.host {
                return host
            }
        }
        
        // Fallback for direct http(s) URLs or raw hostnames
        if let url = URL(string: trimmed), let host = url.host {
            return host
        }
        
        return trimmed.isEmpty ? nil : trimmed
    }
}