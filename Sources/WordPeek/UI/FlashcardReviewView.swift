import SwiftUI
import WordPeekCore

struct FlashcardReviewView: View {
    @ObservedObject var store: VocabularyStore
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [VocabularyEntry] = []
    @State private var currentIndex: Int = 0
    @State private var showAnswer: Bool = false
    @State private var reviewedCount: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("生词复习卡片")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                if !queue.isEmpty && currentIndex < queue.count {
                    Text("\(currentIndex + 1) / \(queue.count)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Button("完成") {
                    speech.stop()
                    dismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(16)

            Divider()

            if queue.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 40))
                        .foregroundColor(.green)
                    Text("生词本还是空的")
                        .font(.headline)
                    Text("先去网页或应用里选中英文，按 \(settings.hotkeyPreset.displayName) 查词并收录吧。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            } else if currentIndex >= queue.count {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 42))
                        .foregroundColor(.orange)
                    Text("本轮复习完成！")
                        .font(.title2.bold())
                    Text("共复习了 \(reviewedCount) 个词条，继续保持！")
                        .foregroundColor(.secondary)
                    HStack(spacing: 12) {
                        Button("再来一轮") {
                            startSession()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("返回生词本") {
                            dismiss()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, 6)
                    Spacer()
                }
            } else {
                let current = queue[currentIndex]
                VStack(spacing: 18) {
                    Spacer()

                    VStack(spacing: 12) {
                        Text(current.word)
                            .font(.system(size: current.word.count > 24 ? 20 : 30, weight: .bold))
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)

                        if !current.phonetic.isEmpty {
                            Text(current.phonetic)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundColor(.secondary)
                        }

                        HStack(spacing: 10) {
                            Button {
                                speech.speak(text: current.word, accent: .us)
                            } label: {
                                Label("美音", systemImage: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                speech.speak(text: current.word, accent: .uk)
                            } label: {
                                Label("英音", systemImage: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    if showAnswer {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(current.chineseMeaning.isEmpty ? "（无中文释义）" : current.chineseMeaning)
                                .font(.system(size: 16, weight: .medium))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if !current.exampleSentence.isEmpty {
                                Text("例句：\(current.exampleSentence)")
                                    .font(.system(size: 13))
                                    .italic()
                                    .foregroundColor(.secondary)
                            }

                            if !current.notes.isEmpty {
                                Text("笔记：\(current.notes)")
                                    .font(.system(size: 13))
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 460)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Button("显示中文释义") {
                            showAnswer = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .padding(.top, 8)
                    }

                    Spacer()

                    if showAnswer {
                        HStack(spacing: 12) {
                            Button {
                                rate(current: current, level: .learning)
                            } label: {
                                Text("没记住")
                                    .frame(minWidth: 90)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)

                            Button {
                                rate(current: current, level: .familiar)
                            } label: {
                                Text("有印象")
                                    .frame(minWidth: 90)
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)

                            Button {
                                rate(current: current, level: .mastered)
                            } label: {
                                Text("已掌握")
                                    .frame(minWidth: 90)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        }
                        .padding(.bottom, 20)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .frame(width: 560, height: 430)
        .onAppear {
            startSession()
        }
        .onDisappear {
            speech.stop()
        }
    }

    private func startSession() {
        let unmastered = store.entries.filter { $0.masteryLevel != .mastered }
        let pool = unmastered.isEmpty ? store.entries : unmastered
        queue = pool.sorted {
            if $0.reviewCount != $1.reviewCount { return $0.reviewCount < $1.reviewCount }
            return $0.updatedAt < $1.updatedAt
        }
        currentIndex = 0
        reviewedCount = 0
        showAnswer = false
        speakCurrentIfNeeded()
    }

    private func rate(current: VocabularyEntry, level: MasteryLevel) {
        store.updateMastery(id: current.id, level: level, incrementReview: true)
        reviewedCount += 1
        currentIndex += 1
        showAnswer = false
        speakCurrentIfNeeded()
    }

    private func speakCurrentIfNeeded() {
        guard settings.autoSpeak, currentIndex < queue.count else { return }
        speech.speak(text: queue[currentIndex].word, accent: settings.preferredAccent)
    }
}
