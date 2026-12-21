// File: App/AppRootView.swift
// テーマ（常にダーク/ライト/システム）を適用。T4-5

import SwiftUI
import SwiftData

private let onboardingCompletedKey = "kintore.onboardingCompleted"

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.appThemeStorageKey) private var appTheme: String = "system"
    @AppStorage(onboardingCompletedKey) private var onboardingCompleted: Bool = false
    @State private var showModelStoreInMemoryAlert = false
    /// 同一プロセス内でインメモリアラートを繰り返さない（onAppear が複数回でも1回のみ）
    @State private var didPresentModelStoreInMemoryThisSession = false

    var body: some View {
        Group {
            if onboardingCompleted {
                MainTabView()
            } else {
                OnboardingView(
                    onComplete: {
                        AnalyticsEventService.log(.onboardingCompleted)
                        onboardingCompleted = true
                    },
                    onStartRecording: {
                        AnalyticsEventService.log(.onboardingCompleted)
                        onboardingCompleted = true
                    }
                )
            }
        }
        .animation(AppTheme.animationTabTransition(reduceMotion: reduceMotion), value: onboardingCompleted)
        .preferredColorScheme(colorSchemeFrom(appTheme))
        .task {
            await AdConsentManager.shared.gatherConsentIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await AdConsentManager.shared.gatherConsentIfNeeded() }
        }
        .onAppear {
            if onboardingCompleted { syncThemeFromPreference() }
            if AppModelBootstrap.usedInMemoryStoreDueToLoadFailure,
               !didPresentModelStoreInMemoryThisSession {
                showModelStoreInMemoryAlert = true
                didPresentModelStoreInMemoryThisSession = true
            }
        }
        .alert(String(localized: "model_store_inmemory_title"), isPresented: $showModelStoreInMemoryAlert) {
            Button(String(localized: "common_ok"), role: .cancel) {}
        } message: {
            Text(String(localized: "model_store_inmemory_message"))
        }
    }

    private func colorSchemeFrom(_ raw: String) -> ColorScheme? {
        switch raw {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    private func syncThemeFromPreference() {
        guard let pref = try? SettingsRepository(modelContext: modelContext).fetchUserPreference() else { return }
        if appTheme != pref.theme {
            appTheme = pref.theme
        }
    }
}

#Preview {
    AppRootView()
        .modelContainer(for: [WorkoutSession.self, Exercise.self], inMemory: true)
}
