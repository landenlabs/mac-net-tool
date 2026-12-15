// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

struct ConnectionView: View {
    @EnvironmentObject var model: NetworkModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                wifiCard
                if !model.radiosOfCurrentNetwork.isEmpty {
                    radiosCard
                }
                HStack(alignment: .top, spacing: 14) {
                    routerCard
                    dnsCard
                }
                hostCard
                if let t = model.lastRefresh {
                    Text("Updated \(t.shortTime) · refreshes every \(Int(NetworkModel.refreshInterval)) s")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
    }

    // MARK: Wi-Fi

    @ViewBuilder private var wifiCard: some View {
        Card(title: "Wi-Fi", systemImage: "wifi") {
            if let w = model.current {
                if !w.powerOn {
                    Text("Wi-Fi is turned off (\(w.interfaceName)).").foregroundStyle(.secondary)
                } else if !w.isAssociated {
                    Text("Wi-Fi is on but not connected to a network (\(w.interfaceName)).").foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .top, spacing: 30) {
                        InfoGrid {
                            InfoRow("Network (SSID)", w.ssid ?? "Hidden – needs Location access")
                            InfoRow("Router radio (BSSID)", w.bssid ?? "Hidden – needs Location access")
                            InfoRow("Band", w.channel?.band.rawValue)
                            InfoRow("Channel", w.channel.map { "\($0.number)" })
                            InfoRow("Primary frequency", w.channel?.frequencyText)
                            InfoRow("Channel width", w.channel?.widthText)
                            InfoRow("Occupied spectrum", w.channel?.spanText)
                            InfoRow("Standard", w.phyMode)
                            InfoRow("Security", w.security)
                        }
                        InfoGrid {
                            InfoRow(label: "Signal (RSSI)") {
                                HStack {
                                    SignalBar(rssi: w.rssi)
                                    Text(SignalQuality.label(w.rssi)).foregroundStyle(.secondary)
                                }
                            }
                            InfoRow("Noise", "\(w.noise) dBm")
                            InfoRow("SNR", w.snr.map { "\($0) dB" })
                            InfoRow("Tx rate", String(format: "%.0f Mbps", w.txRateMbps))
                            InfoRow("Tx power", "\(w.txPowerMW) mW")
                            InfoRow("Country code", w.countryCode)
                            InfoRow("Mode", w.interfaceMode)
                            InfoRow("Interface", w.interfaceName)
                            InfoRow("Hardware MAC", w.hardwareAddress)
                        }
                    }
                }
            } else {
                Text("No Wi-Fi interface found.").foregroundStyle(.secondary)
            }
        }
    }

    private var radiosCard: some View {
        Card(title: "Radios broadcasting this network (\(model.radiosOfCurrentNetwork.count))",
             systemImage: "point.3.connected.trianglepath.dotted") {
            VStack(alignment: .leading, spacing: 4) {
                Text("Each BSSID is one radio: another band on the same router, or a separate mesh node / access point.")
                    .font(.caption).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 4) {
                    GridRow {
                        Text("")
                        Text("BSSID").bold()
                        Text("Band").bold()
                        Text("Channel").bold()
                        Text("Frequency").bold()
                        Text("Width").bold()
                        Text("Signal").bold()
                    }
                    ForEach(model.radiosOfCurrentNetwork) { n in
                        let connected = model.isConnected(n)
                        GridRow {
                            Image(systemName: connected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(connected ? .green : .secondary)
                                .help(connected ? "Connected to this radio" : "")
                            Text(n.bssid).monospaced().textSelection(.enabled)
                            Text(n.bandText)
                            Text("\(n.channelNumber)")
                            Text(n.channel?.frequencyText ?? "—")
                            Text(n.channel?.widthText ?? "—")
                            SignalBar(rssi: n.rssi)
                        }
                        .fontWeight(connected ? .semibold : .regular)
                    }
                }
            }
        }
    }

    // MARK: Router / DNS / host

    private var routerCard: some View {
        let g = model.global
        return Card(title: "Router / Gateway", systemImage: "wifi.router") {
            InfoGrid {
                InfoRow("Primary service", g.primaryServiceName.map { "\($0) (\(g.primaryInterface ?? "?"))" } ?? g.primaryInterface)
                InfoRow("Gateway (IPv4)", g.routerV4)
                InfoRow("Gateway MAC", g.gatewayMAC.map { g.gatewayMACFromIPv6 ? "\($0) (from IPv6 address)" : $0 })
                InfoRow("Gateway (IPv6)", g.routerV6)
                InfoRow("DHCP server", g.dhcpServer)
                InfoRow("Lease obtained", g.dhcpLeaseStart?.formatted(date: .abbreviated, time: .shortened))
                InfoRow("Lease expires", g.dhcpLeaseExpires?.formatted(date: .abbreviated, time: .shortened))
                InfoRow(label: "Public IP") {
                    HStack {
                        if model.publicIPLoading {
                            ProgressView().controlSize(.small)
                        } else if let ip = model.publicIP {
                            Text(ip)
                        } else if let err = model.publicIPError {
                            Text(err).foregroundStyle(.red).lineLimit(1)
                        }
                        Button(model.publicIP == nil ? "Look up" : "Refresh") { model.lookupPublicIP() }
                            .controlSize(.small)
                            .help("Asks api.ipify.org for your external address")
                    }
                }
            }
        }
    }

    private var dnsCard: some View {
        let g = model.global
        return Card(title: "DNS", systemImage: "server.rack") {
            InfoGrid {
                InfoRow("Servers", g.dnsServers.isEmpty ? nil : g.dnsServers.joined(separator: "\n"))
                InfoRow("Search domains", g.searchDomains.isEmpty ? nil : g.searchDomains.joined(separator: "\n"))
                InfoRow("Domain", g.domainName)
            }
        }
    }

    private var hostCard: some View {
        let g = model.global
        let primary = model.interfaces.first { $0.name == g.primaryInterface }
        return Card(title: "This Mac", systemImage: "desktopcomputer") {
            InfoGrid {
                InfoRow("Computer name", g.computerName)
                InfoRow("Local hostname", g.localHostName)
                InfoRow("IPv4 address", primary?.ipv4.map(\.text).joined(separator: "\n"))
                InfoRow("IPv6 address", primary?.ipv6.joined(separator: "\n"))
                InfoRow("MTU", primary.map { "\($0.mtu)" })
            }
        }
    }
}
