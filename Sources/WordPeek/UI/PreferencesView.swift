import SwiftUI
import WordPeekCore

struct PreferencesView: View {
    @ObservedObject var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var accessibilityGranted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("WordPeek 设置")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("全局查词快捷键（任意应用中生效）")
                    .font(.system(size: 13, weight: .semibold))

                HStack {
                    Text("拾取并发音")
                        .font(.system(size: 12.5))
                        .frame(width: 90, alignment: .leading)
                    Picker("拾取并发音", selection: $settings.hotkeyPreset) {
                        ForEach(HotkeyPreset.speechPresets) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                HStack {
                    Text("拾取不发音")
                        .font(.system(size: 12.5))
                        .frame(width: 90, alignment: .leading)
                    Picker("拾取不发音", selection: $settings.silentHotkeyPreset) {
                        ForEach(HotkeyPreset.silentPresets) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Text("当悬浮窗口点击图钉「钉选」后，使用上述快捷键查词会固定在当前桌面位置更新内容，不会移动到鼠标处。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("其他快捷键说明")
                    .font(.system(size: 13, weight: .semibold))

                shortcutRow(key: "Esc", desc: "关闭悬浮查词窗口")
                shortcutRow(key: "Enter", desc: "在悬浮卡片输入框内手动查词")
                shortcutRow(key: "⌘ + B", desc: "菜单栏中打开生词本窗口")
                shortcutRow(key: "⌘ + F", desc: "菜单栏中打开空白手动查词弹窗")
                shortcutRow(key: "⌘ + Q", desc: "菜单栏中退出 WordPeek")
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

                Toggle("手动输入查词与复习卡片时自动朗读", isOn: $settings.autoSpeak)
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
        .frame(width: 470, height: 510)
        .onAppear {
            accessibilityGranted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)
        }
    }

    private func shortcutRow(key: String, desc: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .frame(width: 72, alignment: .leading)
            Text(desc)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Spacer()
        }
    }
}
