//
//  LTCKeyView.swift
//  AMP2_App_iOS
//

import SwiftUI

struct LTCKeyView: View {
    @Environment(HeadsetStack.self) private var headsetStack
    
    var body: some View {
        ScrollView {
            if (headsetStack.session.state.isConnected) {
                SelectionButtonRow(
                    options: SecurityKey.allCases,
                    selection: Binding(
                            get: {
                                headsetStack.settings.values.securityKey ?? SecurityKey.MIKE
                            },
                            set: { selection in
                                headsetStack.settings.write(
                                    LTCSetting.securityKey,
                                    value: selection.ltcByte
                                )
                            }
                        ),
                    onSelection: { selection in
                        headsetStack.settings.write(LTCSetting.securityKey, value: selection.ltcByte)
                    },
                    label: { option in
                        option.rawValue
                    },
                    description: String(localized: "Determines how LTC communications are encrypted.")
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
        .navigationTitle("LTC Key")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("LTC Key")
                    .appTextStyle(.header3)
                    .foregroundStyle(Color("OnBackground"))
            }
            
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    CustomKeyView()
                } label: {
                    Image("tuning_24px")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        LTCKeyView()
            .environment(HeadsetStack())
    }
}
