//
//  OnboardingView.swift
//  AMP2_App_iOS
//
//  Created by Peter Sargent on 12/21/26.
//

import SwiftUI

struct OnboardingView: View {
    @Environment(\.verticalSizeClass) var verticalSizeClass
    
    private var isLandscape: Bool { verticalSizeClass == .compact }
    
    @State private var step = 0
    var onDismiss: () -> Void
    
    var body: some View {
        let media = step == 0
                ? MediaItem(name: "onboarding_stage1", type: .image)
                : MediaItem(name: "onboarding_stage2", type: .image)
        
        let text = step == 0
                ? "The AMP 2.0 Elite headset line combines state-of-the-art hearing protection with LTC communications technology."
                : "Using the AMP 2.0 app, you can connect to your headset and customize LTC to make it more secure and comfortable."
        
        if (isLandscape) {
            HStack {
                MediaView(
                    media: media
                )
                .scaledToFit()
                
                VStack(alignment: .leading) {
                    Spacer()
                    
                    Text(text)
                        .appTextStyle(.body)
                    
                    Spacer()
                    
                    if (step == 0) {
                        SecondaryButton(label: "Next", action: { step += 1 })
                    } else {
                        PrimaryButton(label: "Start", action: { onDismiss() })
                    }
                }
                .padding(.horizontal, 16)
            }
        } else {
            VStack(
                alignment: .leading
            ) {
                MediaView(
                    media: media
                )
                .scaledToFit()
                
                Text(text)
                    .appTextStyle(.body)
                    .padding(.vertical, 16)
                
                Spacer()
                
                if (step == 0) {
                    SecondaryButton(label: "Next", action: { step += 1 })
                } else {
                    PrimaryButton(label: "Start", action: { onDismiss() })
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

#Preview {
    OnboardingView(onDismiss: {})
}
