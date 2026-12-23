import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WordPeekCore

struct VocabularyBookView: View {
    @ObservedObject var store: VocabularyStore
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var settings = AppSettings.shared

    @State private var searchText: String = ""
    @State private var filter: VocabularyFilter = .all
    @State private var sort: VocabularySort = .newest
    @State private var selectedID: String?
    @State private var editingNotes: String = ""
    @State private var showReviewSheet = false
    @State private var showPreferencesSheet = false
    @State private var exportNotice: String?

    private var displayedEntries: [VocabularyEntry] {
        store.filteredEntries(searchText: searchText, filter: filter, sort: sort)
    }

    private var selectedEntry: VocabularyEntry? {
        if let selectedID, let found = displayedEntries.first(where: { $0.id == selectedID }) {
            return found
        }
        return displayedEntries.first
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbarHeader
            Divider()

            HSplitView {
                leftListPane
                    .frame(minWidth: 270, idealWidth: 310, maxWidth: 420)

                rightDetailPane
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 740, minHeight: 500)
        .sheet(isPresented: $showReviewSheet) {
            FlashcardReviewView(store: store)
        }
        .sheet(isPresented: $showPreferencesSheet) {
            PreferencesView()
        }
        .onAppear {
            syncSelectionNotes()
        }
        .onChange(of: selectedID) { _ in
            syncSelectionNotes()
        }
    }

    // MARK: - Toolbar Header

