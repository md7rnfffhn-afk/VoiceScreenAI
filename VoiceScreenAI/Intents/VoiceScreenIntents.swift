import AppIntents
import Foundation
import UIKit

@MainActor
final class PendingLaunchBridge: ObservableObject {
    static let shared = PendingLaunchBridge()

    @Published var pendingStartVoice: Bool = false
    @Published var pendingStopVoice: Bool = false
    @Published var pendingScreenshotData: Data?
    @Published var pendingPrompt: String?

    private init() {}

    func consumeScreenshot() -> UIImage? {
        guard let data = pendingScreenshotData else { return nil }
        pendingScreenshotData = nil
        return UIImage(data: data)
    }
}

struct AskVoiceScreenIntent: AppIntent {
    static var title: LocalizedStringResource = "تشغيل المساعد الذكي"
    static var description = IntentDescription("يفتح المساعد الذكي ويفهم الشاشة ويبدأ التحكم بالصوت فوراً. مناسب لزر الإجراء Action Button.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "صورة الشاشة")
    var screenshot: IntentFile?

    @Parameter(title: "أمر نصي اختياري")
    var initialCommand: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        if let data = screenshot?.data {
            PendingLaunchBridge.shared.pendingScreenshotData = data
        }
        if let cmd = initialCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty {
            PendingLaunchBridge.shared.pendingPrompt = cmd
        }
        PendingLaunchBridge.shared.pendingStartVoice = true
        return .result()
    }
}

struct StopVoiceScreenIntent: AppIntent {
    static var title: LocalizedStringResource = "إيقاف المساعد الذكي"
    static var description = IntentDescription("يوقف الاستماع ويرجّع الآيفون للوضع الطبيعي فوراً.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingLaunchBridge.shared.pendingStopVoice = true
        NotificationCenter.default.post(name: .voiceAgentStopRequested, object: nil)
        return .result()
    }
}

struct VoiceScreenShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskVoiceScreenIntent(),
            phrases: [
                "شغل \(.applicationName)",
                "افتح \(.applicationName)",
                "اسأل \(.applicationName)",
                "Start \(.applicationName)"
            ],
            shortTitle: "المساعد الذكي",
            systemImageName: "waveform.circle.fill"
        )
    }
}

extension Notification.Name {
    static let voiceAgentStopRequested = Notification.Name("voiceAgentStopRequested")
}
