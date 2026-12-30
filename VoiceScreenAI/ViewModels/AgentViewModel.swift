import Combine
import Foundation
import UIKit

@MainActor
final class AgentViewModel: ObservableObject {
    @Published var state: AgentState = .idle
    @Published var attachedScreenshot: UIImage?
    @Published var latestReply: String = ""
    @Published var statusMessage: String = ""
    @Published var pendingAction: AgentAction?
    @Published var history: [InteractionEntry] = []
    @Published var typedCommand: String = ""

    let settings: SettingsStore
    let speechManager = SpeechManager()
    private let aiService = AIVisionService()
    private var cancellables = Set<AnyCancellable>()
    private var hasHandledInitialLaunch = false

    init(settings: SettingsStore) {
        self.settings = settings
        bindCallbacks()
    }

    private func bindCallbacks() {
        speechManager.onFinalTranscript = { [weak self] text in
            guard let self = self else { return }
            if SpeechManager.isStopCommand(text) {
                self.stopEverythingAndReset(status: "تم الإيقاف والرجوع للوضع الطبيعي.")
                return
            }
            Task { @MainActor in
                await self.processCommand(text)
            }
        }

        speechManager.onFinishedSpeaking = { [weak self] in
            guard let self = self else { return }
            if self.pendingAction != nil {
                self.state = .awaitingConfirmation
            } else if self.settings.continuousListening && self.state == .speaking {
                Task { @MainActor in
                    await self.startVoiceSession(loadScreenshotIfNeeded: false)
                }
            } else if self.state == .speaking {
                self.state = .idle
            }
        }

        speechManager.onError = { [weak self] msg in
            self?.state = .error(msg)
        }

        // Stop immediately when requested by AppIntent or Power/Side Button lock notification
        NotificationCenter.default.publisher(for: .voiceAgentStopRequested)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.stopEverythingAndReset(status: "تم الإيقاف.")
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.stopEverythingAndReset(status: "تم الإيقاف تلقائياً عند قفل الشاشة.")
            }
            .store(in: &cancellables)
    }

    func handleAppLaunchIfNeeded() async {
        let bridge = PendingLaunchBridge.shared
        if let incomingImage = bridge.consumeScreenshot() {
            attachedScreenshot = incomingImage
        }

        if let incomingPrompt = bridge.pendingPrompt {
            bridge.pendingPrompt = nil
            bridge.pendingStartVoice = false
            await processCommand(incomingPrompt)
            return
        }

        if bridge.pendingStartVoice {
            bridge.pendingStartVoice = false
            await startVoiceSession(loadScreenshotIfNeeded: attachedScreenshot == nil)
            return
        }

        if !hasHandledInitialLaunch {
            hasHandledInitialLaunch = true
            if settings.autoStartOnOpen && settings.hasAPIKey {
                await startVoiceSession(loadScreenshotIfNeeded: true)
            }
        }
    }

    func toggleVoiceSession() async {
        switch state {
        case .listening, .thinking, .speaking:
            stopEverythingAndReset(status: "تم الإيقاف والرجوع للوضع الطبيعي.")
        case .idle, .error, .awaitingConfirmation:
            await startVoiceSession(loadScreenshotIfNeeded: attachedScreenshot == nil)
        }
    }

    func startVoiceSession(loadScreenshotIfNeeded: Bool) async {
        guard settings.hasAPIKey else {
            state = .error("أضف مفتاح API في الإعدادات الأول علشان يشتغل المساعد.")
            return
        }

        pendingAction = nil
        statusMessage = ""

        if loadScreenshotIfNeeded && settings.autoLoadLatestScreenshot {
            if let latest = await ScreenshotHelper.fetchLatestScreenshot(maxAgeSeconds: 600) {
                attachedScreenshot = latest
                statusMessage = "تم التقاط آخر لقطة شاشة تلقائياً."
            }
        }

        state = .listening
        await speechManager.startListening(languageCode: settings.speechLanguage.rawValue)
    }

    func sendTypedCommand() async {
        let trimmed = typedCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        typedCommand = ""
        await processCommand(trimmed)
    }

    func processCommand(_ command: String) async {
        speechManager.stopListeningOnly()
        speechManager.stopSpeaking()
        pendingAction = nil
        state = .thinking
        statusMessage = ""

        do {
            let response = try await aiService.ask(
                command: command,
                screenshot: attachedScreenshot,
                provider: settings.provider,
                model: settings.modelName,
                apiKey: settings.apiKey,
                customBaseURL: settings.customBaseURL
            )

            latestReply = response.reply
            let action = response.action
            let hasRealAction = action != nil && (action?.type.lowercased() ?? "none") != "none"

            history.insert(
                InteractionEntry(
                    timestamp: Date(),
                    userCommand: command,
                    aiReply: response.reply,
                    actionLabel: hasRealAction ? action?.actionDisplayTitle : nil
                ),
                at: 0
            )
            if history.count > 20 { history.removeLast() }

            if let action = action, hasRealAction {
                if action.requiresConfirmation && settings.confirmSensitiveActions {
                    pendingAction = action
                    state = .awaitingConfirmation
                } else {
                    let resultMsg = await ActionExecutor.execute(action)
                    if !resultMsg.isEmpty {
                        statusMessage = resultMsg
                    }
                    state = settings.speakRepliesAloud ? .speaking : .idle
                }
            } else {
                state = settings.speakRepliesAloud ? .speaking : .idle
            }

            if settings.speakRepliesAloud {
                speechManager.speak(response.reply, languageCode: settings.speechLanguage.rawValue)
            }
        } catch is CancellationError {
            state = .idle
        } catch {
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled {
                state = .idle
            } else {
                state = .error(error.localizedDescription)
            }
        }
    }

    func confirmPendingAction() async {
        guard let action = pendingAction else { return }
        pendingAction = nil
        let resultMsg = await ActionExecutor.execute(action)
        statusMessage = resultMsg
        state = .idle
    }

    func cancelPendingAction() {
        pendingAction = nil
        statusMessage = "تم إلغاء الإجراء."
        state = .idle
    }

    func pasteImageFromClipboard() {
        if let image = UIPasteboard.general.image {
            attachedScreenshot = image
            statusMessage = "تم لصق الصورة من الحافظة."
        } else {
            statusMessage = "لا توجد صورة في الحافظة."
        }
    }

    func loadLatestScreenshotManually() async {
        if let latest = await ScreenshotHelper.fetchLatestScreenshot(maxAgeSeconds: 86400) {
            attachedScreenshot = latest
            statusMessage = "تم تحميل آخر لقطة شاشة."
        } else {
            statusMessage = "لا توجد لقطة شاشة متاحة. تأكد من صلاحية الصور."
        }
    }

    func stopEverythingAndReset(status: String = "") {
        aiService.cancelActiveRequest()
        speechManager.stopAllAndReleaseAudio()
        pendingAction = nil
        state = .idle
        if !status.isEmpty {
            statusMessage = status
        }
    }
}
