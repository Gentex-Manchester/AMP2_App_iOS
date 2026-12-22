//
//  HardwareSupport.swift
//  AMP2_App_iOS
//
//  Created by Peter Sargent on 12/22/26.
//

import Foundation

struct HardwareSupport: Equatable, Sendable {

    static let packet: [UInt8] = [0x00, 0x1d, 0x40, 0x0c, 0x00, 0x00, 0x00, 0x23]
    
    /// Echoes the query's trailing bytes.
    static let responseHeader: [UInt8] = [0x00, 0x1d, 0x41, 0x0c, 0x00, 0x00, 0x00, 0x23]

    // TODO: Add/replace with specific feature flags
    let binaryRepresentation: String
    let supportsDownlead: Bool
    let supportsBluetooth: Bool
    let supportsLtc: Bool
    let supportsNfmi: Bool
    let supportsTactical: Bool
    let supportsBattery: Bool
    let supportsBle: Bool
    let supportsRegionLock: Bool
    let supportsRhdl: Bool
    let supportsElite: Bool
    
    /// Fixed header, then a NUL-terminated ASCII part number.
    static func parse(_ data: Data) throws -> HardwareSupport {
        var bytes = [UInt8](data)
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

        return HardwareSupport(
            binaryRepresentation: string,
            supportsDownlead: (byte0 & (1 << 0)) != 0,
            supportsBluetooth: (byte0 & (1 << 1)) != 0,
            supportsLtc: (byte0 & (1 << 2)) != 0,
            supportsNfmi: (byte0 & (1 << 3)) != 0,
            supportsTactical: (byte0 & (1 << 4)) != 0,
            supportsBattery: (byte0 & (1 << 6)) != 0,
            supportsBle: (byte0 & (1 << 7)) != 0,
            supportsRegionLock: (byte1 & (1 << 5)) != 0,
            supportsRhdl: (byte1 & (1 << 6)) != 0,
            supportsElite: (byte1 & (1 << 7)) != 0
        )
    }
}
