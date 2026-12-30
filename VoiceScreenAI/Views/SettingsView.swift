import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("الذكاء الاصطناعي") {
                    Picker("المزوّد", selection: $settings.provider) {
                        ForEach(AIProvider.allCases) { provider in
                            Text(provider.displayName).tag(provider)
                        }
                    }

                    SecureField("مفتاح API", text: $settings.apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    TextField("اسم الموديل", text: $settings.modelName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    if settings.provider == .openai {
                        TextField("رابط API (Base URL)", text: $settings.customBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.URL)
                    }

                    Text("يُحفظ المفتاح بأمان داخل Keychain على جهازك فقط.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("الصوت واللغة") {
                    Picker("لغة الاستماع والنطق", selection: $settings.speechLanguage) {
                        ForEach(SpeechLanguageOption.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }

                    Toggle("نطق الردود بالصوت تلقائياً", isOn: $settings.speakRepliesAloud)
                    Toggle("الاستمرار في الاستماع بعد كل رد", isOn: $settings.continuousListening)
                }

                Section("التشغيل التلقائي والأمان") {
                    Toggle("ابدأ الاستماع فوراً عند فتح التطبيق", isOn: $settings.autoStartOnOpen)
                    Toggle("التقاط آخر لقطة شاشة تلقائياً", isOn: $settings.autoLoadLatestScreenshot)
                    Toggle("طلب تأكيد قبل الاتصال أو الرسائل", isOn: $settings.confirmSensitiveActions)
                }

                Section("الربط بزر الإجراء (iPhone 15 Pro Max)") {
                    Text("الإعدادات ← زر الإجراء (Action Button) ← اختصار ← اختر اختصاراً يقوم بـ: (1) التقاط لقطة شاشة (Take Screenshot)، (2) «تشغيل المساعد الذكي» مع تمرير الصورة.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("عند الضغط على زرار الباور، تتوقف الجلسة والميكروفون تلقائياً ويرجع الآيفون للوضع الطبيعي.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("الإعدادات")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}
