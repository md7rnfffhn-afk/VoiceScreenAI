import PhotosUI
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AgentViewModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var speechManager: SpeechManager

    @State private var showSettings = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    private var orbColor: Color {
        switch viewModel.state {
        case .idle:
            return .blue
        case .listening:
            return .green
        case .thinking:
            return .orange
        case .speaking:
            return .purple
        case .awaitingConfirmation:
            return .yellow
        case .error:
            return .red
        }
    }

    private var orbIcon: String {
        switch viewModel.state {
        case .idle:
            return "mic.fill"
        case .listening:
            return "waveform"
        case .thinking:
            return "sparkles"
        case .speaking:
            return "speaker.wave.3.fill"
        case .awaitingConfirmation:
            return "checkmark.shield.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    private var isBusy: Bool {
        switch viewModel.state {
        case .listening, .thinking, .speaking:
            return true
        default:
            return false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if !settings.hasAPIKey {
                        setupBanner
                    }

                    // Main pulsing Voice Orb
                    VStack(spacing: 14) {
                        Button {
                            Task { await viewModel.toggleVoiceSession() }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(orbColor.opacity(0.16))
                                    .frame(width: 170, height: 170)
                                    .scaleEffect(isBusy ? 1.08 : 1.0)
                                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isBusy)

                                Circle()
                                    .fill(orbColor.gradient)
                                    .frame(width: 124, height: 124)
                                    .shadow(color: orbColor.opacity(0.35), radius: 18, x: 0, y: 8)

                                Image(systemName: orbIcon)
                                    .font(.system(size: 44, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)

                        Text(viewModel.state.label)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.primary)

                        if !speechManager.liveTranscript.isEmpty {
                            Text("«\(speechManager.liveTranscript)»")
                                .font(.body)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                        }

                        if isBusy {
                            Button(role: .destructive) {
                                viewModel.stopEverythingAndReset(status: "تم الإيقاف والرجوع للوضع الطبيعي.")
                            } label: {
                                Label("إيقاف والعودة للوضع الطبيعي", systemImage: "stop.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.vertical, 8)

                    // Confirmation card for sensitive actions
                    if let action = viewModel.pendingAction {
                        confirmationCard(for: action)
                    }

                    // Latest AI Reply
                    if !viewModel.latestReply.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("رد المساعد الذكي", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(viewModel.latestReply)
                                .font(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    }

                    if !viewModel.statusMessage.isEmpty {
                        Text(viewModel.statusMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    // Screenshot controls
                    screenshotCard

                    // Quick text input fallback
                    HStack(spacing: 8) {
                        TextField("أو اكتب أمرك هنا...", text: $viewModel.typedCommand)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.send)
                            .onSubmit {
                                Task { await viewModel.sendTypedCommand() }
                            }

                        Button {
                            Task { await viewModel.sendTypedCommand() }
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .padding(10)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.typedCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    // Power button note
                    HStack(spacing: 10) {
                        Image(systemName: "power")
                            .foregroundStyle(.red)
                        Text("للإغلاق الفوري والرجوع للوضع الطبيعي: اضغط زرار الباور أو قل «اقفل».")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

                    // History
                    if !viewModel.history.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("آخر الأوامر")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(viewModel.history.prefix(5)) { entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("أنت: \(entry.userCommand)")
                                        .font(.caption.weight(.semibold))
                                    Text(entry.aiReply)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let actionLabel = entry.actionLabel {
                                        Text("إجراء: \(actionLabel)")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.blue)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("المساعد الذكي")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(settings: settings)
                    .environment(\.layoutDirection, .rightToLeft)
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem = newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        viewModel.attachedScreenshot = image
                        viewModel.statusMessage = "تم إرفاق صورة الشاشة بنجاح."
                    }
                }
            }
        }
    }

    private var setupBanner: some View {
        Button {
            showSettings = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("خطوة واحدة للتشغيل")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("اضغط هنا لإضافة مفتاح Google Gemini أو OpenAI.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var screenshotCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("صورة الشاشة المرفقة", systemImage: "iphone.gen3")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if viewModel.attachedScreenshot != nil {
                    Button("مسح", role: .destructive) {
                        viewModel.attachedScreenshot = nil
                    }
                    .font(.caption)
                }
            }

            if let image = viewModel.attachedScreenshot {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .frame(maxWidth: .infinity)
            } else {
                Text("خد لقطة شاشة لأي تطبيق وافتح المساعد (أو اضغط زر الإجراء) وهيفهمها فوراً.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.loadLatestScreenshotManually() }
                } label: {
                    Label("آخر لقطة", systemImage: "photo.on.rectangle")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("اختر صورة", systemImage: "plus.square.on.square")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)

                Button {
                    viewModel.pasteImageFromClipboard()
                } label: {
                    Label("لصق", systemImage: "doc.on.clipboard")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func confirmationCard(for action: AgentAction) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("تأكيد قبل التنفيذ: \(action.actionDisplayTitle)", systemImage: "checkmark.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            if let val = action.value, !val.isEmpty {
                Text("الهدف: \(val)")
                    .font(.caption)
            }
            if let msg = action.message, !msg.isEmpty {
                Text("الرسالة: \(msg)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    Task { await viewModel.confirmPendingAction() }
                } label: {
                    Text("نفّذ الآن")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(role: .cancel) {
                    viewModel.cancelPendingAction()
                } label: {
                    Text("إلغاء")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
