import Foundation
import NetworkExtension
import Yggdrasil

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let yggdrasil = MobileYggdrasil()

    override func startTunnel(options: [String: NSObject]?,
                              completionHandler: @escaping (Error?) -> Void) {
        guard
            let configuration = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration,
            let json = configuration["json"] as? Data
        else {
            completionHandler(NSError(domain: "Yggdrasil", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: "Missing Yggdrasil configuration."]))
            return
        }

        do {
            try yggdrasil.startJSON(json)
        } catch {
            completionHandler(error)
            return
        }

        let address = yggdrasil.getAddressString()
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: address)
        settings.ipv6Settings = NEIPv6Settings(addresses: [address], networkPrefixLengths: [7])
        settings.ipv6Settings?.includedRoutes = [
            NEIPv6Route(destinationAddress: "0200::", networkPrefixLength: 7)
        ]
        settings.mtu = NSNumber(value: yggdrasil.getMTU())

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(NSError(domain: "Yggdrasil", code: 2,
                                          userInfo: [NSLocalizedDescriptionKey: "Tunnel provider was released."]))
                return
            }
            if let error {
                try? self.yggdrasil.stop()
                completionHandler(error)
                return
            }
            guard let fd = self.tunnelFileDescriptor else {
                try? self.yggdrasil.stop()
                completionHandler(NSError(domain: "Yggdrasil", code: 3,
                                          userInfo: [NSLocalizedDescriptionKey: "Could not locate the iOS tunnel file descriptor."]))
                return
            }
            do {
                try self.yggdrasil.takeOverTUN(fd)
                completionHandler(nil)
            } catch {
                try? self.yggdrasil.stop()
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason,
                             completionHandler: @escaping () -> Void) {
        try? yggdrasil.stop()
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data,
                                   completionHandler: ((Data?) -> Void)? = nil) {
        guard let request = String(data: messageData, encoding: .utf8) else {
            completionHandler?(nil)
            return
        }
        let response: String?
        switch request {
        case "address": response = yggdrasil.getAddressString()
        case "subnet": response = yggdrasil.getSubnetString()
        case "peers": response = yggdrasil.getPeersJSON()
        default: response = nil
        }
        completionHandler?(response?.data(using: .utf8))
    }
}
