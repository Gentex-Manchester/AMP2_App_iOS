//
//  HeadsetSettingsSync.swift
//  AMP2_App_iOS
//
//  Caches the headset's LTC settings and applies user changes. Transport and
//  request sequencing live in HeadsetCommandQueue; this file only decides
//  *what* to ask and how to reconcile the answers.
//

import Foundation
import Observation

@MainActor
@Observable
final class HeadsetSettingsSync {

    // MARK: Timings

    static let heartbeatInterval: Duration = .seconds(5)
    /// Ignore polls and pause the heartbeat this long after a write; the headset
    /// reports pre-write values meanwhile and the UI would snap back.
    static let writeCooldown: Duration = .seconds(3)

    // MARK: Observable State

    /// Hardware truth, written only by poll responses. Show this in diagnostics.
    private(set) var confirmed = HeadsetSettingsState()

    /// Unconfirmed user values. Confirmation takes 3–5s (lull plus a poll cycle),
    /// so changes show at once and roll back if the headset disagrees.
    private var optimistic: [LTCSetting: [UInt8]] = [:]

    /// `confirmed` with unconfirmed changes overlaid. What the UI shows.
    var values: HeadsetSettingsState {
        guard !optimistic.isEmpty else { return confirmed }
        var merged = confirmed
        for (setting, bytes) in optimistic {
            merged.apply(bytes, to: setting)
        }
        return merged
    }

    /// Why the last change rolled back. Packet console only; rollbacks are silent elsewhere.
    private(set) var lastFailure: WriteFailure?

    /// Derived, not stored: a stored flag once stayed `true` after the heartbeat died.
    var isPolling: Bool { heartbeatTask != nil }

    // MARK: Private State

    private let queue: HeadsetCommandQueue

    nonisolated(unsafe) private var heartbeatTask: Task<Void, Never>?
    nonisolated(unsafe) private var lullTask: Task<Void, Never>?
    private var lastWriteAt: ContinuousClock.Instant?

    // MARK: Init

    init(queue: HeadsetCommandQueue) {
        self.queue = queue
        queue.addConnectionObserver { [weak self] state in
            state.isConnected ? self?.startPolling() : self?.haltAndDrain()
        }
    }

    deinit {
        heartbeatTask?.cancel()
        lullTask?.cancel()
    }

    // MARK: - Polling

    /// Idempotent. The heartbeat task is the poll loop: one full cycle, then a
    /// pause, so cycles can never pile up on a slow link.
    func startPolling() {
        guard queue.connectionState.isConnected else { return }
        guard heartbeatTask == nil else { return }

        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.runPollCycle()
                try? await Task.sleep(for: Self.heartbeatInterval)
            }
        }
    }

    func stopPolling() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        lullTask?.cancel()
        lullTask = nil
    }

    /// One poll cycle, no heartbeat.
    func pollOnce() {
        Task { [weak self] in await self?.runPollCycle() }
    }

    private func runPollCycle() async {
        for setting in LTCSetting.pollSequence {
            guard !Task.isCancelled else { return }
            await poll(setting)
        }
    }

    private func poll(_ setting: LTCSetting) async {
        // Polls are droppable: timeouts, cancellation and disconnects are all
        // "try again next heartbeat", so the error is deliberately ignored.
        guard let value = try? await queue.perform(ReadLTCSettingCommand(setting: setting)) else {
            return
        }
        reconcile(value, for: setting)
    }

    // MARK: - Writes

    /// Shows the value immediately; rolls back on rejection, error, or a mismatched read.
    func write(_ setting: LTCSetting, value: [UInt8]) {
        optimistic[setting] = value
        lastFailure = nil
        lastWriteAt = ContinuousClock.now

        // Each write restarts the lull, so dragging a slider doesn't fight polling.
        // Stopping the heartbeat also cancels the current poll cycle, so queued reads
        // that predate the change aren't sent.
        beginLull()

        // `submit` enqueues synchronously, so rapid writes keep their order.
        let handle = queue.submit(WriteLTCSettingCommand(setting: setting, value: value))
        Task { [weak self] in
            do {
                try await handle.value
                // An ACK is not proof (docs/ble-protocol.md §7); the value stays
                // provisional until a post-cooldown read agrees. No immediate re-read:
                // polling while the headset applies a change made it report
                // "configuration failed".
            } catch {
                self?.revertOptimistic(setting, because: Self.reason(for: error))
            }
        }
    }

    func write(_ setting: LTCSetting, value: UInt8) {
        write(setting, value: [value])
    }

    private static func reason(for error: Error) -> WriteFailure.Reason {
        switch error {
        case WriteLTCSettingCommand.Failure.rejected:        return .rejected
        case WriteLTCSettingCommand.Failure.unreadableReply: return .unreadableReply
        case HeadsetError.responseTimeout:                return .noResponse
        default:                                          return .couldNotSend
        }
    }

    // MARK: - Reconciling Reads

    private func reconcile(_ value: [UInt8], for setting: LTCSetting) {
        // Within the cooldown the headset may still report the pre-write value.
        if let lastWriteAt, ContinuousClock.now - lastWriteAt < Self.writeCooldown {
            return
        }

        confirmed.apply(value, to: setting)

        // Past the cooldown, this read settles any unconfirmed change.
        guard let expected = optimistic[setting] else { return }
        if value == expected {
            optimistic[setting] = nil
        } else {
            revertOptimistic(setting, because: .notApplied)
        }
    }

    /// Silent on purpose: the headset can ACK a change and then refuse it (docs/ble-protocol.md §7-8),
    /// and a warning each time reads as an app bug. Recorded in `lastFailure` and the debug log.
    private func revertOptimistic(_ setting: LTCSetting, because reason: WriteFailure.Reason) {
        guard optimistic.removeValue(forKey: setting) != nil else { return }

        let failure = WriteFailure(
            setting: setting,
            reason: reason,
            revertedTo: confirmed.displayValue(for: setting)
        )
        lastFailure = failure

        #if DEBUG
        print("[LTC] reverted \(setting.displayName): \(reason). "
              + "Now \(failure.revertedTo ?? "unknown").")
        #endif
    }

    // MARK: - Lull

    /// Pauses the heartbeat until writes stop for `writeCooldown`. Always reschedules the
    /// restart; bailing when already stopped once left polling dead after a second write.
    private func beginLull() {
        lullTask?.cancel()
        heartbeatTask?.cancel()
        heartbeatTask = nil

        lullTask = Task { [weak self] in
            try? await Task.sleep(for: Self.writeCooldown)
            guard !Task.isCancelled else { return }
            self?.startPolling()
        }
    }

    // MARK: - Teardown

    /// Called on disconnect. Stale settings on screen are worse than none.
    func haltAndDrain() {
        stopPolling()
        lastWriteAt = nil
        // No failure message: a dropped link isn't a refusal.
        optimistic.removeAll()
        lastFailure = nil
        confirmed = HeadsetSettingsState()
    }
}

