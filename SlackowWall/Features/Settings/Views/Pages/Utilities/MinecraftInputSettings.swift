//
//  MinecraftInputSettings.swift
//  SlackowWall
//

import SwiftUI

struct MinecraftInputSettings: View {
    @AppSettings(\.behavior) private var settings

    var body: some View {
        VStack {
            SettingsLabel(
                title: "Input Fixes",
                description: "Apply while a tracked Minecraft instance is focused."
            )
            SettingsCardView {
                VStack {
                    SettingsToggleView(
                        title: "Fix Control-Click",
                        description: "Keep Control-click as a left-click in Minecraft.",
                        option: $settings.fixControlClick
                    )
                    Divider()
                    SettingsToggleView(
                        title: "Fix Shift-Scroll",
                        description: "Keep scrolling vertical while holding Shift in Minecraft.",
                        option: $settings.fixShiftScroll
                    )
                    Divider()
                    SettingsToggleView(
                        title: "Use Standard Function Keys",
                        description: "Use F1–F12 while Minecraft is focused, then restore the previous mode.",
                        option: $settings.standardFunctionKeys
                    )
                }
            }
        }
    }
}

#Preview {
    MinecraftInputSettings()
}
