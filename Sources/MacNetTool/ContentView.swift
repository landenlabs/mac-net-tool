// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

enum Section: String, CaseIterable, Identifiable, Hashable {
    case connection = "Connection"
    case nearby = "Nearby Networks"
    case channels = "Channels"
    case interfaces = "Interfaces"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .connection: return "wifi"
        case .nearby: return "antenna.radiowaves.left.and.right"
        case .channels: return "chart.bar.xaxis"
        case .interfaces: return "network"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: NetworkModel
    @EnvironmentObject var location: LocationAuth
    @State private var section: Section? = .connection

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { s in
                Label(s.rawValue, systemImage: s.icon).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                if !location.isAuthorized {
                    LocationBanner()
                }
                switch section ?? .connection {
                case .connection: ConnectionView()
                case .nearby: NearbyView()
                case .channels: ChannelsView()
                case .interfaces: InterfacesView()
                }
            }
            .navigationTitle(section?.rawValue ?? "Mac Net Tool")
        }
        .toolbar {
            ToolbarItemGroup {
                if model.isScanning {
                    ProgressView().controlSize(.small)
                }
                Toggle(isOn: $model.autoScan) {
                    Label("Auto-scan", systemImage: "timer")
                }
                .help("Scan for nearby networks every \(Int(NetworkModel.autoScanInterval)) seconds")
                Button { model.scan() } label: {
                    Label("Scan", systemImage: "dot.radiowaves.left.and.right")
                }
                .help("Scan for nearby Wi-Fi networks (⇧⌘S)")
                .disabled(model.isScanning)
                Button { model.refresh() } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh connection details (⌘R)")
            }
        }
    }
}

struct LocationBanner: View {
    @EnvironmentObject var location: LocationAuth

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "location.slash.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Network names (SSID) and router addresses (BSSID) are hidden")
                    .fontWeight(.semibold)
                Text("macOS only reveals them to apps that have Location access. Location status: \(location.statusText).")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if location.status == .notDetermined {
                Button("Allow Location Access") { location.request() }
            } else {
                Button("Open Location Settings") { location.openSettings() }
            }
        }
        .padding(10)
        .background(.orange.opacity(0.12))
    }
}
