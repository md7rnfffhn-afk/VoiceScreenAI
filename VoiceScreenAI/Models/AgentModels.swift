import Foundation
import UIKit

enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case gemini = "gemini"
    case openai = "openai"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gemini:
            return "Google Gemini (الأسهل)"
        case .openai:
            return "OpenAI / متوافق"
        }
    }

    var defaultModel: String {
        switch self {
        case .gemini:
            return "gemini-2.5-flash"
        case .openai:
            return "gpt-4o-mini"
        }
    }
}

enum SpeechLanguageOption: String, CaseIterable, Identifiable {
    case egyptianArabic = "ar-EG"
    case saudiArabic = "ar-SA"
    case englishUS = "en-US"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .egyptianArabic:
            return "مصري (ar-EG)"
        case .saudiArabic:
            return "عربي / سعودي (ar-SA)"
        case .englishUS:
            return "English (en-US)"
        }
    }
}

enum AgentState: Equatable {
    case idle
    case listening
    case thinking
    case speaking
    case awaitingConfirmation
    case error(String)

    var label: String {
        switch self {
        case .idle:
            return "جاهز — اضغط لبدء التحكم بالصوت"
        case .listening:
            return "أسمعك الآن... تكلّم"
        case .thinking:
            return "بفهم الشاشة وبجهّز الرد..."
        case .speaking:
            return "أتحدث الآن..."
        case .awaitingConfirmation:
            return "في انتظار تأكيدك للتنفيذ"
        case .error(let msg):
            return msg
        }
    }
}

struct AgentAction: Codable, Equatable {
    let type: String
    let value: String?
    let title: String?
    let message: String?

    var requiresConfirmation: Bool {
        switch type.lowercased() {
        case "call", "sms", "whatsapp":
            return true
        default:
            return false
        }
    }

    var actionDisplayTitle: String {
        switch type.lowercased() {
        case "call":
            return "اتصال هاتفي"
        case "sms":
            return "إرسال رسالة SMS"
        case "whatsapp":
            return "فتح محادثة واتساب"
        case "open_url":
            return "فتح رابط في Safari"
        case "maps":
            return "فتح الموقع في الخرائط"
        case "search_web":
            return "بحث في الويب"
        case "search_youtube":
            return "بحث في يوتيوب"
        case "create_reminder":
            return "إضافة تذكير"
        case "copy_text":
            return "نسخ النص للحافظة"
        case "open_settings":
            return "فتح الإعدادات"
        default:
            return "بدون إجراء إضافي"
        }
    }
}

struct AIResponsePayload: Codable {
    let reply: String
    let action: AgentAction?
}

struct InteractionEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let userCommand: String
    let aiReply: String
    let actionLabel: String?
}
