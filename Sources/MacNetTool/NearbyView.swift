// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

enum BandFilter: String, CaseIterable, Identifiable {
    case all = "All bands"
    case ghz24 = "2.4 GHz"
    case ghz5 = "5 GHz"
    case ghz6 = "6 GHz"
    var id: String { rawValue }

    func matches(_ n: NearbyNetwork) -> Bool {
        switch self {
        case .all: return true
        case .ghz24: return n.channel?.band == .ghz24
        case .ghz5: return n.channel?.band == .ghz5
        case .ghz6: return n.channel?.band == .ghz6
        }
    }
}

struct SSIDGroup: Identifiable {
    var id: String { ssid }
    let ssid: String
    let radios: [NearbyNetwork]
    var bestRSSI: Int { radios.map(\.rssi).max() ?? -100 }
    var bands: String {
        Set(radios.compactMap { $0.channel?.band })
            .sorted { $0.order < $1.order }.map(\.rawValue).joined(separator: " + ")
    }
}

struct NearbyView: View {
    @EnvironmentObject var model: NetworkModel
    @State private var search = ""
    @State private var band: BandFilter = .all
    @State private var grouped = false
    @State private var selection = Set<NearbyNetwork.ID>()
    @State private var sortOrder = [KeyPathComparator(\NearbyNetwork.rssi, order: .reverse)]

    private var filtered: [NearbyNetwork] {
        model.nearby.filter { n in
            band.matches(n) && (search.isEmpty
                || n.ssid.localizedCaseInsensitiveContains(search)
                || n.bssid.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Band", selection: $band) {
                    ForEach(BandFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 360)
                Toggle("Group by network name", isOn: $grouped)
                Spacer()
                statusText
            }
            .padding(10)
            Divider()
            if grouped { groupedList } else { table }
        }
        .searchable(text: $search, prompt: "SSID or BSSID")
    }

    private var statusText: some View {
        Group {
            if let err = model.scanError {
                Text(err).foregroundStyle(.red)
            } else if model.isScanning && model.nearby.isEmpty {
                Text("Scanning…")
            } else {
                let ssids = Set(filtered.map(\.ssid)).count
                Text("\(filtered.count) radio\(filtered.count == 1 ? "" : "s") · \(ssids) network\(ssids == 1 ? "" : "s")" + (model.lastScan.map { " · scanned \($0.shortTime)" } ?? ""))
            }
        }
        .font(.callout).foregroundStyle(.secondary)
    }

    private var table: some View {
        Table(filtered.sorted(using: sortOrder), selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Network (SSID)", value: \.ssid) { n in
                HStack(spacing: 4) {
                    if model.isConnected(n) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            .help("Connected")
                    }
                    Text(n.isHidden ? "‹hidden›" : n.ssid)
                        .foregroundStyle(n.isHidden ? .secondary : .primary)
                        .fontWeight(model.isConnected(n) ? .semibold : .regular)
                }
            }
            .width(min: 140, ideal: 200)
            TableColumn("BSSID", value: \.bssid) { n in
                Text(n.bssid.isEmpty ? "—" : n.bssid).monospaced()
            }
            .width(min: 130, ideal: 140)
            TableColumn("Band", value: \.bandOrder) { n in Text(n.bandText) }
                .width(60)
            TableColumn("Ch", value: \.channelNumber) { n in Text("\(n.channelNumber)").monospacedDigit() }
                .width(40)
            TableColumn("Frequency", value: \.frequency) { n in Text(n.channel?.frequencyText ?? "—").monospacedDigit() }
                .width(80)
            TableColumn("Width", value: \.width) { n in Text(n.channel?.widthText ?? "—") }
                .width(65)
            TableColumn("Signal", value: \.rssi) { n in SignalBar(rssi: n.rssi) }
                .width(min: 120, ideal: 130)
            TableColumn("Security", value: \.security) { n in Text(n.security).lineLimit(1).help(n.security) }
                .width(min: 100, ideal: 150)
            TableColumn("Standard", value: \.phy) { n in Text(n.phy) }
                .width(70)
        }
        .contextMenu(forSelectionType: NearbyNetwork.ID.self) { ids in
            Button("Copy") { copy(ids) }
        }
    }

    private var groupedList: some View {
        let groups = Dictionary(grouping: filtered, by: \.ssid)
            .map { SSIDGroup(ssid: $0.key, radios: $0.value.sorted { $0.rssi > $1.rssi }) }
            .sorted { $0.bestRSSI > $1.bestRSSI }
        return List {
            ForEach(groups) { g in
                DisclosureGroup {
                    ForEach(g.radios) { n in
                        HStack(spacing: 14) {
                            Image(systemName: model.isConnected(n) ? "checkmark.circle.fill" : "dot.radiowaves.right")
                                .foregroundStyle(model.isConnected(n) ? .green : .secondary)
                            Text(n.bssid).monospaced().frame(width: 140, alignment: .leading)
                            Text(n.bandText).frame(width: 55, alignment: .leading)
                            Text("ch \(n.channelNumber)").frame(width: 50, alignment: .leading)
                            Text(n.channel?.frequencyText ?? "—").frame(width: 80, alignment: .leading)
                            Text(n.channel?.widthText ?? "—").frame(width: 60, alignment: .leading)
                            SignalBar(rssi: n.rssi)
                            Text(n.phy).foregroundStyle(.secondary)
                        }
                        .textSelection(.enabled)
                    }
                } label: {
                    HStack {
                        Text(g.ssid.isEmpty ? "‹hidden›" : g.ssid).fontWeight(.semibold)
                        Text("\(g.radios.count) radio\(g.radios.count == 1 ? "" : "s") · \(g.bands)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(g.radios.first?.security ?? "").foregroundStyle(.secondary).lineLimit(1)
                        SignalBar(rssi: g.bestRSSI)
                    }
                }
            }
        }
    }

    private func copy(_ ids: Set<NearbyNetwork.ID>) {
        let rows = filtered.filter { ids.contains($0.id) }.map { n in
            [n.ssid, n.bssid, n.bandText, "\(n.channelNumber)", n.channel?.frequencyText ?? "",
             n.channel?.widthText ?? "", "\(n.rssi) dBm", n.security, n.phy].joined(separator: "\t")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(rows.joined(separator: "\n"), forType: .string)
    }
}