/// Last-reported headset config. `nil` means "not read yet", never "off" or zero.
struct HeadsetSettingsState: Equatable, Sendable {
    var team: Team?
    var securityKey: SecurityKey?
    var customSecurityKey: [UInt8]?
    var ltcMode: LTCMode?
    var vadThreshold: Int?
    var txPower: TxPower?
    var ltcVolume: Int?
    var zone: Region?

    /// Raw bytes the app doesn't recognize (e.g. LTC mode `0x04`), so an unknown
    /// value doesn't look like "not read yet".
    var unrecognized: [LTCSetting: [UInt8]] = [:]

    var isComplete: Bool {
        team != nil && securityKey != nil && ltcMode != nil && vadThreshold != nil
            && txPower != nil && ltcVolume != nil && zone != nil
    }

    // MARK: Decoding

    /// Shared by poll responses and the optimistic overlay so both decode bytes the same way.
    mutating func apply(_ bytes: [UInt8], to setting: LTCSetting) {
        var recognized = true

        switch setting {
        case .team:
            team = Team(rawValue: bytes[0])
            recognized = team != nil
        case .securityKey:
            securityKey = SecurityKey(ltcByte: bytes[0])
            recognized = securityKey != nil
        case .ltcMode:
            ltcMode = LTCMode(rawValue: bytes[0])
            recognized = ltcMode != nil
        case .vadThreshold:
            vadThreshold = LTCLevel.level(forByte: bytes[0])
            recognized = vadThreshold != nil
        case .txPower:
            txPower = TxPower(rawValue: bytes[0])
            recognized = txPower != nil
        case .ltcVolume:
            ltcVolume = LTCLevel.level(forByte: bytes[0])
            recognized = ltcVolume != nil
        case .zone:
            zone = Region(ltcByte: bytes[0])
            recognized = zone != nil
        case .customSecurityKey:
            customSecurityKey = bytes
            recognized = true
        }

        if recognized {
            unrecognized[setting] = nil
        } else {
            unrecognized[setting] = bytes
        }
    }

    /// UI-formatted value, or `nil` if not read yet.
    func displayValue(for setting: LTCSetting) -> String? {
        switch setting {
        case .team:              return team?.displayName
        case .securityKey:       return securityKey?.rawValue.capitalized
        case .ltcMode:           return ltcMode?.displayName
        case .vadThreshold:      return vadThreshold.map(String.init)
        case .txPower:           return txPower?.displayName
        case .ltcVolume:         return ltcVolume.map(String.init)
        case .zone:              return zone?.displayName
        case .customSecurityKey: return customSecurityKey?.description
        }
    }
}

enum HeadsetTask: Equatable {
    /// Heartbeat read. Droppable.
    case poll(LTCSetting)
    /// User write. Preempts polls, never dropped.
    case write(LTCSetting, value: [UInt8])

    var setting: LTCSetting {
        switch self {
        case .poll(let setting): return setting
        case .write(let setting, _): return setting
        }
    }

    var isWrite: Bool {
        if case .write = self { return true }
        return false
    }
}

/// A change the headset refused or failed to apply.
struct WriteFailure: Equatable, Sendable {

    /// A case, not a string, so tests assert on behavior rather than copy.
    enum Reason: Equatable, Sendable {
        /// Error status in reply to the write.
        case rejected
        /// ACKed, then read back as something else. See docs/ble-protocol.md §7.
        case notApplied
        /// No reply within `responseTimeout`.
        case noResponse
        case couldNotSend
        case unreadableReply
    }

    let setting: LTCSetting
    let reason: Reason
    /// Value now on screen; `nil` if the headset never reported one.
    let revertedTo: String?
}