    private var toolbarHeader: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("搜索单词、释义、笔记或来源 App...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .frame(maxWidth: 260)

            Picker("状态筛选", selection: $filter) {
                ForEach(VocabularyFilter.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 250)

            Picker("排序", selection: $sort) {
                ForEach(VocabularySort.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 100)

            Spacer()

            Button {
                showReviewSheet = true
            } label: {
                Label("开始复习", systemImage: "rectangle.stack.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.entries.isEmpty)

            Button {
                exportCSVFile()
            } label: {
                Label("导出 CSV", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .disabled(store.entries.isEmpty)

            Button {
                showPreferencesSheet = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.bordered)
            .help("设置")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Left List

    private var leftListPane: some View {
        VStack(spacing: 0) {
            HStack {
                Text("共 \(displayedEntries.count) 条（总计 \(store.entries.count) 条）")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
                if let exportNotice {
                    Text(exportNotice)
                        .font(.system(size: 11))
                        .foregroundColor(.green)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

            Divider()

            if displayedEntries.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "books.vertical")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text(store.entries.isEmpty ? "生词本暂无收录" : "没有匹配的词条")
                        .font(.system(size: 14, weight: .medium))
                    Text(store.entries.isEmpty
                         ? "选中任意英文后按 \(settings.hotkeyPreset.displayName) 查词，点击「收录」即可保存在这里。"
                         : "试试更换搜索关键词或切换筛选状态。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(displayedEntries, selection: $selectedID) { entry in
                    wordRow(entry: entry)
                        .tag(entry.id)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedID = entry.id
                        }
                }
                .listStyle(.inset)
            }
        }
    }

    private func wordRow(entry: VocabularyEntry) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.word)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)

                    masteryBadge(entry.masteryLevel)
                }

                if !entry.phonetic.isEmpty {
                    Text(entry.phonetic)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                if !entry.chineseMeaning.isEmpty {
                    Text(entry.chineseMeaning.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                speech.speak(text: entry.word, accent: settings.preferredAccent)
            } label: {
                Image(systemName: "speaker.wave.2")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("播放发音")
        }
        .padding(.vertical, 4)
    }

    // MARK: - Right Detail

    private var rightDetailPane: some View {
        Group {
            if let entry = selectedEntry {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(entry.word)
                                    .font(.system(size: entry.word.count > 24 ? 20 : 28, weight: .bold))
                                    .textSelection(.enabled)

                                HStack(spacing: 8) {
                                    if !entry.phonetic.isEmpty {
                                        Text(entry.phonetic)
                                            .font(.system(size: 13, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }

                                    Button {
                                        speech.speak(text: entry.word, accent: .us)
                                    } label: {
                                        Label("美音", systemImage: "speaker.wave.2.fill")
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button {
                                        speech.speak(text: entry.word, accent: .uk)
                                    } label: {
                                        Label("英音", systemImage: "speaker.wave.2.fill")
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }

                            Spacer()

                            Button(role: .destructive) {
                                store.remove(id: entry.id)
                                if selectedID == entry.id {
                                    selectedID = displayedEntries.first?.id
                                }
                            } label: {
                                Label("删除", systemImage: "trash")
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        // Mastery picker
                        HStack(spacing: 10) {
                            Text("掌握程度：")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(.secondary)

                            ForEach(MasteryLevel.allCases) { level in
                                Button {
                                    store.updateMastery(id: entry.id, level: level)
                                } label: {
                                    Text(level.title)
                                        .font(.system(size: 12, weight: .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(entry.masteryLevel == level ? masteryColor(level).opacity(0.22) : Color.primary.opacity(0.06))
                                        .foregroundColor(entry.masteryLevel == level ? masteryColor(level) : .secondary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Chinese meaning
                        detailCard(title: "中文释义") {
                            Text(entry.chineseMeaning.isEmpty ? "暂无释义" : entry.chineseMeaning)
                                .font(.system(size: 15))
                                .textSelection(.enabled)
                        }

                        // English definition & example
                        if !entry.englishDefinition.isEmpty || !entry.exampleSentence.isEmpty {
                            detailCard(title: "英文释义与例句") {
                                VStack(alignment: .leading, spacing: 8) {
                                    if !entry.englishDefinition.isEmpty {
                                        Text(entry.englishDefinition)
                                            .font(.system(size: 13))
                                            .textSelection(.enabled)
                                    }
                                    if !entry.exampleSentence.isEmpty {
                                        HStack(alignment: .top) {
                                            Text("“\(entry.exampleSentence)”")
                                                .font(.system(size: 13))
                                                .italic()
                                                .foregroundColor(.secondary)
                                                .textSelection(.enabled)
                                            Spacer()
                                            Button {
                                                speech.speak(text: entry.exampleSentence, accent: settings.preferredAccent)
                                            } label: {
                                                Image(systemName: "speaker.wave.2")
                                                    .font(.system(size: 12))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }

                        // Personal notes
                        detailCard(title: "我的记忆笔记") {
                            VStack(alignment: .trailing, spacing: 8) {
                                TextEditor(text: $editingNotes)
                                    .font(.system(size: 13))
                                    .frame(minHeight: 76)
                                    .padding(6)
                                    .background(Color(nsColor: .textBackgroundColor))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                                    )

                                Button("保存笔记") {
                                    store.updateNotes(id: entry.id, notes: editingNotes)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(editingNotes == entry.notes)
                            }
                        }

                        // Metadata footer
                        HStack(spacing: 16) {
                            if !entry.sourceApp.isEmpty {
                                Label("来源：\(entry.sourceApp)", systemImage: "app.badge")
                            }
                            Label("复习次数：\(entry.reviewCount)", systemImage: "arrow.clockwise")
                            Label("收录于：\(formattedDate(entry.createdAt))", systemImage: "calendar")
                        }
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                    }
                    .padding(20)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.45))
                    Text("选择左侧词条查看详情")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func detailCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func masteryBadge(_ level: MasteryLevel) -> some View {
        Text(level.title)
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(masteryColor(level).opacity(0.16))
            .foregroundColor(masteryColor(level))
            .clipShape(Capsule())
    }

    private func masteryColor(_ level: MasteryLevel) -> Color {
        switch level {
        case .learning: return .orange
        case .familiar: return .blue
        case .mastered: return .green
        }
    }

    private func syncSelectionNotes() {
        if selectedID == nil {
            selectedID = displayedEntries.first?.id
        }
        editingNotes = selectedEntry?.notes ?? ""
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private func exportCSVFile() {
        let panel = NSSavePanel()
        panel.title = "导出生词本为 CSV"
        panel.nameFieldStringValue = "WordPeek-Vocabulary.csv"
        panel.allowedContentTypes = [.commaSeparatedText]

        if panel.runModal() == .OK, let url = panel.url {
            let csv = store.exportCSV(items: displayedEntries)
            do {
                try csv.write(to: url, atomically: true, encoding: .utf8)
                exportNotice = "导出成功"
            } catch {
                exportNotice = "导出失败"
            }
        }
    }
}
