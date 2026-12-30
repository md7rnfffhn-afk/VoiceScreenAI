import SwiftUI

@main
struct VoiceScreenAIApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var viewModel: AgentViewModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = SettingsStore()
        _settings = StateObject(wrappedValue: store)
        _viewModel = StateObject(wrappedValue: AgentViewModel(settings: store))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel, settings: settings, speechManager: viewModel.speechManager)
                .environment(\.layoutDirection, .rightToLeft)
                .task {
                    await viewModel.handleAppLaunchIfNeeded()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        Task { @MainActor in
                            await viewModel.handleAppLaunchIfNeeded()
                        }
                    case .background:
                        // Immediately stop microphone, AI requests, and audio when Power button locks the screen
                        viewModel.stopEverythingAndReset(status: "تم الإيقاف والرجوع للوضع الطبيعي.")
                    case .inactive:
                        break
                    @unknown default:
                        break
                    }
                }
        }
    }
}
