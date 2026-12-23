//
//  ContentView.swift
//  AMP2_App_iOS
//
//  Created by aaron stockdale on 6/18/26.
//

import SwiftUI

struct AppSettingsView: View {
    @AppStorage("developerOptions") private var developerOptionsUnlocked: Bool = false
    
    @State private var versionTapCount = 0
    @State private var showingPasswordAlert = false
    @State private var password = ""
    
    private let developerPassword = "Champion328"
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    SettingRow(title: String(localized: "Appearance")) {
                        AppearanceSettingsView()
                    }

                    SettingRow(
                        title: String(localized: "Orientation")
                    ) {
                        OrientationSettingsView()
                    }
            
                    if (developerOptionsUnlocked) {
                        SettingRow(
                            title: String(localized: "Developer Options")
                        ) {
                            PacketConsoleView()
                        }
                    }
                    
                    Spacer(minLength: 0)
                    
                    VStack(spacing: 12) {
                        Text(appVersion)
                            .appTextStyle(.body)
                            .foregroundStyle(Color("Surface"))
                            .onTapGesture {
                                handleVersionTap()
                            }
                            .simultaneousGesture(
                                LongPressGesture(minimumDuration: 2.0)
                                    .onEnded { _ in
                                        developerOptionsUnlocked = false
                                        versionTapCount = 0
                                    }
                                )
                        
                        Button {
                            // Add function
                        } label: {
                            Text("Legal")
                                .appTextStyle(.body)
                                .underline()
                                .foregroundStyle(Color("Surface"))
                        }
                    }
                }
                .frame(minHeight: geometry.size.height)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.top, 20)
        .padding(.horizontal, 10)
        .navigationTitle("App Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("App Settings")
                    .appTextStyle(.header3)
                    .foregroundStyle(Color("OnBackground"))
            }
        }
        .alert("", isPresented: $showingPasswordAlert) {
            SecureField("Type to enter...", text: $password)

            Button("Cancel", role: .cancel) {
                password = ""
            }

            Button("Continue") {
                validatePassword()
            }

        } message: {
            Text("Please enter the password to access developer settings.")
        }
    }
    
    // MARK: - Version Tap Detection

    private func handleVersionTap() {

        guard !developerOptionsUnlocked else { return }

        versionTapCount += 1

        if versionTapCount >= 5 {
            versionTapCount = 0
            password = ""
            showingPasswordAlert = true
        }
    }

    // MARK: - Password Validation

    private func validatePassword() {
        if password == developerPassword {
            developerOptionsUnlocked = true
            password = ""
        } else {
            password = ""
            showingPasswordAlert = true
        }
    }
}

private var appVersion: String {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"

    return String(localized: "App Version: \(version) (\(build))")
}

#Preview {
    NavigationStack {
        AppSettingsView()
    }
}
