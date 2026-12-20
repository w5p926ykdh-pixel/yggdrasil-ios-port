import Foundation
import Darwin

extension PacketTunnelProvider {
    // Based on the MIT-licensed WireGuard iOS implementation.
    // This locates the utun socket created by NEPacketTunnelProvider.
    var tunnelFileDescriptor: Int32? {
        var ctlInfo = ctl_info()
        withUnsafeMutablePointer(to: &ctlInfo.ctl_name) {
            $0.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: $0.pointee)) {
                _ = strcpy($0, "com.apple.net.utun_control")
            }
        }

        for fd in Int32(0)...Int32(1024) {
            var address = sockaddr_ctl()
            var result: Int32 = -1
            var length = socklen_t(MemoryLayout.size(ofValue: address))
            withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    result = getpeername(fd, $0, &length)
                }
            }
            if result != 0 || address.sc_family != AF_SYSTEM {
                continue
            }
            if ctlInfo.ctl_id == 0 {
                result = ioctl(fd, CTLIOCGINFO, &ctlInfo)
                if result != 0 { continue }
            }
            if address.sc_id == ctlInfo.ctl_id {
                return fd
            }
        }
        return nil
    }
}

private let CTLIOCGINFO: UInt32 = 0xc0644e03

private struct ctl_info {
    var ctl_id: UInt32 = 0
    var ctl_name = (0..<96).map { _ in CChar(0) }
}

private struct sockaddr_ctl {
    var sc_len: UInt8 = 0
    var sc_family: UInt8 = 0
    var ss_sysaddr: UInt16 = 0
    var sc_id: UInt32 = 0
    var sc_unit: UInt32 = 0
    var sc_reserved = (0..<5).map { _ in UInt32(0) }
}
