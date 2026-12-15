// Copyright (c) 2026 LanDen Labs - Dennis Lang
//
// CoreWLAN access: the current Wi-Fi association and a scan of nearby radios.
// Every CoreWLAN object is converted to a plain Sendable struct right away so
// the (blocking) reads can run off the main thread.

import Foundation
import CoreWLAN

// MARK: - Band / channel

enum WiFiBand: String, CaseIterable, Identifiable, Sendable {
    case ghz24 = "2.4 GHz"
    case ghz5 = "5 GHz"
    case ghz6 = "6 GHz"
    case unknown = "?"

    var id: String { rawValue }

    init(_ band: CWChannelBand) {
        switch band {
        case .band2GHz: self = .ghz24
        case .band5GHz: self = .ghz5
        case .band6GHz: self = .ghz6
        default: self = .unknown
        }
    }

    var order: Int {
        switch self {
        case .ghz24: return 0
        case .ghz5: return 1
        case .ghz6: return 2
        case .unknown: return 3
        }
    }
}

struct ChannelInfo: Hashable, Sendable {
    let number: Int
    let band: WiFiBand
    /// Channel width in MHz, nil when CoreWLAN reports it as unknown.
    let widthMHz: Int?

    init(_ ch: CWChannel) {
        number = ch.channelNumber
        band = WiFiBand(ch.channelBand)
        switch ch.channelWidth {
        case .width20MHz: widthMHz = 20
        case .width40MHz: widthMHz = 40
        case .width80MHz: widthMHz = 80
        case .width160MHz: widthMHz = 160
        default: widthMHz = nil
        }
    }

    /// Center frequency of the 20 MHz primary channel.
    var primaryMHz: Int? { WiFiMath.primaryFrequency(channel: number, band: band) }

    /// Full frequency range occupied by the (possibly bonded) channel.
    var span: ClosedRange<Int>? { WiFiMath.span(channel: number, band: band, width: widthMHz) }

    var widthText: String { widthMHz.map { "\($0) MHz" } ?? "—" }

    var frequencyText: String {
        guard let p = primaryMHz else { return "—" }
        return "\(p) MHz"
    }

    var spanText: String {
        guard let s = span else { return "—" }
        return "\(s.lowerBound)–\(s.upperBound) MHz"
    }
}

enum WiFiMath {
    static func primaryFrequency(channel ch: Int, band: WiFiBand) -> Int? {
        switch band {
        case .ghz24: return ch == 14 ? 2484 : 2407 + 5 * ch
        case .ghz5: return 5000 + 5 * ch
        case .ghz6: return ch == 2 ? 5935 : 5950 + 5 * ch
        case .unknown: return nil
        }
    }

    /// Frequency range covered by a channel of the given width. For bonded
    /// 5/6 GHz channels the block is fixed by the band plan, so the primary
    /// channel number is enough. In 2.4 GHz a 40 MHz channel can extend up or
    /// down and CoreWLAN does not say which, so that case returns nil.
    static func span(channel ch: Int, band: WiFiBand, width: Int?) -> ClosedRange<Int>? {
        let w = width ?? 20
        if w == 20 {
            guard let c = primaryFrequency(channel: ch, band: band) else { return nil }
            return (c - 10)...(c + 10)
        }
        let centerChannel: Int?
        switch band {
        case .ghz5:
            centerChannel = bonded5GHzCenter(ch, width: w)
        case .ghz6:
            // 6 GHz 20 MHz channels are 1, 5, 9, ... ; blocks align to channel 1.
            let k = (ch - 1)
            switch w {
            case 40: centerChannel = ch - (k % 8) + 2
            case 80: centerChannel = ch - (k % 16) + 6
            case 160: centerChannel = ch - (k % 32) + 14
            default: centerChannel = nil
            }
        default:
            centerChannel = nil
        }
        guard let cc = centerChannel, let center = primaryFrequency(channel: cc, band: band) else { return nil }
        return (center - w / 2)...(center + w / 2)
    }

