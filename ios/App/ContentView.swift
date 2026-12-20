import SwiftUI
import NetworkExtension
import Yggdrasil

struct ContentView: View {
    @State private var manager = NETunnelProviderManager()
    @State private var isConnected = false
    @State private var isBusy = false
    @State private var peers = ""
    @State private var nodeAddress = "Not connected"
    @State private var statusText = "Loading VPN configuration…"
    @State private var errorText: String?

    private let accent = Color(red: 0.35, green: 0.55, blue: 0.95)

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(isConnected ? Color.green.opacity(0.13) : accent.opacity(0.12))
                                .frame(width: 104, height: 104)
                            Image(systemName: isConnected ? "network" : "point.3.connected.trianglepath.dotted")
                                .font(.system(size: 42, weight: .medium))
                                .foregroundColor(isConnected ? .green : accent)
                        }
                        Text(isConnected ? "Connected" : "Disconnected")
                            .font(.title2.bold())
                        Text(statusText)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)

                    Button(action: toggleConnection) {
                        HStack {
                            if isBusy { ProgressView().tint(.white) }
                            Text(isConnected ? "Disconnect" : "Connect")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(isConnected ? Color.red : accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(isBusy)

                    GroupBox("Node") {
                        HStack {
                            Text("Yggdrasil IPv6")
                            Spacer()
                            Text(nodeAddress)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                        }
                    }

                    GroupBox("Peers") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("One peer URI per line. Leave empty to use the network's default configuration.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextEditor(text: $peers)
                                .font(.system(.footnote, design: .monospaced))
                                .frame(minHeight: 110)
                                .disabled(isConnected)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.2)))
                        }
                    }

                    if let errorText {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Text("Yggdrasil is an encrypted IPv6 overlay network, not an anonymity service. Peer connections may expose your public IP address to those peers.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Yggdrasil")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: loadConfiguration) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isBusy)
                }
            }
        }
        .onAppear(perform: loadConfiguration)
        .onReceive(NotificationCenter.default.publisher(for: .NEVPNStatusDidChange)) { _ in
            updateStatus()
        }
    }

    private func loadConfiguration() {
        isBusy = true
        NETunnelProviderManager.loadAllFromPreferences { managers, error in
            DispatchQueue.main.async {
                defer { isBusy = false }
                if let error {
                    errorText = error.localizedDescription
                    statusText = "Could not load VPN settings"
                    return
                }
                manager = managers?.first(where: {
                    ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == "dev.cino.yggdrasil.extension"
                }) ?? NETunnelProviderManager()
                if let proto = manager.protocolConfiguration as? NETunnelProviderProtocol,
                   let data = proto.providerConfiguration?["json"] as? Data,
                   let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let savedPeers = config["Peers"] as? [String] {
                    peers = savedPeers.joined(separator: "\n")
                } else {
                    peers = ""
                }
                updateStatus()
                statusText = "VPN configuration ready"
            }
        }
    }

    private func toggleConnection() {
        errorText = nil
        isBusy = true
        if isConnected {
            manager.connection.stopVPNTunnel()
            isBusy = false
            updateStatus()
            return
        }

        guard let generatedConfig = MobileGenerateConfigJSON() else {
            isBusy = false
            errorText = "Yggdrasil could not generate its default configuration."
            return
        }
        var config = ((try? JSONSerialization.jsonObject(with: generatedConfig)) as? [String: Any]) ?? [:]
        config["IfName"] = "dummy"
        config["Listen"] = [String]()
        config["AdminListen"] = "none"
        config["Peers"] = peers
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if (config["MulticastInterfaces"] as? [[String: Any]] ?? []).isEmpty {
            config["MulticastInterfaces"] = [[
                "Regex": "en.*",
                "Beacon": true,
                "Listen": true
            ]]
        }
        guard JSONSerialization.isValidJSONObject(config),
              let data = try? JSONSerialization.data(withJSONObject: config) else {
            isBusy = false
            errorText = "Could not create a valid Yggdrasil configuration."
            return
        }

        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = "dev.cino.yggdrasil.extension"
        proto.serverAddress = "Yggdrasil"
        proto.providerConfiguration = ["json": data]
        manager.protocolConfiguration = proto
        manager.localizedDescription = "Yggdrasil"
        manager.isEnabled = true

        manager.saveToPreferences { error in
            if let error {
                DispatchQueue.main.async {
                    isBusy = false
                    errorText = error.localizedDescription
                }
                return
            }
            manager.loadFromPreferences { error in
                if let error {
                    DispatchQueue.main.async {
                        isBusy = false
                        errorText = error.localizedDescription
                    }
                    return
                }
                do {
                    try manager.connection.startVPNTunnel()
                    DispatchQueue.main.async {
                        statusText = "Starting Yggdrasil…"
                        isBusy = false
                    }
                } catch {
                    DispatchQueue.main.async {
                        isBusy = false
                        errorText = error.localizedDescription
                    }
                }
            }
        }
    }

    private func updateStatus() {
        let status = manager.connection.status
        isConnected = status == .connected || status == .connecting
        switch status {
        case .connected: statusText = "Tunnel is active"
        case .connecting: statusText = "Connecting to peers…"
        case .reasserting: statusText = "Reconnecting…"
        case .disconnecting: statusText = "Disconnecting…"
        case .disconnected: statusText = "Tunnel is stopped"
        case .invalid: statusText = "VPN configuration is invalid"
        @unknown default: statusText = "Unknown VPN state"
        }
        if status == .connected, let session = manager.connection as? NETunnelProviderSession {
            try? session.sendProviderMessage(Data("address".utf8)) { response in
                guard let response, let address = String(data: response, encoding: .utf8) else { return }
                DispatchQueue.main.async {
                    nodeAddress = address
                }
            }
        } else if status == .disconnected || status == .invalid {
            nodeAddress = "Not connected"
        }
    }
}
