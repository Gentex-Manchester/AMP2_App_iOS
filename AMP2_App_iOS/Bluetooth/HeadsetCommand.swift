//
//  HeadsetCommand.swift
//  AMP2_App_iOS
//
//  One request/response exchange with the headset, described as a value.
//

import Foundation

enum CommandPriority: Int, Comparable, Sendable {
    /// Heartbeat reads. Droppable.
    case low
    case normal
    /// User writes and identity. Jump ahead of polls.
    case high

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

protocol HeadsetCommand: Sendable {
    associatedtype Response: Sendable

    /// Bare GAIA bytes. No SPP framing over BLE.
    var packet: Data { get }

    var timeout: Duration { get }
    var priority: CommandPriority { get }

    /// Defaults to `true`, because LTC config replies don't name their setting,
    /// so "the packet that arrives while I'm in flight" is the only possible rule.
    /// Commands whose reply carries a distinctive header should override this
    /// so unrelated or unsolicited traffic can't be misfiled as their answer.
    func accepts(_ data: Data) -> Bool

    func parse(_ data: Data) throws -> Response
}

extension HeadsetCommand {
    var timeout: Duration { .milliseconds(1500) }
    var priority: CommandPriority { .normal }
    func accepts(_ data: Data) -> Bool { true }
}

// MARK: - Settings

struct ReadLTCSettingCommand: HeadsetCommand {
    let setting: LTCSetting

    var priority: CommandPriority { .low }

    var packet: Data {
        // The custom key is the one variable-length setting.
        setting == .customSecurityKey
            ? LTCPacket.read(setting, expectedLength: 0x20)
            : LTCPacket.read(setting)
    }

    /// Returns the raw value bytes; the caller decodes them with
    /// `HeadsetSettingsState.apply`, so both poll and optimistic paths agree.
    func parse(_ data: Data) throws -> [UInt8] {
        let response = try LTCResponse.parse(data)
        guard let value = response.value else { throw Failure.noValue }
        return value
    }

    enum Failure: Error { case noValue }
}

struct WriteLTCSettingCommand: HeadsetCommand {
    let setting: LTCSetting
    let value: [UInt8]

    var priority: CommandPriority { .high }

    var packet: Data { LTCPacket.write(setting, payload: value) }

    /// An ACK is not proof the value landed (docs/ble-protocol.md §7); callers
    /// still confirm with a later read.
    func parse(_ data: Data) throws {
        let response: LTCResponse
        do {
            response = try LTCResponse.parse(data)
        } catch {
            throw Failure.unreadableReply
        }
        do {
            try response.validateWriteSucceeded()
        } catch {
            throw Failure.rejected
        }
    }

    enum Failure: Error, Equatable { case rejected, unreadableReply }
}

struct ReadUserSettingsCommand: HeadsetCommand {
    var packet = Data(ReadUserSettings.packet)
    var timeout: Duration { .seconds(0.1) }
    var priority: CommandPriority { .high }

    func accepts(_ data: Data) -> Bool { data.starts(with: ReadUserSettings.responseHeader) }
    func parse(_ data: Data) throws -> UserSettings { try ReadUserSettings.parse(data) }
}

// MARK: - Identity

/// Part number query. Separate command family (`0x0c`) with fixed trailing bytes.
/// Response will be a set of bytes to translate into ASCII.
struct PartNumberCommand: HeadsetCommand {
    var packet = Data(KnownProduct.packet)
    var timeout: Duration { .seconds(0.1) }
    var priority: CommandPriority { .high }

    // Header `00 1d 41 0c` is unique to this reply, so be strict.
    func accepts(_ data: Data) -> Bool { data.starts(with: KnownProduct.responseHeader) }
    func parse(_ data: Data) throws -> KnownProduct { try KnownProduct.parse(data) }
}

/// Firmware version query.
/// Response will be a set of bytes to translate into ASCII.
struct FirmwareVersionCommand: HeadsetCommand {
    var packet = Data(FirmwareVersion.packet)
    var timeout: Duration { .seconds(0.1) }
    var priority: CommandPriority { .high }

    func accepts(_ data: Data) -> Bool { data.starts(with: FirmwareVersion.responseHeader) }
    func parse(_ data: Data) throws -> FirmwareVersion { try FirmwareVersion.parse(data) }
}

struct HardwareSupportCommand: HeadsetCommand {
    var packet = Data(HardwareSupport.packet)
    var timeout: Duration { .seconds(0.1) }
    var priority: CommandPriority { .high }

    func accepts(_ data: Data) -> Bool { data.starts(with: HardwareSupport.responseHeader) }
    func parse(_ data: Data) throws -> HardwareSupport { try HardwareSupport.parse(data) }
}

/// LTC version query. Only returns a valid value when LTC is enabled.
/// Response will be a set of four bytes, representing the version 01.02.03.04.
struct LtcVersionCommand: HeadsetCommand {
    var packet = Data(LTCVersion.packet)
    var timeout: Duration { .seconds(0.1) }
    var priority: CommandPriority { .high }
    
    func accepts(_ data: Data) -> Bool { data.starts(with: LTCVersion.responseHeader) }
    func parse(_ data: Data) throws -> LTCVersion { try LTCVersion.parse(data) }
}