    private static func bonded5GHzCenter(_ ch: Int, width: Int) -> Int? {
        // Blocks start at 36 (UNII-1/2/2e) or 149 (UNII-3).
        let base = ch >= 149 ? 149 : 36
        let k = ch - base
        switch width {
        case 40: return ch - (k % 8) + 2
        case 80: return ch - (k % 16) + 6
        case 160:
            switch ch {
            case 36...64: return 50
            case 100...128: return 114
            case 149...177: return 163
            default: return nil
            }
        default: return nil
        }
    }
}

// MARK: - Labels

enum WiFiLabels {
    static func phy(_ mode: CWPHYMode) -> String {
        switch mode {
        case .mode11be: return "Wi-Fi 7 (802.11be)"
        case .mode11ax: return "Wi-Fi 6/6E (802.11ax)"
        case .mode11ac: return "Wi-Fi 5 (802.11ac)"
        case .mode11n: return "Wi-Fi 4 (802.11n)"
        case .mode11g: return "802.11g"
        case .mode11a: return "802.11a"
        case .mode11b: return "802.11b"
        case .modeNone: return "—"
        @unknown default: return "Unknown (\(mode.rawValue))"
        }
    }

    static func shortPhy(_ mode: CWPHYMode) -> String {
        switch mode {
        case .mode11be: return "Wi-Fi 7"
        case .mode11ax: return "Wi-Fi 6"
        case .mode11ac: return "Wi-Fi 5"
        case .mode11n: return "Wi-Fi 4"
        case .mode11g: return "11g"
        case .mode11a: return "11a"
        case .mode11b: return "11b"
        default: return "—"
        }
    }

    static func security(_ s: CWSecurity) -> String {
        switch s {
        case .none: return "Open"
        case .WEP: return "WEP"
        case .wpaPersonal: return "WPA Personal"
        case .wpaPersonalMixed: return "WPA/WPA2 Personal"
        case .wpa2Personal: return "WPA2 Personal"
        case .personal: return "Personal"
        case .dynamicWEP: return "Dynamic WEP"
        case .wpaEnterprise: return "WPA Enterprise"
        case .wpaEnterpriseMixed: return "WPA/WPA2 Enterprise"
        case .wpa2Enterprise: return "WPA2 Enterprise"
        case .enterprise: return "Enterprise"
        case .wpa3Personal: return "WPA3 Personal"
        case .wpa3Enterprise: return "WPA3 Enterprise"
        case .wpa3Transition: return "WPA2/WPA3 Personal"
        case .OWE: return "Enhanced Open (OWE)"
        case .oweTransition: return "OWE Transition"
        case .unknown: return "Unknown"
        @unknown default: return "Unknown (\(s.rawValue))"
        }
    }

    static func interfaceMode(_ m: CWInterfaceMode) -> String {
        switch m {
        case .station: return "Station (client)"
        case .IBSS: return "Ad-hoc (IBSS)"
        case .hostAP: return "Access point"
        case .none: return "Off / not associated"
        @unknown default: return "Unknown"
        }
    }

    /// Security types worth showing for a scanned network, most specific first.
    /// The generic `.personal` / `.enterprise` umbrellas are left out.
    static let scanSecurityOrder: [CWSecurity] = [
        .wpa3Enterprise, .wpa3Personal, .wpa3Transition, .wpa2Enterprise, .wpa2Personal,
        .wpaEnterpriseMixed, .wpaPersonalMixed, .wpaEnterprise, .wpaPersonal,
        .OWE, .oweTransition, .dynamicWEP, .WEP, .none,
    ]

    static let phyOrder: [CWPHYMode] = [.mode11be, .mode11ax, .mode11ac, .mode11n, .mode11g, .mode11a, .mode11b]
}

// MARK: - Models

