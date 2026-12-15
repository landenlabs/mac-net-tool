// Copyright (c) 2026 LanDen Labs - Dennis Lang
//
// Non-Wi-Fi network details: interfaces and addresses (getifaddrs), default
// routers, DNS and DHCP lease (SystemConfiguration dynamic store), and the
// router's MAC address (ARP table).

import Foundation
import SystemConfiguration
import Darwin

struct IPv4Address: Hashable, Sendable {
    let address: String
    let prefix: Int
    var text: String { "\(address)/\(prefix)" }
}

struct InterfaceInfo: Identifiable, Sendable {
    var id: String { name }
    let name: String
    var displayName: String?
    var kind: String?
    var mac: String?
    var mtu: Int = 0
    var baudRate: UInt64 = 0
    var isUp = false
    var isRunning = false
    var isLoopback = false
    var ipv4: [IPv4Address] = []
    var ipv6: [String] = []

    var hasAddresses: Bool { !ipv4.isEmpty || !ipv6.isEmpty }
    var title: String { displayName.map { "\($0) (\(name))" } ?? name }
}

struct GlobalNet: Sendable {
    var computerName: String?
    var localHostName: String?
    var primaryInterface: String?
    var primaryService: String?
    var primaryServiceName: String?
    var routerV4: String?
    var routerV6: String?
    var gatewayMAC: String?
    var gatewayMACFromIPv6 = false
    var dnsServers: [String] = []
    var searchDomains: [String] = []
    var domainName: String?
    var dhcpServer: String?
    var dhcpLeaseStart: Date?
    var dhcpLeaseSeconds: Int?

    var dhcpLeaseExpires: Date? {
        guard let s = dhcpLeaseStart, let l = dhcpLeaseSeconds else { return nil }
        return s.addingTimeInterval(TimeInterval(l))
    }
}

enum NetReader {
    // MARK: Interfaces

    static func readInterfaces() -> [InterfaceInfo] {
        var scNames: [String: (display: String?, kind: String?)] = [:]
        if let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] {
            for i in all {
                guard let bsd = SCNetworkInterfaceGetBSDName(i) as String? else { continue }
                scNames[bsd] = (SCNetworkInterfaceGetLocalizedDisplayName(i) as String?,
                                SCNetworkInterfaceGetInterfaceType(i) as String?)
            }
        }

        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var map: [String: InterfaceInfo] = [:]
        var order: [String] = []

        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            let name = String(cString: ifa.ifa_name)
            if map[name] == nil {
                var info = InterfaceInfo(name: name)
                info.displayName = scNames[name]?.display ?? fallbackName(name)
                info.kind = scNames[name]?.kind
                map[name] = info
                order.append(name)
            }
            let flags = Int32(ifa.ifa_flags)
            map[name]!.isUp = flags & IFF_UP != 0
            map[name]!.isRunning = flags & IFF_RUNNING != 0
            map[name]!.isLoopback = flags & IFF_LOOPBACK != 0

