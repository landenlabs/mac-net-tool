// Copyright (c) 2026 LanDen Labs - Dennis Lang

import Foundation
import CoreLocation
import AppKit

/// Location permission. macOS (14.4+) returns nil for every SSID and BSSID
/// unless the app holds Location Services authorization.
@MainActor
final class LocationAuth: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var status: CLAuthorizationStatus
    private let manager = CLLocationManager()
    var onAuthorized: (() -> Void)?

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
    }

    var isAuthorized: Bool {
        status == .authorizedAlways || status == .authorized
    }

    var statusText: String {
        switch status {
        case .notDetermined: return "Not requested yet"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        default: return isAuthorized ? "Allowed" : "Unknown"
        }
    }

    func request() {
        manager.requestWhenInUseAuthorization()
        // On macOS the prompt is sometimes only shown once location updates start.
        manager.startUpdatingLocation()
    }

    func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            self.status = s
            if self.isAuthorized {
                self.manager.stopUpdatingLocation()
                self.onAuthorized?()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Location itself is never used; stop as soon as permission is settled.
        Task { @MainActor in self.manager.stopUpdatingLocation() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

@MainActor
final class NetworkModel: ObservableObject {
    @Published var current: CurrentWiFi?
    @Published var global = GlobalNet()
    @Published var interfaces: [InterfaceInfo] = []
    @Published var nearby: [NearbyNetwork] = []
    @Published var isScanning = false
    @Published var lastScan: Date?
    @Published var scanError: String?
    @Published var lastRefresh: Date?

    @Published var publicIP: String?
    @Published var publicIPError: String?
    @Published var publicIPLoading = false

    @Published var autoScan = UserDefaults.standard.bool(forKey: "autoScan") {
        didSet {
            UserDefaults.standard.set(autoScan, forKey: "autoScan")
            configureScanTimer()
        }
    }

    let location = LocationAuth()
    private var refreshTimer: Timer?
    private var scanTimer: Timer?
    private var refreshInFlight = false

    static let refreshInterval: TimeInterval = 3
    static let autoScanInterval: TimeInterval = 30

    func start() {
        location.onAuthorized = { [weak self] in
            self?.refresh()
            self?.scan()
        }
        if location.status == .notDetermined {
            location.request()
        }
        refresh()
        scan()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        configureScanTimer()
    }

    private func configureScanTimer() {
        scanTimer?.invalidate()
        scanTimer = nil
        guard autoScan else { return }
        scanTimer = Timer.scheduledTimer(withTimeInterval: Self.autoScanInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scan() }
        }
    }

    /// Re-reads the current association, interfaces, routers and DNS (cheap).
    func refresh() {
        guard !refreshInFlight else { return }
        refreshInFlight = true
        let prevRouter = global.routerV4
        let prevMAC = global.gatewayMAC
        Task.detached(priority: .userInitiated) {
            let wifi = WiFiReader.readCurrent()
            var g = NetReader.readGlobal()
            let ifs = NetReader.readInterfaces()
            if let r = g.routerV4 {
                g.gatewayMAC = (r == prevRouter && prevMAC != nil) ? prevMAC : NetReader.macAddress(forIPv4: r)
            }
            // The ARP table can be withheld from apps without Location access;
            // fall back to the MAC embedded in the router's EUI-64 IPv6 address.
            if g.gatewayMAC == nil, let r6 = g.routerV6, let mac = NetReader.macFromEUI64(r6) {
                g.gatewayMAC = mac
                g.gatewayMACFromIPv6 = true
            }
            let globalNet = g
            await MainActor.run {
                self.current = wifi
                self.global = globalNet
                self.interfaces = ifs
                self.lastRefresh = Date()
                self.refreshInFlight = false
            }
        }
    }

    /// Active scan for nearby access points (slow, 2–5 s).
    func scan() {
        guard !isScanning else { return }
        isScanning = true
        Task.detached(priority: .userInitiated) {
            let result = Result { try WiFiReader.scan() }
            await MainActor.run {
                self.isScanning = false
                switch result {
                case .success(let nets):
                    self.nearby = nets
                    self.scanError = nil
                    self.lastScan = Date()
                case .failure(let err):
                    self.scanError = err.localizedDescription
                }
            }
        }
    }

    func lookupPublicIP() {
        publicIPLoading = true
        publicIPError = nil
        Task {
            do {
                publicIP = try await NetReader.fetchPublicIP()
            } catch {
                publicIPError = error.localizedDescription
            }
            publicIPLoading = false
        }
    }

    // MARK: Derived

    /// Radios (BSSIDs) in the last scan that broadcast the connected SSID —
    /// the other band(s) of the same router, or other mesh nodes.
    var radiosOfCurrentNetwork: [NearbyNetwork] {
        guard let ssid = current?.ssid, !ssid.isEmpty else { return [] }
        return nearby.filter { $0.ssid == ssid }.sorted { $0.rssi > $1.rssi }
    }

    func isConnected(_ n: NearbyNetwork) -> Bool {
        guard let b = current?.bssid, !b.isEmpty else { return false }
        return n.bssid.caseInsensitiveCompare(b) == .orderedSame
    }
}
