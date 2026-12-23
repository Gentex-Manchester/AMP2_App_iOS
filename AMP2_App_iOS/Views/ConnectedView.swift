//
//  HeadsetView.swift
//  AMP2_App_iOS
//
//  The Headset tab while connected: live settings, written back on change.
//  Per the July 7, 2026 mock-ups, LTC Mode is inline and VAD Threshold shows
//  only in VOX/VAD mode.
//

import SwiftUI

struct ConnectedView: View {
    @Environment(HeadsetStack.self) private var headsetStack
    
    @State private var showAlert = false
    
    var body: some View {
        let enabledBg = MediaItem(
            name: "grid_active",
            type: .gif,
        )
        
        let identity = headsetStack.identity
        let identityNotVerified = identity.firmware == nil && identity.hardwareSupport == nil
        
        GeometryReader { geometry in
            let isLandscape = geometry.size.width > geometry.size.height
            
            ZStack {
                HeroLayout(
                    primaryContent: {
                        headerSection(
                            headsetStack: headsetStack,
                            isLandscape: isLandscape
                        )
                    },
                    secondaryContent: {
                        settingsList
                    },
                    primaryContentBg: enabledBg,
                    isLandscape: isLandscape,
                    isScrollable: true
                )
                
                if (identityNotVerified) {
                    Color("Background")
                        .opacity(0.8)
                        .ignoresSafeArea()
                    
                    VStack(alignment: .center, spacing: 8) {
                        ProgressView()
                            .foregroundStyle(Color("OnBackground"))
                            .scaleEffect(1.5)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .top
                            )
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        
                        Text("Attempting to identify your headset… if this operation cannot be completed, this headset may be incompatible.")
                            .appTextStyle(.body)
                            .foregroundStyle(Color("OnBackground"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                    }
                }
            }
        }
        .navigationTitle("My AMP®")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                // Not visible to user but needed for navigation
                Text("My AMP®")
                    .appTextStyle(.header3)
                    .foregroundStyle(.clear)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    AppSettingsView()
                } label: {
                    Image("settings_24px")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
            }
        }
    }

    // MARK: - Header
    struct headerSection: View {
        let headsetStack: HeadsetStack
        let isLandscape: Bool
        
        var body: some View {
            VStack(spacing: 12) {
                let imageAsset = headsetStack.identity.product?.imageAsset ?? "headset_tan"
                let displayName = headsetStack.identity.product?.displayName ?? String(localized: "Unknown")
                
                if (isLandscape) {
                    Spacer()
                        .frame(height: 40)
                }
                
                Image(imageAsset)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 250)
                
                Image("ops_core_logo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 35)
                
                VStack(spacing: 4) {
                    Text(displayName)
                        .appTextStyle(.header1)
                        .foregroundStyle(Color("OnBackground"))
                    
                    Text(headsetStack.identity.product?.partNumber ?? String(localized: "No serial number detected"))
                        .appTextStyle(.subbody)
                        .foregroundStyle(Color("OnBackground"))
                        .opacity(0.5)
                }
                
                if (isLandscape) {
                    Spacer()
                        .frame(height: 32)
                }
            }
        }
    }

    // MARK: - Settings

    private var settingsList: some View {
        VStack(spacing: 16) {
            // Hidden on non-LTC headsets.
            if headsetStack.identity.hardwareSupport?.supportsLtc == true {
                ltcModeSection
                
                if headsetStack.settings.values.ltcMode == .vad {
                    SettingRow(title: LTCSetting.vadThreshold.displayName) {
                        VADThresholdView()
                    }
                }
                
                SettingRow(title: String(localized: "LTC Team")) {
                    TeamsView()
                }
                SettingRow(title: String(localized: "LTC Key")) {
                    LTCKeyView()
                }
                SettingRow(title: String(localized: "LTC Volume")) {
                    LTCVolumeView()
                }
                SettingRow(title: String(localized: "LTC Power")) {
                    TxPowerView()
                }

                // Hidden on region-locked headsets, which reject zone changes.
                if headsetStack.identity.hardwareSupport?.supportsRegionLock == false {
                    SettingRow(title: String(localized: "LTC Zone")) {
                        RegionsView()
                    }
                }
            }
            
            SettingRow(title: String(localized: "Version Information")) {
                VersionInformationView()
            }
        }
    }
    
    // MARK: - LTC Mode

    private var ltcModeSection: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 8) {
                Text("LTC Mode")
                    .appTextStyle(.body)
                    .foregroundStyle(Color("OnSurfaceVariant"))
                    .padding(.leading, 16)
                
                Button {
                    showAlert = true
                } label: {
                    Image("troubleshoot_24px")
                        .renderingMode(.template)
                        .frame(width: 24, height: 24)
                        .foregroundStyle(Color("OnSurfaceVariant"))
                }
                .alert("What is LTC Mode?", isPresented: $showAlert) {
                    Button("Continue", role: .cancel) { }
                } message: {
                    Text("LTC Mode determines how you can use LTC to communicate with other LTC-enabled headsets.   - Off: LTC is disabled.  - PTT: LTC is enabled. Press and hold the ● button to speak over LTC. - VAD: LTC is enabled. The headset will automatically detect your voice, filter out noise, and transmit over LTC.")
                }
            }

            HStack(spacing: 12) {
                ForEach(LTCMode.allCases, id: \.self) { mode in
                    SelectionButton(
                        label: mode.displayName,
                        selected: headsetStack.settings.values.ltcMode == mode,
                        action: { headsetStack.settings.write(.ltcMode, value: mode.rawValue) }
                    )
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 24)
        .background(Color("SurfaceVariant"))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }
}

#Preview {
    NavigationStack {
        ConnectedView()
            .environment(HeadsetStack())
    }
}
