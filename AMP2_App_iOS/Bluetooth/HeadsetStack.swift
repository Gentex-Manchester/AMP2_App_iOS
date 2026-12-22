//
//  HeadsetStack.swift
//  AMP2_App_iOS
//
//  Created by Peter Sargent on 12/22/26.
//

import Foundation

@Observable
@MainActor
final class HeadsetStack {
    let session: HeadsetSession
    let commands: HeadsetCommandQueue
    let identity: HeadsetIdentityStore
    let settings: HeadsetSettingsSync

    init() {
        session = HeadsetSession()
        commands = HeadsetCommandQueue(transport: session)
        identity = HeadsetIdentityStore(queue: commands)
        settings = HeadsetSettingsSync(queue: commands)

        commands.onUnsolicitedPacket = { data in
            #if DEBUG
            print("[LTC] unsolicited \(data.ltcHexString)")
            #endif
        }
    }
}
