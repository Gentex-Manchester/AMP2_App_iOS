//
//  HeadsetIdentityStore.swift
//  AMP2_App_iOS
//
//  Product and firmware details, requested once per connection.
//

import Foundation
import Observation

@MainActor
@Observable
final class HeadsetIdentityStore {

    /// `nil` until the headset answers.
    private(set) var product: KnownProduct?
    private(set) var firmware: FirmwareVersion?
    private(set) var hardwareSupport: HardwareSupport?
    private(set) var ltcVersion: LTCVersion?
    
    // TODO: Placeholder to prove functionality, should be part of LTC command cycle (or an equivalent)
    private(set) var userSettings: UserSettings?

    private let queue: HeadsetCommandQueue
    private var fetchTask: Task<Void, Never>?

    init(queue: HeadsetCommandQueue) {
        self.queue = queue
        queue.addConnectionObserver { [weak self] state in
            state.isConnected ? self?.refresh() : self?.clear()
        }
    }

    /// Idempotent per connection; cached values are not re-requested.
    func refresh() {
        guard fetchTask == nil else { return }
        fetchTask = Task { [weak self] in
            defer { self?.fetchTask = nil }
            guard let self else { return }
            // Sequential on purpose: the queue serialises them anyway, and this
            // keeps the part number (needed for product gating) first.
            if product == nil {
                product = try? await queue.perform(PartNumberCommand())
            }
            if firmware == nil {
                firmware = try? await queue.perform(FirmwareVersionCommand())
            }
            if hardwareSupport == nil {
                hardwareSupport = try? await queue.perform(HardwareSupportCommand())
            }
            if userSettings == nil {
                userSettings = try? await queue.perform(ReadUserSettingsCommand())
            }
        }
    }
    
    func refreshLtcVersion() {
        guard fetchTask == nil else { return }
        fetchTask = Task { [weak self] in
            defer { self?.fetchTask = nil }
            guard let self else { return }
            ltcVersion = try? await queue.perform(LtcVersionCommand())
        }
    }

    private func clear() {
        fetchTask?.cancel()
        fetchTask = nil
        
        product = nil
        firmware = nil
        ltcVersion = nil
        hardwareSupport = nil
        userSettings = nil
    }
}
