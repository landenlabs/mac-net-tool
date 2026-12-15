// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI
import Charts

private struct ChannelCount: Identifiable {
    var id: Int { channel }
    let channel: Int
    let count: Int
    let strongest: Int
}

struct ChannelsView: View {
    @EnvironmentObject var model: NetworkModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if model.nearby.isEmpty {
                    Text(model.isScanning ? "Scanning…" : "No scan results yet. Press Scan in the toolbar.")
                        .foregroundStyle(.secondary)
                }
                ForEach([WiFiBand.ghz24, .ghz5, .ghz6]) { band in
                    let nets = model.nearby.filter { $0.channel?.band == band }
                    if !nets.isEmpty {
                        bandCard(band, nets)
                    }
                }
            }
            .padding()
        }
    }

    private func bandCard(_ band: WiFiBand, _ nets: [NearbyNetwork]) -> some View {
        let counts = Dictionary(grouping: nets, by: \.channelNumber)
            .map { ChannelCount(channel: $0.key, count: $0.value.count, strongest: $0.value.map(\.rssi).max() ?? -100) }
            .sorted { $0.channel < $1.channel }
        let current = model.current?.channel?.band == band ? model.current?.channel?.number : nil

        return Card(title: "\(band.rawValue) — \(nets.count) radio\(nets.count == 1 ? "" : "s") on \(counts.count) channel\(counts.count == 1 ? "" : "s")", systemImage: "chart.bar") {
            VStack(alignment: .leading, spacing: 8) {
                Chart(counts) { c in
                    BarMark(x: .value("Channel", String(c.channel)), y: .value("Radios", c.count))
                        .foregroundStyle(c.channel == current ? Color.accentColor : SignalQuality.color(c.strongest).opacity(0.7))
                        .annotation(position: .top) {
                            Text("\(c.count)").font(.caption2).foregroundStyle(.secondary)
                        }
                }
                .chartXAxisLabel("Channel")
                .chartYAxisLabel("Radios")
                .frame(height: 170)

                HStack(spacing: 16) {
                    if let cur = current {
                        Label("Your channel: \(cur)", systemImage: "square.fill").foregroundStyle(Color.accentColor)
                    }
                    Text("Bar color = strongest signal on that channel").foregroundStyle(.secondary)
                    Spacer()
                    if let tip = suggestion(band, nets) {
                        Text(tip).foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
            }
        }
    }

    /// Least-crowded channel hint. 2.4 GHz only has three non-overlapping
    /// channels (1/6/11); a radio within ±4 channels interferes.
    private func suggestion(_ band: WiFiBand, _ nets: [NearbyNetwork]) -> String? {
        let candidates: [Int]
        let overlap: Int
        switch band {
        case .ghz24: candidates = [1, 6, 11]; overlap = 4
        case .ghz5: candidates = [36, 40, 44, 48, 149, 153, 157, 161, 165]; overlap = 0
        default: return nil
        }
        let scored = candidates.map { ch -> (Int, Int) in
            (ch, nets.filter { abs($0.channelNumber - ch) <= overlap }.count)
        }
        guard let best = scored.min(by: { $0.1 < $1.1 }) else { return nil }
        return "Least crowded\(band == .ghz5 ? " non-DFS" : ""): ch \(best.0) (\(best.1) radio\(best.1 == 1 ? "" : "s") nearby)"
    }
}
