import SwiftUI
import Speech
import AVFoundation

/// Голосовой поиск: распознавание речи на русском (на устройстве, если iPhone это поддерживает)
@Observable
final class SpeechListener {
    var text = ""
    var listening = false
    var error: String?
    var level: CGFloat = 0
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))

    @MainActor
    func start() async {
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard speech == .authorized else { error = "Разрешите распознавание речи в Настройках"; return }
        guard await AVAudioApplication.requestRecordPermission() else { error = "Разрешите доступ к микрофону в Настройках"; return }
        guard let recognizer, recognizer.isAvailable else { error = "Распознавание речи сейчас недоступно"; return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
            request = req
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { [weak self] buf, _ in
                req.append(buf)
                guard let ch = buf.floatChannelData?[0] else { return }
                let n = Int(buf.frameLength); var sum: Float = 0
                for i in stride(from: 0, to: n, by: 8) { sum += abs(ch[i]) }
                let lvl = CGFloat(min(1, sum / Float(max(n / 8, 1)) * 12))
                DispatchQueue.main.async { self?.level = lvl }
            }
            engine.prepare()
            try engine.start()
            listening = true; text = ""; error = nil
            task = recognizer.recognitionTask(with: req) { [weak self] result, err in
                DispatchQueue.main.async {
                    if let r = result { self?.text = r.bestTranscription.formattedString }
                    if err != nil || result?.isFinal == true { self?.stop() }
                }
            }
        } catch { self.error = "Не удалось включить микрофон"; stop() }
    }

    func stop() {
        guard listening || engine.isRunning else { return }
        engine.stop(); engine.inputNode.removeTap(onBus: 0)
        request?.endAudio(); task?.cancel()
        request = nil; task = nil; listening = false; level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Шторка голосового поиска
struct VoiceSearchSheet: View {
    var onResult: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var listener = SpeechListener()

    var body: some View {
        VStack(spacing: 22) {
            Text(listener.listening ? "Говорите…" : "Голосовой поиск").font(.title3.bold()).padding(.top, 28)
            Text(listener.text.isEmpty ? "Например: «кроссовер до двух миллионов, автомат, не старше 2018 года»" : listener.text)
                .font(listener.text.isEmpty ? .subheadline : .title3.weight(.semibold))
                .foregroundStyle(listener.text.isEmpty ? .secondary : .primary)
                .multilineTextAlignment(.center).padding(.horizontal, 24).frame(minHeight: 80)
                .animation(.snappy, value: listener.text)
            ZStack {
                Circle().fill(Theme.accent.opacity(0.18)).frame(width: 120 + listener.level * 60, height: 120 + listener.level * 60)
                    .animation(.easeOut(duration: 0.12), value: listener.level)
                Button {
                    if listener.listening { finish() } else { Task { await listener.start() } }
                } label: {
                    Image(systemName: listener.listening ? "stop.fill" : "mic.fill").font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 92, height: 92).background(Theme.accentGradient, in: .circle)
                }
                .accessibilityLabel(listener.listening ? "Остановить и искать" : "Начать говорить")
            }
            .frame(height: 190)
            if let e = listener.error { Text(e).font(.footnote).foregroundStyle(Theme.danger) }
            if !listener.text.isEmpty && !listener.listening {
                GlassButton(title: "Искать", icon: "magnifyingglass", style: .prominent, fullWidth: false) { finish() }
            }
            Spacer()
        }
        .presentationDetents([.medium])
        .presentationBackground(.ultraThinMaterial)
        .task { await listener.start() }
        .onDisappear { listener.stop() }
    }

    private func finish() {
        listener.stop()
        let t = listener.text.trimmingCharacters(in: .whitespaces)
        dismiss()
        if !t.isEmpty { onResult(t) }
    }
}

/// Плашка «Понял так: …» над результатами
struct UnderstoodBar: View {
    var items: [String]
    var body: some View {
        if !items.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                Text("Понял так: " + items.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(12).glassCard(16)
        }
    }
}
