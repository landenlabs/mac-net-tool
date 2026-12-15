<table border="0">
  <tr>
    <td>
      <!-- VERSION -->v6.12.10
      <!-- DATE -->14-Dec-2026<br>
      macOS<br>
      <a href="https://landenlabs.com">Home</a>
    </td>
    <td>
      <a href="https://landenlabs.com">
        <img src="screens/landenlabs.gif" width="300" alt="LanDen Labs">
      </a>
    </td>
  </tr>
</table>

# Mac Net Tool

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/license-Apache-green)

A native SwiftUI **Wi-Fi and network inspector** for macOS. Shows the router you are connected to, every nearby router radio with its SSID, band, channel and frequency, a channel-congestion chart, and the details of every network interface.

**By [LanDen Labs](https://github.com/landenlabs) (2026)**

---

## Features

| Tab | Shows |
|---|---|
| **Connection** | SSID, BSSID, band (2.4 / 5 / 6 GHz), channel, primary frequency, channel width, occupied spectrum range, Wi-Fi standard (Wi-Fi 4/5/6/6E/7), security, RSSI with a quality bar, noise, SNR, Tx rate, Tx power, country code. All radios that broadcast the same SSID (other bands / mesh nodes). Router IPv4/IPv6, router MAC, DHCP server and lease, DNS servers and search domains, public IP (on request), host names. |
| **Nearby Networks** | Sortable table of every radio seen in a scan: SSID, BSSID, band, channel, frequency, width, signal, security, standard. Filter by band, search by SSID/BSSID, or group by network name. Right-click → Copy (tab-separated). |
| **Channels** | Bar chart per band of how many radios use each channel, your channel highlighted, plus a least-crowded channel hint (1/6/11 for 2.4 GHz, non-DFS channels for 5 GHz). |
| **Interfaces** | Every interface (Wi-Fi, Ethernet, VPN tunnels, bridges, …) with status, type, MAC (private addresses flagged), IPv4/IPv6 with prefix, MTU and link speed. |

Connection details refresh every 3 s. Scans run on demand (toolbar or ⇧⌘S) or every 30 s with **Auto-scan** enabled.

## Screenshots

Network names, MAC/BSSID addresses, IPv6 addresses and host names have been masked in these samples.

### Connection
![Connection tab](screens/connections.png)

### Nearby Networks
![Nearby Networks tab](screens/nearby-networks.png)

### Channels
![Channels tab](screens/channels.png)

### Interfaces
![Interfaces tab](screens/interfaces.png)

## Location permission

Since macOS 14.4, Apple hides Wi-Fi network names (SSID) and router addresses (BSSID) from any app that does not have **Location Services** permission. On first launch the app asks for it; your location itself is never read. If you denied it, use the **Open Location Settings** button in the yellow banner and enable *Mac Net Tool*.

Everything else (band, channel, frequency, signal, interfaces, router, DNS) works without the permission.

Because the build is ad-hoc signed, macOS may ask again after you rebuild the app.

## Build & run

Requires Xcode (or the Command Line Tools) with Swift 5.9+.

```
./run.sh
```

This builds a release binary, wraps it in `/Applications/MacNetTool.app` (a real bundle is required for the Location prompt), signs it ad hoc and launches it. Install elsewhere with `INSTALL_DIR=~/Applications ./build_app.sh`.

## Notes

- Frequencies: the *primary* frequency is the 20 MHz control channel. *Occupied spectrum* is the full bonded block (for 40/80/160 MHz channels in 5 and 6 GHz). In 2.4 GHz, macOS does not report whether a 40 MHz channel extends up or down, so that range is left blank.
- The router MAC comes from the ARP table. If that is unavailable it is recovered from the router's EUI-64 IPv6 link-local address and marked *(from IPv6 address)*.
- **Public IP** sends one request to `api.ipify.org`, only when you press the button.

## Source layout

| File | Purpose |
|---|---|
| `WiFiReader.swift` | CoreWLAN: current association, scanning, band/frequency math |
| `NetReader.swift` | getifaddrs interfaces, SystemConfiguration routers/DNS/DHCP, ARP |
| `NetworkModel.swift` | Observable state, timers, Location permission |
| `*View.swift` | SwiftUI tabs |
