//
//  ReadUserSettings.swift
//  AMP2_App_iOS
//
//  Created by Peter Sargent on 12/23/26.
//

import Foundation

struct ReadUserSettings: Equatable, Sendable {

    static let packet: [UInt8] = [0x00, 0x1d, 0x40, 0x0c, 0x00, 0x00, 0x00, 0x1e]
    
    /// Echoes the query's trailing bytes.
    static let responseHeader: [UInt8] = [0x00, 0x1d, 0x41, 0x0c, 0x00, 0x00, 0x00, 0x1e]

    // TODO: Add/replace with specific feature flags
    let binaryRepresentation: String
    
    /// Fixed header, then a NUL-terminated ASCII part number.
    static func parse(_ data: Data) throws -> UserSettings {
        let bytes = [UInt8](data)
        guard bytes.count > responseHeader.count,
              Array(bytes.prefix(responseHeader.count)) == responseHeader else {
            throw LTCProtocolError.malformedResponse(hex: data.ltcHexString)
        }
        
        let string = bytes
            .prefix { $0 != 0x00 }
            .map {
                String(repeating: "0", count: 8 - String($0, radix: 2).count)
                + String($0, radix: 2)
            }
            .joined()
        
        let byte0 = UInt8(data[responseHeader.count])
        let byte1 = UInt8(data[responseHeader.count + 1])
        
        let htVolumeAtStartValue = (byte0 >> 6) & 0b11
        let htVolumeAtStart: HtVolumeAtStart? = switch htVolumeAtStartValue {
        case 0b00:
            HtVolumeAtStart.nominal
        case 0b01:
            HtVolumeAtStart.previous
        case 0b10:
            HtVolumeAtStart.off
        default:
            nil
        }
        
        let batteryChemistryValue = (byte1 & 0b11)
        let batteryChemistry: BatteryChemistry? = switch batteryChemistryValue {
        case 0b00:
            BatteryChemistry.lithium
        case 0b01:
            BatteryChemistry.alkaline
        case 0b10:
            BatteryChemistry.rechargeable
        default:
            nil
        }

        return UserSettings(
            language: Int(byte0 & 0b0000_1111),
            btEnabledAtStart: (byte0 & (1 << 4)) != 0,
            useBoomMic: (byte0 & (1 << 5)) != 0,
            htVolumeAtStart: htVolumeAtStart,
            batteryChemistry: batteryChemistry,
            btPaired: (byte1 & (1 << 4)) != 0
        )
    }
}
