import Foundation
import Combine

final class SettingsStore: ObservableObject {
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let provider = "ai_provider"
        static let modelName = "ai_model_name"
        static let customBaseURL = "ai_custom_base_url"
        static let speechLanguage = "speech_language"
        static let autoStartOnOpen = "auto_start_on_open"
        static let autoLoadLatestScreenshot = "auto_load_latest_screenshot"
        static let speakRepliesAloud = "speak_replies_aloud"
        static let continuousListening = "continuous_listening"
        static let confirmSensitiveActions = "confirm_sensitive_actions"
    }

    @Published var provider: AIProvider {
        didSet {
            defaults.set(provider.rawValue, forKey: Keys.provider)
            if modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                modelName == oldValue.defaultModel {
                modelName = provider.defaultModel
            }
        }
    }

    @Published var modelName: String {
        didSet { defaults.set(modelName, forKey: Keys.modelName) }
    }

    @Published var customBaseURL: String {
        didSet { defaults.set(customBaseURL, forKey: Keys.customBaseURL) }
    }

    @Published var speechLanguage: SpeechLanguageOption {
        didSet { defaults.set(speechLanguage.rawValue, forKey: Keys.speechLanguage) }
    }

    @Published var apiKey: String {
        didSet { KeychainStore.saveAPIKey(apiKey) }
    }

    @Published var autoStartOnOpen: Bool {
        didSet { defaults.set(autoStartOnOpen, forKey: Keys.autoStartOnOpen) }
    }

    @Published var autoLoadLatestScreenshot: Bool {
        didSet { defaults.set(autoLoadLatestScreenshot, forKey: Keys.autoLoadLatestScreenshot) }
    }

    @Published var speakRepliesAloud: Bool {
        didSet { defaults.set(speakRepliesAloud, forKey: Keys.speakRepliesAloud) }
    }

    @Published var continuousListening: Bool {
        didSet { defaults.set(continuousListening, forKey: Keys.continuousListening) }
    }

    @Published var confirmSensitiveActions: Bool {
        didSet { defaults.set(confirmSensitiveActions, forKey: Keys.confirmSensitiveActions) }
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init() {
        let savedProvider = AIProvider(rawValue: defaults.string(forKey: Keys.provider) ?? "") ?? .gemini
        self.provider = savedProvider
        self.modelName = defaults.string(forKey: Keys.modelName) ?? savedProvider.defaultModel
        self.customBaseURL = defaults.string(forKey: Keys.customBaseURL) ?? "https://api.openai.com/v1"
        self.speechLanguage = SpeechLanguageOption(rawValue: defaults.string(forKey: Keys.speechLanguage) ?? "") ?? .egyptianArabic
        self.apiKey = KeychainStore.loadAPIKey()
        self.autoStartOnOpen = defaults.object(forKey: Keys.autoStartOnOpen) as? Bool ?? true
        self.autoLoadLatestScreenshot = defaults.object(forKey: Keys.autoLoadLatestScreenshot) as? Bool ?? true
        self.speakRepliesAloud = defaults.object(forKey: Keys.speakRepliesAloud) as? Bool ?? true
        self.continuousListening = defaults.object(forKey: Keys.continuousListening) as? Bool ?? false
        self.confirmSensitiveActions = defaults.object(forKey: Keys.confirmSensitiveActions) as? Bool ?? true
    }
}
