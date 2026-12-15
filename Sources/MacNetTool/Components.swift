// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

/// Label / value grid used by every detail card.
struct InfoGrid<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 6) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InfoRow<Value: View>: View {
    let label: String
    @ViewBuilder var value: Value

    var body: some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            value
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension InfoRow where Value == Text {
    init(_ label: String, _ value: String?) {
        self.label = label
        self.value = Text(value?.isEmpty == false ? value! : "—")
    }
}

struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        GroupBox {
            content.padding(6)
        } label: {
            Label(title, systemImage: systemImage).font(.headline)
        }
    }
}

enum SignalQuality {
    static func label(_ rssi: Int) -> String {
        switch rssi {
        case -50...0: return "Excellent"
        case -60 ..< -50: return "Good"
        case -70 ..< -60: return "Fair"
        case -80 ..< -70: return "Weak"
        default: return "Very weak"
        }
    }

    static func color(_ rssi: Int) -> Color {
        switch rssi {
        case -60...0: return .green
        case -70 ..< -60: return .yellow
        case -80 ..< -70: return .orange
        default: return .red
        }
    }

    /// 0…1, mapping -90 dBm → 0 and -30 dBm → 1.
    static func fraction(_ rssi: Int) -> Double {
        min(1, max(0, Double(rssi + 90) / 60))
    }
}

struct SignalBar: View {
    let rssi: Int
    var showText = true

    var body: some View {
        HStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(SignalQuality.color(rssi))
                        .frame(width: geo.size.width * SignalQuality.fraction(rssi))
                }
            }
            .frame(width: 60, height: 7)
            if showText {
                Text("\(rssi) dBm").monospacedDigit()
            }
        }
        .help(SignalQuality.label(rssi))
    }
}

extension Date {
    var shortTime: String { formatted(date: .omitted, time: .standard) }
}

/// A MAC with the "locally administered" bit set is a private (randomized)
/// address, which macOS uses per Wi-Fi network instead of the hardware MAC.
func isPrivateMAC(_ mac: String) -> Bool {
    guard let first = UInt8(mac.prefix(2), radix: 16) else { return false }
    return first & 0x02 != 0
}

func friendlyKind(_ kind: String?) -> String? {
    switch kind {
    case "IEEE80211": return "Wi-Fi (802.11)"
    case "Ethernet": return "Ethernet"
    case "Bridge": return "Bridge"
    case "PPP": return "PPP"
    case "VLAN": return "VLAN"
    case "Bond": return "Bond"
    default: return kind
    }
}

func formatBitRate(_ bps: UInt64) -> String {
    guard bps > 0 else { return "—" }
    let v = Double(bps)
    if v >= 1e9 { return String(format: "%.1f Gbps", v / 1e9) }
    if v >= 1e6 { return String(format: "%.0f Mbps", v / 1e6) }
    return String(format: "%.0f kbps", v / 1e3)
}