struct CurrentWiFi: Sendable {
    var interfaceName: String
    var hardwareAddress: String?
    var powerOn: Bool
    var serviceActive: Bool
    var ssid: String?
    var bssid: String?
    var channel: ChannelInfo?
    var rssi: Int
    var noise: Int
    var txRateMbps: Double
    var txPowerMW: Int
    var phyMode: String
    var security: String
    var countryCode: String?
    var interfaceMode: String

    var isAssociated: Bool { channel != nil && rssi != 0 }
    var snr: Int? { (rssi != 0 && noise != 0) ? rssi - noise : nil }
}

struct NearbyNetwork: Identifiable, Hashable, Sendable {
    let id: String
    let ssid: String
    let isHidden: Bool
    let bssid: String
    let channel: ChannelInfo?
    let rssi: Int
    let noise: Int
    let security: String
    let phy: String
    let beaconIntervalMS: Int
    let countryCode: String?
    let isAdHoc: Bool

    // Sort keys for the Table (KeyPathComparator needs Comparable values).
    var bandOrder: Int { channel?.band.order ?? 9 }
    var bandText: String { channel?.band.rawValue ?? "—" }
    var channelNumber: Int { channel?.number ?? 0 }
    var frequency: Int { channel?.primaryMHz ?? 0 }
    var width: Int { channel?.widthMHz ?? 0 }
}

// MARK: - Reader

enum WiFiError: LocalizedError {
    case noInterface
    var errorDescription: String? { "No Wi-Fi interface found on this Mac." }
}

enum WiFiReader {
    static func readCurrent() -> CurrentWiFi? {
        guard let iface = CWWiFiClient.shared().interface() else { return nil }
        return CurrentWiFi(
            interfaceName: iface.interfaceName ?? "en0",
            hardwareAddress: iface.hardwareAddress(),
            powerOn: iface.powerOn(),
            serviceActive: iface.serviceActive(),
            ssid: iface.ssid(),
            bssid: iface.bssid(),
            channel: iface.wlanChannel().map(ChannelInfo.init),
            rssi: iface.rssiValue(),
            noise: iface.noiseMeasurement(),
            txRateMbps: iface.transmitRate(),
            txPowerMW: iface.transmitPower(),
            phyMode: WiFiLabels.phy(iface.activePHYMode()),
            security: WiFiLabels.security(iface.security()),
            countryCode: iface.countryCode(),
            interfaceMode: WiFiLabels.interfaceMode(iface.interfaceMode())
        )
    }

    /// Blocking active scan (typically 2–5 s). Call off the main thread.
    static func scan() throws -> [NearbyNetwork] {
        guard let iface = CWWiFiClient.shared().interface() else { throw WiFiError.noInterface }
        let networks = try iface.scanForNetworks(withName: nil, includeHidden: true)
        return networks.enumerated().map { idx, n in
            let sec = WiFiLabels.scanSecurityOrder.filter { n.supportsSecurity($0) }
            // WPA2/WPA3 transition already implies both; drop the redundant pieces.
            var secLabels = sec.map(WiFiLabels.security)
            if sec.contains(.wpa3Transition) {
                secLabels.removeAll { $0 == "WPA3 Personal" || $0 == "WPA2 Personal" }
            }
            let phy = WiFiLabels.phyOrder.first { n.supportsPHYMode($0) }
            let bssid = n.bssid ?? ""
            return NearbyNetwork(
                id: bssid.isEmpty ? "hidden-\(idx)-\(n.rssiValue)" : bssid,
                ssid: n.ssid ?? "",
                isHidden: (n.ssid ?? "").isEmpty,
                bssid: bssid,
                channel: n.wlanChannel.map(ChannelInfo.init),
                rssi: n.rssiValue,
                noise: n.noiseMeasurement,
                security: secLabels.isEmpty ? "Unknown" : secLabels.joined(separator: ", "),
                phy: phy.map(WiFiLabels.shortPhy) ?? "—",
                beaconIntervalMS: n.beaconInterval,
                countryCode: n.countryCode,
                isAdHoc: n.ibss
            )
        }
    }
}