            guard let sa = ifa.ifa_addr else { continue }
            switch Int32(sa.pointee.sa_family) {
            case AF_LINK:
                map[name]!.mac = linkAddress(sa)
                if let d = ifa.ifa_data {
                    let data = d.assumingMemoryBound(to: if_data.self).pointee
                    map[name]!.mtu = Int(data.ifi_mtu)
                    map[name]!.baudRate = UInt64(data.ifi_baudrate)
                }
            case AF_INET:
                if let addr = numericHost(sa) {
                    var prefix = 32
                    if let mask = ifa.ifa_netmask {
                        let m = UnsafeRawPointer(mask).assumingMemoryBound(to: sockaddr_in.self).pointee
                        prefix = UInt32(bigEndian: m.sin_addr.s_addr).nonzeroBitCount
                    }
                    map[name]!.ipv4.append(IPv4Address(address: addr, prefix: prefix))
                }
            case AF_INET6:
                if let addr = numericHost(sa) {
                    var prefix = 128
                    if let mask = ifa.ifa_netmask {
                        let m = UnsafeRawPointer(mask).assumingMemoryBound(to: sockaddr_in6.self).pointee
                        prefix = withUnsafeBytes(of: m.sin6_addr) { $0.reduce(0) { $0 + $1.nonzeroBitCount } }
                    }
                    map[name]!.ipv6.append("\(addr)/\(prefix)")
                }
            default:
                break
            }
        }
        return order.compactMap { map[$0] }
    }

    private static func fallbackName(_ name: String) -> String? {
        let prefixes: [(String, String)] = [
            ("lo", "Loopback"), ("utun", "Tunnel / VPN"), ("ipsec", "IPsec VPN"),
            ("awdl", "Apple Wireless Direct Link"), ("llw", "Low-Latency WLAN"),
            ("bridge", "Bridge"), ("anpi", "Apple internal network"), ("ap", "Personal Hotspot AP"),
            ("gif", "Generic tunnel"), ("stf", "6to4 tunnel"), ("vmenet", "Virtual machine"),
        ]
        return prefixes.first { name.hasPrefix($0.0) }?.1
    }

    private static func numericHost(_ sa: UnsafeMutablePointer<sockaddr>) -> String? {
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buf, socklen_t(buf.count),
                          nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: buf)
    }

    private static func linkAddress(_ sa: UnsafeMutablePointer<sockaddr>) -> String? {
        let raw = UnsafeRawPointer(sa)
        let sdl = raw.assumingMemoryBound(to: sockaddr_dl.self).pointee
        guard sdl.sdl_alen == 6 else { return nil }
        let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data) ?? 8
        let bytes = raw.advanced(by: dataOffset + Int(sdl.sdl_nlen)).assumingMemoryBound(to: UInt8.self)
        let mac = (0..<6).map { String(format: "%02x", bytes[$0]) }.joined(separator: ":")
        return mac == "00:00:00:00:00:00" ? nil : mac
    }

    // MARK: Global state

    static func readGlobal() -> GlobalNet {
        var g = GlobalNet()
        guard let store = SCDynamicStoreCreate(nil, "MacNetTool" as CFString, nil, nil) else { return g }
        func dict(_ key: String) -> [String: Any]? {
            SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any]
        }

        g.computerName = SCDynamicStoreCopyComputerName(store, nil) as String?
        g.localHostName = (SCDynamicStoreCopyLocalHostName(store) as String?).map { "\($0).local" }

        if let v4 = dict("State:/Network/Global/IPv4") {
            g.routerV4 = v4["Router"] as? String
            g.primaryInterface = v4["PrimaryInterface"] as? String
            g.primaryService = v4["PrimaryService"] as? String
        }
        if let v6 = dict("State:/Network/Global/IPv6") {
            g.routerV6 = v6["Router"] as? String
        }
        if let dns = dict("State:/Network/Global/DNS") {
            g.dnsServers = dns["ServerAddresses"] as? [String] ?? []
            g.searchDomains = dns["SearchDomains"] as? [String] ?? []
            g.domainName = dns["DomainName"] as? String
        }
        if let svc = g.primaryService {
            if let setup = dict("Setup:/Network/Service/\(svc)") {
                g.primaryServiceName = setup["UserDefinedName"] as? String
            }
            if let dhcp = dict("State:/Network/Service/\(svc)/DHCP") {
                if let d = dhcp["Option_54"] as? Data, d.count == 4 {
                    g.dhcpServer = d.map(String.init).joined(separator: ".")
                }
                if let d = dhcp["Option_51"] as? Data, d.count == 4 {
                    g.dhcpLeaseSeconds = d.reduce(0) { ($0 << 8) | Int($1) }
                }
                g.dhcpLeaseStart = dhcp["LeaseStartTime"] as? Date
            }
        }
        return g
    }

    // MARK: ARP

    /// Looks up the MAC address for an IPv4 neighbor (e.g. the router) in the ARP table.
    static func macAddress(forIPv4 ip: String) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        p.arguments = ["-n", ip]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let out = String(data: data, encoding: .utf8),
              let range = out.range(of: #" at ([0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}) "#, options: .regularExpression)
        else { return nil }
        let token = out[range].trimmingCharacters(in: .whitespaces).dropFirst(3)
        return token.split(separator: ":").map { $0.count == 1 ? "0\($0)" : String($0) }.joined(separator: ":").lowercased()
    }

    /// Recovers a MAC address from an EUI-64 IPv6 address (xx:xx:xxff:fexx:xxxx
    /// interface ID), as routers commonly use for their link-local address.
    static func macFromEUI64(_ ipv6: String) -> String? {
        let host = ipv6.split(separator: "%").first.map(String.init) ?? ipv6
        var addr = in6_addr()
        guard inet_pton(AF_INET6, host, &addr) == 1 else { return nil }
        let b = withUnsafeBytes(of: addr) { Array($0) }
        guard b[11] == 0xff, b[12] == 0xfe else { return nil }
        let mac = [b[8] ^ 0x02, b[9], b[10], b[13], b[14], b[15]]
        return mac.map { String(format: "%02x", $0) }.joined(separator: ":")
    }

    // MARK: Public IP

    /// Asks a public echo service for this network's external IP. Only called
    /// when the user presses the button.
    static func fetchPublicIP() async throws -> String {
        var req = URLRequest(url: URL(string: "https://api.ipify.org")!)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
