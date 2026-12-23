//
//  RegionsView.swift
//  AMP2_App_iOS
//
//  The headset's operating region (zone, setting 0x0a).
//
//  Writes the headset's zone when connected; otherwise sets the stored
//  preference. Region-locked headsets hide the row.
//

import SwiftUI

struct VersionInformationView: View {
    @Environment(HeadsetStack.self) private var headsetStack

    var body: some View {
        ScrollView {
            if (headsetStack.session.state == .connected) {
                let ltcMode = headsetStack.settings.values.ltcMode
                let allowLtcVersionRefresh = ltcMode == LTCMode.pushToTalk || ltcMode == LTCMode.vad
                
                VStack(
                    alignment: .leading,
                    spacing: 16
                ) {
                    Text("Current headset version: " + (headsetStack.identity.firmware?.versionNumber ?? "Unknown"))
                        .appTextStyle(.subbody)
                    Text("Current LTC version: " + (headsetStack.identity.ltcVersion?.versionNumber ?? "Unknown"))
                        .appTextStyle(.subbody)
                    
                    PrimaryButton(
                        label: "Get LTC Version",
                        enabled: allowLtcVersionRefresh,
                        action: { headsetStack.identity.refreshLtcVersion() }
                    )
                }
                .frame(
                    maxWidth: .infinity,
                    alignment: .top
                )
                .padding(
                    .horizontal, 16
                )
            } else {
                ProgressView()
                    .scaleEffect(1.5)
                    .frame(
                        maxWidth: .infinity,
                        alignment: .top
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
        }
        .navigationTitle("Version Information")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Version Information")
                    .appTextStyle(.header3)
                    .foregroundStyle(Color("OnBackground"))
            }
        }
    }
}

#Preview {
    VersionInformationView()
        .environment(HeadsetStack())
}
