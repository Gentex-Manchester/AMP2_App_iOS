//
//  UserSettings.swift
//  AMP2_App_iOS
//
//  Created by Peter Sargent on 12/23/26.
//

import Foundation

struct UserSettings: Equatable, Sendable {
    var language: Int
    var btEnabledAtStart: Bool
    var useBoomMic: Bool
    var htVolumeAtStart: HtVolumeAtStart?
    var batteryChemistry: BatteryChemistry?
    var btPaired: Bool
}

enum HtVolumeAtStart: String, CaseIterable, Codable {
    case nominal
    case previous
    case off
    
    var displayName: String {
        switch self {
        case .nominal:
            String(localized: "Nominal")
        case .previous:
            String(localized: "Previous")
        case .off:
            String(localized: "Off")
        }
    }
}

enum BatteryChemistry: String, CaseIterable, Codable {
    case lithium
    case alkaline
    case rechargeable
    
    var displayName: String {
        switch self {
        case .lithium:
            String(localized: "Lithium")
        case .alkaline:
            String(localized: "Alkaline")
        case .rechargeable:
            String(localized: "Rechargeable")
        }
    }
}

