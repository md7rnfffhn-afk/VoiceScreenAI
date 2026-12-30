import AVFoundation
import Foundation
import Speech

@MainActor
final class SpeechManager: NSObject, ObservableObject {
    @Published var liveTranscript: String = ""
    @Published var isListening: Bool = false
    @Published var isSpeaking: Bool = false

    private let audioEngine = AVAudioEngine()
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var silenceTimer: Timer?
    private var hasInstalledTap = false
    private var hasCompletedCurrentUtterance = false

    var onFinalTranscript: ((String) -> Void)?
    var onFinishedSpeaking: (() -> Void)?
    var onError: ((String) -> Void)?

    override init() {
        super.init()
        speechSynthesizer.delegate = self
    }

    func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            return false
        }

        let micGranted = await AVAudioApplication.requestRecordPermission()
        return micGranted
    }

    private func buildRecognizer(for languageCode: String) -> SFSpeechRecognizer? {
        let candidates = [languageCode, "ar-EG", "ar-SA", "ar", Locale.current.identifier]
        for code in candidates {
            if let recognizer = SFSpeechRecognizer(locale: Locale(identifier: code)), recognizer.isAvailable {
                return recognizer
            }
        }
        return SFSpeechRecognizer()
    }

    func startListening(languageCode: String) async {
        stopSpeaking()
        stopListeningOnly()

        let granted = await requestPermissions()
        guard granted else {
            onError?("من فضلك اسمح بصلاحية الميكروفون والتعرف على الكلام من الإعدادات.")
            return
        }

        guard let recognizer = buildRecognizer(for: languageCode) else {
            onError?("ميزة التعرف على الكلام غير متوفرة حالياً.")
            return
        }
        speechRecognizer = recognizer

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            if hasInstalledTap {
                inputNode.removeTap(onBus: 0)
                hasInstalledTap = false
            }

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                self?.recognitionRequest?.append(buffer)
            }
            hasInstalledTap = true

            audioEngine.prepare()
            try audioEngine.start()

            liveTranscript = ""
            isListening = true
            hasCompletedCurrentUtterance = false

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self = self else { return }
                    if let result = result {
                        let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            self.liveTranscript = text
                            self.resetSilenceTimer()
                        }
                        if result.isFinal {
                            self.finishListeningWithTranscript(self.liveTranscript)
                            return
                        }
                    }

                    if let error = error {
                        if !self.hasCompletedCurrentUtterance {
                            let nsError = error as NSError
                            // Ignore cancellation errors triggered when user stops manually or locks phone
                            if nsError.code != 216 && nsError.code != 1110 {
                                self.finishListeningWithTranscript(self.liveTranscript)
                            }
                        }
                    }
                }
            }
        } catch {
            stopListeningOnly()
            onError?("تعذر تشغيل الميكروفون: \(error.localizedDescription)")
        }
    }

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.isListening else { return }
                self.finishListeningWithTranscript(self.liveTranscript)
            }
        }
    }

    func finishListeningWithTranscript(_ text: String) {
        guard !hasCompletedCurrentUtterance else { return }
        hasCompletedCurrentUtterance = true
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        stopListeningOnly()
        if !cleaned.isEmpty {
            onFinalTranscript?(cleaned)
        }
    }

    func stopListeningOnly() {
        silenceTimer?.invalidate()
        silenceTimer = nil

        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasInstalledTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasInstalledTap = false
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
    }

    func speak(_ text: String, languageCode: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            onFinishedSpeaking?()
            return
        }

        stopListeningOnly()
        stopSpeaking()

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try audioSession.setActive(true)
        } catch {
            // Continue with default session if activation fails
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = preferredVoice(for: languageCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
        utterance.pitchMultiplier = 1.0

        isSpeaking = true
        speechSynthesizer.speak(utterance)
    }

    private func preferredVoice(for languageCode: String) -> AVSpeechSynthesisVoice? {
        if let exact = AVSpeechSynthesisVoice(language: languageCode) {
            return exact
        }
        let voices = AVSpeechSynthesisVoice.speechVoices()
        if languageCode.hasPrefix("ar") {
            return voices.first(where: { $0.language == "ar-EG" })
                ?? voices.first(where: { $0.language == "ar-SA" })
                ?? voices.first(where: { $0.language.hasPrefix("ar") })
        }
        return voices.first(where: { $0.language.hasPrefix("en") })
    }

    func stopSpeaking() {
        if speechSynthesizer.isSpeaking || speechSynthesizer.isPaused {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    func stopAllAndReleaseAudio() {
        hasCompletedCurrentUtterance = true
        stopListeningOnly()
        stopSpeaking()
        liveTranscript = ""

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Safe to ignore when already inactive
        }
    }

    static func isStopCommand(_ text: String) -> Bool {
        let normalized = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let stopPhrases = [
            "اقفل", "إقفل", "وقف", "قف", "خلاص", "ارجع طبيعي", "رجع الموبايل طبيعي",
            "انهاء", "إنهاء", "اغلق", "أغلق", "stop", "exit", "close", "quit"
        ]
        return stopPhrases.contains(where: { normalized == $0 || normalized.hasPrefix($0 + " ") })
    }
}

extension SpeechManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.onFinishedSpeaking?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
        }
    }
}
