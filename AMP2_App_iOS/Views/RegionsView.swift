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

struct RegionsView: View {
    @Environment(HeadsetStack.self) private var headsetStack

    var body: some View {
        ScrollView {
            if (headsetStack.session.state == .connected) {
                SelectionButtonRow(
                    options: Region.allCases,
                    selection: Binding(
                            get: {
                                headsetStack.settings.values.zone ?? Region.americas
                            },
                            set: { selection in
                                headsetStack.settings.write(
                                    LTCSetting.zone,
                                    value: selection.ltcByte
                                )
                            }
                        ),
                    onSelection: { selection in
                        headsetStack.settings.write(LTCSetting.zone, value: selection.ltcByte)
                    },
                    label: { option in option.displayName },
                    description: String(localized: "Determines the radio frequency band used for LTC Teams. Users in different zones cannot communicate.")
                )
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
        .navigationTitle("LTC Zone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("LTC Zone")
                    .appTextStyle(.header3)
                    .foregroundStyle(Color("OnBackground"))
            }
        }
    }
}

#Preview {
    NavigationStack {
        RegionsView()
            .environment(HeadsetStack())
    }
}
