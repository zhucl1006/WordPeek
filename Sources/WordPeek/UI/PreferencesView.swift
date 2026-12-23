import SwiftUI
import WordPeekCore

struct PreferencesView: View {
    @ObservedObject var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var accessibilityGranted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("WordPeek 设置")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text("查词快捷键")
                    .font(.system(size: 13, weight: .semibold))
                Picker("全局查词快捷键", selection: $settings.hotkeyPreset) {
                    ForEach(HotkeyPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                Text("在任意网页或应用中选中英文后，按下该快捷键即可弹出释义与发音。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("发音设置")
                    .font(.system(size: 13, weight: .semibold))

                Picker("默认发音口音", selection: $settings.preferredAccent) {
                    ForEach(SpeechAccent.allCases) { accent in
                        Text(accent.shortLabel).tag(accent)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("查词弹窗出现时自动朗读英文", isOn: $settings.autoSpeak)
                Toggle("优先使用在线真人发音（离线自动切换系统语音）", isOn: $settings.useOnlinePronunciation)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("系统权限")
                    .font(.system(size: 13, weight: .semibold))

                HStack {
                    Image(systemName: accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(accessibilityGranted ? .green : .orange)
                    Text(accessibilityGranted ? "已授权「辅助功能」，支持跨应用自动取词" : "未授权「辅助功能」，暂无法自动读取选中文本")
                        .font(.system(size: 12))
                    Spacer()
                    Button(accessibilityGranted ? "刷新状态" : "去开启权限") {
                        if !accessibilityGranted {
                            _ = TextCaptureService.shared.isAccessibilityTrusted(prompt: true)
                            TextCaptureService.shared.openAccessibilitySettings()
                        }
                        accessibilityGranted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Spacer()
        }
        .padding(20)
        .frame(width: 440, height: 370)
        .onAppear {
            accessibilityGranted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)
        }
    }
}
