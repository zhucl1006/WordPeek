import AppKit
import SwiftUI
import WordPeekCore

final class DraggableVisualEffectView: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class DraggableNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DraggableNSView {
        DraggableNSView()
    }

    func updateNSView(_ nsView: DraggableNSView, context: Context) {}
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = DraggableVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct LookupPopupView: View {
    @ObservedObject var viewModel: LookupPopupViewModel
    @ObservedObject var store: VocabularyStore
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var settings = AppSettings.shared
    @State private var showSystemDictDetail = false

    let onClose: () -> Void
    let onOpenBook: () -> Void
    let onOpenAccessibility: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            windowTitleBar
            Divider().opacity(0.35)
            topSearchBar
            Divider().opacity(0.45)

            if !viewModel.accessibilityGranted {
                accessibilityBanner
            }

            if let result = viewModel.result, !result.query.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        wordHeader(result: result)
                        chineseMeaningSection(result: result)

                        if !result.exampleSentence.isEmpty || !result.englishDefinition.isEmpty {
                            englishContextSection(result: result)
                        }

                        if !result.systemDictionaryText.isEmpty {
                            systemDictionarySection(result: result)
                        }
                    }
                    .padding(14)
                }
            } else {
                emptyStateView
            }

            Divider().opacity(0.45)
            footerBar
        }
        .frame(width: 400, height: 415)
        .background(VisualEffectBackground(material: .popover, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: 1)
        )
    }

    // MARK: - Top Draggable Title Bar & Search Bar

    private var windowTitleBar: some View {
        ZStack {
            WindowDragArea()

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary.opacity(0.75))
                    Text("WordPeek")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)
                    if viewModel.isPinned {
                        Text("已固定 · 可拖动")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14))
                            .clipShape(Capsule())
                    }
                }
                .allowsHitTesting(false)

                Spacer()

                Button {
                    viewModel.isPinned.toggle()
                } label: {
                    Image(systemName: viewModel.isPinned ? "pin.fill" : "pin")
                        .foregroundColor(viewModel.isPinned ? .accentColor : .secondary)
                        .font(.system(size: 12))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(viewModel.isPinned ? "已钉选固定位置（查词不移动窗口，点击取消）" : "钉选到当前桌面位置（点击外部不关闭，查词不移动窗口）")

                Button(action: onOpenBook) {
                    Image(systemName: "books.vertical")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("打开生词本")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("关闭 (Esc)")
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 30)
        .background(Color.primary.opacity(0.03))
    }

    private var topSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 13))

            TextField("输入英文单词或句子，回车查询...", text: $viewModel.inputText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit {
                    viewModel.performManualLookup()
                }

            if !viewModel.inputText.isEmpty {
                Button {
                    viewModel.inputText = ""
                    viewModel.result = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary.opacity(0.7))
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
            Text("请开启「辅助功能」权限以支持跨应用自动取词")
                .font(.system(size: 11))
                .foregroundColor(.primary)
            Spacer()
            Button("去设置") {
                onOpenAccessibility()
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.14))
    }

    // MARK: - Word Header

    private func wordHeader(result: LookupResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(result.query)
                    .font(.system(size: result.isSingleWord ? 22 : 15, weight: .bold))
                    .foregroundColor(.primary)
                    .textSelection(.enabled)
                    .lineLimit(4)

                Spacer(minLength: 6)

                Button {
                    viewModel.toggleSave()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: viewModel.isSaved ? "star.fill" : "star")
                            .font(.system(size: 12))
                        Text(viewModel.isSaved ? "已收录" : "收录")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(viewModel.isSaved ? Color.orange.opacity(0.18) : Color.accentColor.opacity(0.14))
                    .foregroundColor(viewModel.isSaved ? .orange : .accentColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                if !result.displayPhonetic.isEmpty {
                    Text(result.displayPhonetic)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }

                accentButton(accent: .us, label: "美音")
                accentButton(accent: .uk, label: "英音")

                if viewModel.isLoading {
                    ProgressView()
                        .scaleEffect(0.55)
                        .frame(width: 14, height: 14)
                }

                Spacer()
            }

            if let banner = viewModel.statusBanner {
                Text(banner)
                    .font(.system(size: 11))
                    .foregroundColor(.green)
            }
        }
    }

    private func accentButton(accent: SpeechAccent, label: String) -> some View {
        let isPlaying = speech.isSpeaking && speech.activeAccent == accent
        return Button {
            viewModel.speak(accent: accent)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isPlaying ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(isPlaying ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.07))
            .foregroundColor(isPlaying ? .accentColor : .primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Meanings

    private func chineseMeaningSection(result: LookupResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("中文释义")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)

            if !result.chineseSummary.isEmpty {
                Text(result.chineseSummary)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else if viewModel.isLoading {
                Text("正在查询中文释义...")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            } else if result.systemDictionaryText.isEmpty {
                Text("暂未获取到中文释义，请检查网络连接或重试。")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }

            if !result.senses.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(result.senses) { sense in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(sense.partOfSpeech)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(.accentColor)
                                .frame(minWidth: 30, alignment: .leading)
                            Text(sense.meanings.joined(separator: "；"))
                                .font(.system(size: 13))
                                .foregroundColor(.primary.opacity(0.9))
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func englishContextSection(result: LookupResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !result.englishDefinition.isEmpty {
                Text("英英释义")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Text(result.englishDefinition)
                    .font(.system(size: 12.5))
                    .foregroundColor(.primary.opacity(0.88))
                    .textSelection(.enabled)
            }

            if !result.exampleSentence.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("例句")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text("“\(result.exampleSentence)”")
                            .font(.system(size: 12.5))
                            .italic()
                            .foregroundColor(.primary.opacity(0.85))
                            .textSelection(.enabled)
                    }
                    Spacer()
                    Button {
                        viewModel.speakText(result.exampleSentence)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("朗读例句")
                }
                .padding(.top, result.englishDefinition.isEmpty ? 0 : 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.035))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func systemDictionarySection(result: LookupResult) -> some View {
        let shouldExpandByDefault = result.chineseSummary.isEmpty && !viewModel.isLoading
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                showSystemDictDetail.toggle()
            } label: {
                HStack {
                    Text("macOS 本地系统词典")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Image(systemName: (showSystemDictDetail || shouldExpandByDefault) ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showSystemDictDetail || shouldExpandByDefault {
                Text(result.systemDictionaryText)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(10)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Empty & Footer

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 32))
                .foregroundColor(.secondary.opacity(0.6))
            Text("在任意网页或应用中选中英文")
                .font(.system(size: 14, weight: .medium))
            Text("按 \(settings.hotkeyPreset.displayName) 查词并发音，按 \(settings.silentHotkeyPreset.displayName) 静音查词；\n也可以直接在上方输入单词查询。")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerBar: some View {
        ZStack {
            WindowDragArea()

            HStack(spacing: 8) {
                if !viewModel.sourceAppName.isEmpty {
                    Label(viewModel.sourceAppName, systemImage: "app.badge")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if let source = viewModel.result?.sourceName, !source.isEmpty {
                    Text(viewModel.sourceAppName.isEmpty ? source : "· \(source)")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(settings.hotkeyPreset.compactSymbol) 发音 · \(settings.silentHotkeyPreset.compactSymbol) 静音")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .allowsHitTesting(false)
        }
        .frame(height: 28)
    }
}
