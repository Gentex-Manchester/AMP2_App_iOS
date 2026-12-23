//
//  PacketConsoleView.swift
//  AMP2_App_iOS
//
//  Debug BLE diagnostics, like Android's Developer Options console.
//

import CoreBluetooth
import SwiftUI

struct PacketConsoleView: View {
    @Environment(HeadsetStack.self) private var headsetStack

    @State private var lastError: String?
    @State private var selectedSetting: LTCSetting = .team
    @State private var zoneWatch: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                statusSection
                discoverySection
                if headsetStack.session.state.isConnected {
                    identitySection
                    settingsSection
                    writeTestSection
                    readSection
                }
                logSection
            }
            .padding(.horizontal)
            .padding(.bottom, 40)
        }
        .navigationTitle("Packet Console")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Packet Console")
                    .font(.ibmPlexSans(size: 28, weight: .bold))
            }
        }
    }

    // MARK: - Status

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            row("State", statusText)
            if let headset = headsetStack.session.savedHeadset {
                row("Headset", headset.name)
                row("Found via", headset.source == .systemConnected ? "system connection" : "scan")
            }
            if let partNumber = headsetStack.identity.product {
                row("Part number", partNumber.partNumber)
            }
            if let firmwareVersion = headsetStack.identity.firmware {
                row("Firmware version", firmwareVersion.versionNumber)
            }
            if let hardwareSupport = headsetStack.identity.hardwareSupport {
                row("Supports LTC", hardwareSupport.supportsLtc ? "True" : "False")
                row("Region lock on", hardwareSupport.supportsRegionLock ? "True" : "False")
            }
            if let userSettings = headsetStack.identity.userSettings {
                row("Battery chemistry", userSettings.batteryChemistry?.displayName ?? "Not provided")
                row("BT enabled at start", userSettings.btEnabledAtStart ? "True" : "False")
                row("BT paired", userSettings.btPaired ? "True" : "False")
                row("HT volume at start", userSettings.htVolumeAtStart?.displayName ?? "Not provided")
                row("Use boom mic", userSettings.useBoomMic ? "True" : "False")
            }
            if let lastError {
                Text(lastError)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Color("Primary"))
            }

            // The usual failure is no Bluetooth Classic connection; only the
            // recovery text says so.
            if case .failed(let error) = headsetStack.session.state,
               let suggestion = error.recoverySuggestion {
                Text(suggestion)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 16)
    }

    private var statusText: String {
        switch headsetStack.session.state {
        case .disconnected: return headsetStack.session.isDiscovering ? "scanning…" : "disconnected"
        case .connecting: return "connecting…"
        case .connected: return "connected"
        case .failed(let error): return "failed — \(error.localizedDescription)"
        }
    }

    // MARK: - Discovery

    private var discoverySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                consoleButton("Discover") {
                    lastError = nil
                    headsetStack.session.startDiscovery()
                }
                consoleButton("Disconnect") { headsetStack.session.disconnect() }
            }

            // Every BLE device in range. Seen here but not under Discover means
            // the headsets-only filter excludes it.
            consoleButton("Scan everything (unfiltered)") {
                lastError = nil
                headsetStack.session.startDiscovery(mode: .unfiltered)
            }
            
            consoleButton("Clear saved headset") {
                headsetStack.session.resetSavedHeadset()
            }

            ForEach(headsetStack.session.discoveredHeadsets) { headset in
                DiscoveredHeadsetButton(
                    discoveredHeadset: headset,
                    action: {
                        lastError = nil
                        headsetStack.session.connect(headset)
                    },
                    debug: true
                )
            }
        }
    }

    // MARK: - Identity

    private var identitySection: some View {
        VStack {
            consoleButton("Query identity") {
                headsetStack.identity.refresh()
            }
        }
    }

    // MARK: - Live Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Live settings")
                    .font(.ibmPlexSans(size: 18, weight: .bold))
                Spacer()
                Text(headsetStack.settings.isPolling ? "polling" : "idle")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(headsetStack.settings.isPolling ? .green : .secondary)
            }

            // `confirmed`, not `settings`: show only what the headset reported.
            let settings = headsetStack.settings.confirmed
            row("Team", value(settings.team?.displayName, .team))
            row("Security key", value(settings.securityKey?.rawValue, .securityKey))
            row("LTC mode", value(settings.ltcMode?.displayName, .ltcMode))
            row("VAD threshold", value(settings.vadThreshold.map(String.init), .vadThreshold))
            row("Tx power", value(settings.txPower?.displayName, .txPower))
            row("LTC volume", value(settings.ltcVolume.map(String.init), .ltcVolume))
            row("Zone", value(settings.zone?.displayName, .zone))

            row("Active team", activeTeamText)

            if let failure = headsetStack.settings.lastFailure {
                Text("\(failure.setting.displayName): \(String(describing: failure.reason))")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Color("Primary"))
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                consoleButton(headsetStack.settings.isPolling ? "Stop polling" : "Start polling") {
                    headsetStack.settings.isPolling ? headsetStack.settings.stopPolling() : headsetStack.settings.startPolling()
                }
                consoleButton("Poll once") { headsetStack.settings.pollOnce() }
            }
            .padding(.top, 6)
        }
    }

    /// Distinguishes "not read yet" from an undocumented byte, which the headset does send.
    private func value(_ known: String?, _ setting: LTCSetting) -> String {
        if let known { return known }
        if let raw = headsetStack.settings.confirmed.unrecognized[setting] {
            return String(format: "undocumented (0x%02X)", raw)
        }
        return "—"
    }

    private var activeTeamText: String {
        headsetStack.settings.confirmed.team?.displayName ?? "—"
    }

    // MARK: - Isolated Writes

    /// Raw writes with polling stopped. If a write works here but not on the
    /// Headset screen, the post-write lull is too short.
    private var writeTestSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Isolated write test")
                .font(.ibmPlexSans(size: 18, weight: .bold))

            Text(headsetStack.settings.isPolling
                 ? "Stop polling first, then write."
                 : "Polling stopped — writes go out alone.")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(headsetStack.settings.isPolling ? .red : .green)

            HStack(spacing: 10) {
                ForEach(LTCMode.allCases, id: \.self) { mode in
                    consoleButton(mode.displayName) {
                        writeRaw(LTCPacket.write(.ltcMode, value: mode.rawValue))
                    }
                }
            }

            // Zone (0x0a) is ACKed but not applied. Bypassing the queue, lull,
            // and cooldown separates a bad write from a refusal. See docs/ble-protocol.md §8.
            Text("Zone")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.secondary)

            HStack(spacing: 10) {
                ForEach(Region.allCases, id: \.self) { region in
                    consoleButton(region.displayName) {
                        writeRaw(LTCPacket.write(.zone, value: region.ltcByte))
                    }
                }
            }

            consoleButton("Read zone back") {
                writeRaw(LTCPacket.read(.zone))
            }

            // The headset ignores all three documented values (Android's old map
            // had 0x02 Brazil, 0x04 Japan). Logs which of 0x00–0x07 it accepts.
            consoleButton("Sweep zone 0x00–0x07") {
                Task { await sweepZone() }
            }

            // Polls zone at 2Hz to catch a change from the headset's own menu,
            // even one that reverts. The 5s heartbeat is too coarse.
            consoleButton(zoneWatch == nil ? "Watch zone (2/sec)" : "Stop watching zone") {
                if let running = zoneWatch {
                    running.cancel()
                    zoneWatch = nil
                } else {
                    zoneWatch = Task {
                        while !Task.isCancelled {
                            writeRaw(LTCPacket.read(.zone))
                            try? await Task.sleep(for: .milliseconds(500))
                        }
                    }
                }
            }

            // Control for the sweep: 0x50 is out of LTC volume's 0x00–0x0a range.
            // LTC_BAD_VALUE means the headset validates; LTC_NO_ERR means the sweep proves little.
            consoleButton("Control: bad LTC volume (0x50)") {
                Task {
                    writeRaw(LTCPacket.write(.ltcVolume, value: 0x50))
                    try? await Task.sleep(for: .milliseconds(400))
                    writeRaw(LTCPacket.read(.ltcVolume))
                }
            }
        }
    }

    /// Writes zone `0x00`–`0x07`, reading back after each.
    /// Spaced out because the headset drops packets closer than 200ms.
    private func sweepZone() async {
        for value in UInt8(0x00)...UInt8(0x07) {
            writeRaw(LTCPacket.write(.zone, value: value))
            try? await Task.sleep(for: .milliseconds(400))
            writeRaw(LTCPacket.read(.zone))
            try? await Task.sleep(for: .milliseconds(400))
        }
        // Restore the starting value.
        writeRaw(LTCPacket.write(.zone, value: 0x00))
    }

    /// Sends outside the write queue.
    private func writeRaw(_ packet: Data) {
        do {
            try headsetStack.session.send(packet)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - Reads

    private var readSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Setting", selection: $selectedSetting) {
                ForEach(LTCSetting.pollSequence, id: \.self) { setting in
                    Text(String(format: "0x%02X", setting.rawValue)).tag(setting)
                }
            }
            .pickerStyle(.segmented)

            consoleButton("Read selected setting") {
                do {
                    try headsetStack.session.send(LTCPacket.read(selectedSetting))
                    lastError = nil
                } catch {
                    lastError = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Packets (\(headsetStack.session.packetLog.count))")
                .font(.ibmPlexSans(size: 18, weight: .bold))

            if headsetStack.session.packetLog.isEmpty {
                Text("No traffic yet.")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            // Newest first.
            ForEach(headsetStack.session.packetLog.reversed()) { entry in
                HStack(alignment: .top, spacing: 8) {
                    Text(entry.direction.rawValue)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(entry.direction == .sent ? .red : .green)
                    Text(entry.hex)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Helpers

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, design: .monospaced))
                .multilineTextAlignment(.trailing)
        }
    }

    private func consoleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.ibmPlexSans(size: 18))
                .foregroundColor(.white)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color("Primary"))
                .cornerRadius(16)
        }
    }
}
