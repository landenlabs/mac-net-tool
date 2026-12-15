// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

struct InterfacesView: View {
    @EnvironmentObject var model: NetworkModel
    @AppStorage("showInactiveInterfaces") private var showInactive = false

    private var shown: [InterfaceInfo] {
        let list = showInactive ? model.interfaces : model.interfaces.filter { $0.isUp && $0.hasAddresses && !$0.isLoopback }
        // Primary interface first, then by name.
        return list.sorted {
            let p0 = $0.name == model.global.primaryInterface, p1 = $1.name == model.global.primaryInterface
            return p0 != p1 ? p0 : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("Show inactive, loopback and address-less interfaces", isOn: $showInactive)
                Spacer()
                Text("\(shown.count) of \(model.interfaces.count) interfaces").foregroundStyle(.secondary)
            }
            .padding(10)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(shown) { i in card(i) }
                }
                .padding()
            }
        }
    }

    private func card(_ i: InterfaceInfo) -> some View {
        let primary = i.name == model.global.primaryInterface
        return GroupBox {
            InfoGrid {
                InfoRow("Status", [i.isUp ? "Up" : "Down", i.isRunning ? "running" : nil]
                    .compactMap { $0 }.joined(separator: ", "))
                InfoRow("Type", friendlyKind(i.kind))
                InfoRow("MAC address", i.mac.map { isPrivateMAC($0) ? "\($0)  (private / randomized)" : $0 })
                InfoRow("IPv4", i.ipv4.isEmpty ? nil : i.ipv4.map(\.text).joined(separator: "\n"))
                InfoRow("IPv6", i.ipv6.isEmpty ? nil : i.ipv6.joined(separator: "\n"))
                InfoRow("MTU", i.mtu > 0 ? "\(i.mtu)" : nil)
                InfoRow("Link speed", formatBitRate(i.baudRate))
            }
            .padding(6)
        } label: {
            HStack {
                Circle().fill(i.isUp && i.isRunning ? .green : .gray).frame(width: 8, height: 8)
                Text(i.title).font(.headline)
                if primary {
                    Text("PRIMARY")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.2), in: Capsule())
                }
            }
        }
    }
}
