import EventKit
import Foundation
import UIKit

@MainActor
enum ActionExecutor {
    static func execute(_ action: AgentAction) async -> String {
        let type = action.type.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let rawValue = action.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawTitle = action.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawMessage = action.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        switch type {
        case "none", "":
            return ""

        case "copy_text":
            let textToCopy = rawValue.isEmpty ? rawMessage : rawValue
            guard !textToCopy.isEmpty else { return "لا يوجد نص للنسخ." }
            UIPasteboard.general.string = textToCopy
            return "تم النسخ للحافظة."

        case "call":
            let digits = rawValue.filter { $0.isNumber || $0 == "+" }
            guard !digits.isEmpty, let url = URL(string: "tel://\(digits)") else {
                return "رقم الهاتف غير صالح."
            }
            UIApplication.shared.open(url)
            return "جاري فتح الاتصال..."

        case "sms":
            let digits = rawValue.filter { $0.isNumber || $0 == "+" }
            let encodedBody = rawMessage.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let urlString = encodedBody.isEmpty ? "sms:\(digits)" : "sms:\(digits)&body=\(encodedBody)"
            guard let url = URL(string: urlString) else { return "تعذر فتح تطبيق الرسائل." }
            UIApplication.shared.open(url)
            return "تم فتح تطبيق الرسائل."

        case "whatsapp":
            let digits = rawValue.filter { $0.isNumber }
            let encodedBody = rawMessage.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let urlString: String
            if !digits.isEmpty {
                urlString = encodedBody.isEmpty
                    ? "https://wa.me/\(digits)"
                    : "https://wa.me/\(digits)?text=\(encodedBody)"
            } else {
                urlString = encodedBody.isEmpty
                    ? "whatsapp://"
                    : "whatsapp://send?text=\(encodedBody)"
            }
            guard let url = URL(string: urlString) else { return "تعذر فتح واتساب." }
            UIApplication.shared.open(url)
            return "تم فتح واتساب."

        case "open_url":
            var urlString = rawValue
            if !urlString.lowercased().hasPrefix("http://") && !urlString.lowercased().hasPrefix("https://") {
                urlString = "https://\(urlString)"
            }
            guard let url = URL(string: urlString) else { return "الرابط غير صالح." }
            UIApplication.shared.open(url)
            return "تم فتح الرابط."

        case "maps":
            let q = (rawValue.isEmpty ? rawTitle : rawValue)
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            guard let url = URL(string: "https://maps.apple.com/?q=\(q)") else { return "تعذر فتح الخرائط." }
            UIApplication.shared.open(url)
            return "تم فتح الخرائط."

        case "search_web":
            let q = (rawValue.isEmpty ? rawTitle : rawValue)
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            guard let url = URL(string: "https://www.google.com/search?q=\(q)") else { return "تعذر البحث." }
            UIApplication.shared.open(url)
            return "تم فتح البحث."

        case "search_youtube":
            let q = (rawValue.isEmpty ? rawTitle : rawValue)
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            guard let url = URL(string: "https://www.youtube.com/results?search_query=\(q)") else { return "تعذر فتح يوتيوب." }
            UIApplication.shared.open(url)
            return "تم فتح يوتيوب."

        case "open_settings":
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
            return "تم فتح الإعدادات."

        case "create_reminder":
            return await createReminder(title: rawTitle.isEmpty ? rawValue : rawTitle, notes: rawMessage)

        default:
            return ""
        }
    }

    private static func createReminder(title: String, notes: String) async -> String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return "عنوان التذكير غير واضح." }

        let store = EKEventStore()
        do {
            let granted = try await store.requestFullAccessToReminders()
            guard granted else {
                return "يرجى السماح بصلاحية التذكيرات من الإعدادات."
            }
            let reminder = EKReminder(eventStore: store)
            reminder.title = trimmedTitle
            reminder.notes = notes.isEmpty ? nil : notes
            reminder.calendar = store.defaultCalendarForNewReminders()
            try store.save(reminder, commit: true)
            return "تم إضافة التذكير بنجاح ✓"
        } catch {
            return "تعذر حفظ التذكير: \(error.localizedDescription)"
        }
    }
}
