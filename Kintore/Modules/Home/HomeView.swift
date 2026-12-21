// File: Modules/Home/HomeView.swift
// ホーム: 種目ごとの最大値を記録し、今日の結果と成長の予告を見せる

import SwiftUI
import SwiftData
import StoreKit

private struct CompletedSessionItem: Identifiable {
    let id: UUID
}

private struct SessionFlowRequest: Identifiable {
    let id = UUID()
    let draft: WorkoutSessionDraft
}

struct HomeView: View {
    @AppStorage(AppTheme.weightUnitStorageKey) private var weightUnit: String = "kg"
    @Environment(\.modelContext) private var modelContext
    @Environment(\.requestReview) private var requestReview
    @Bindable private var premium = PremiumService.shared
    @ObservedObject private var adConsent = AdConsentManager.shared
    @State private var viewModel: HomeViewModel?
    @State private var completedSession: CompletedSessionItem?
    @State private var sessionFlowRequest: SessionFlowRequest?
    @State private var simpleSaveError: String?
    @State private var showHomeMenuEditor = false
    @State private var showDiscardIncompleteConfirm = false
    @State private var isSavingSimpleRecord = false
    @State private var pendingInterstitialAfterSummary = false

    private var horizontalPadding: CGFloat { AppTheme.screenHorizontalPadding }

    var body: some View {
        Group {
            if let vm = viewModel {
                mainContent(vm: vm)
            } else {
                ProgressView(String(localized: "home_loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .appTabRootChrome()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(String(localized: "app_display_name"))
                    .font(AppTheme.headlineFont)
                    .foregroundStyle(AppTheme.primaryText)
                    .dynamicTypeNavigationPrincipal()
            }
        }
        .sheet(item: $completedSession, onDismiss: {
            presentPendingInterstitialIfNeeded()
        }) { item in
            WorkoutCompleteSummaryView(sessionId: item.id) {
                completedSession = nil
            }
            .environment(\.modelContext, modelContext)
            .standardSheetChrome()
        }
        .sheet(isPresented: $showHomeMenuEditor) {
            if let vm = viewModel {
                HomeMenuEditSheet(viewModel: vm) {
                    showHomeMenuEditor = false
                    viewModel?.loadRecentSessions()
                }
                .environment(\.modelContext, modelContext)
                .standardSheetChrome()
            }
        }
        .fullScreenCover(item: $sessionFlowRequest) { request in
            WorkoutSessionFlowView(
                draft: request.draft,
                onDismiss: {
                    sessionFlowRequest = nil
                    viewModel?.loadRecentSessions()
                    WidgetDataStore.updateFrom(modelContext: modelContext)
                },
                onSaveSuccess: { savedId, presentInterstitial in
                    sessionFlowRequest = nil
                    viewModel?.loadRecentSessions()
                    WidgetDataStore.updateFrom(modelContext: modelContext)
                    if presentInterstitial {
                        WorkoutFinishInterstitialPresenter.shared.recordSuccessfulSave()
                    }
                    pendingInterstitialAfterSummary = presentInterstitial
                    completedSession = CompletedSessionItem(id: savedId)
                }
            )
            .environment(\.modelContext, modelContext)
        }
        .alert(String(localized: "home_incomplete_discard_title"), isPresented: $showDiscardIncompleteConfirm) {
            Button(String(localized: "common_cancel"), role: .cancel) {}
            Button(String(localized: "home_incomplete_discard_confirm"), role: .destructive) {
                viewModel?.discardIncompleteSession()
            }
        } message: {
            Text(String(localized: "home_incomplete_discard_message"))
        }
        .onAppear {
            createViewModelAndLoadIfNeeded()
            WidgetDataStore.updateFrom(modelContext: modelContext)
        }
        .safeAreaInset(edge: .bottom) {
            if let vm = viewModel {
                bottomRecordBar(vm: vm)
            }
        }
    }

    @ViewBuilder
    private func mainContent(vm: HomeViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionBlockSpacing) {
                if let error = vm.errorMessage {
                    errorBanner(message: error) {
                        vm.loadRecentSessions()
                    }
                    .padding(.horizontal, horizontalPadding)
                }

                if vm.incompleteSession != nil {
                    incompleteSessionBanner
                        .padding(.horizontal, horizontalPadding)
                }

                // 1. 今日の最大値入力（本丸）
                HomeTodayTrainingSection(viewModel: vm, onEditMenu: {
                    showHomeMenuEditor = true
                })
                .padding(.horizontal, horizontalPadding)

                // 2. 今日の結果（種目ごとの最大値）
                HomeTodayMaxResultsSection(
                    records: vm.todayMaxRecords,
                    weightUnit: weightUnit
                )
                .padding(.horizontal, horizontalPadding)

                // 3. 成長の予告 → 統計タブ
                HomeGrowthTeaserCard(weeklyPRCount: vm.weeklyPRs.count)
                    .padding(.horizontal, horizontalPadding)

                if (!PremiumService.isPremiumPurchaseOffered || !premium.isPremium),
                   adConsent.canShowAds {
                    HomeNativeAdCard()
                        .padding(.horizontal, horizontalPadding)
                        .padding(.top, AppTheme.spacingSM)
                }
            }
            .padding(.top, AppTheme.screenEdgeTopPadding)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding + 96)
        }
    }

    @ViewBuilder
    private func bottomRecordBar(vm: HomeViewModel) -> some View {
        let readyCount = vm.exercisesReadyForSimpleCommit().count
        VStack(alignment: .leading, spacing: AppTheme.spacingXS) {
            if let simpleSaveError {
                HStack(spacing: AppTheme.spacingXS) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(simpleSaveError)
                }
                .font(AppTheme.captionTypographyFont)
                .foregroundStyle(AppTheme.destructive)
            }

            if readyCount > 0 {
                Text(String(format: String(localized: "home_ready_count_format"), readyCount))
                    .font(AppTheme.bodySecondaryFont.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
            }

            PrimaryButton(
                title: String(localized: "home_simple_record_cta"),
                action: { commitTodaySimpleRecord() },
                isDisabled: readyCount == 0 || isSavingSimpleRecord
            )
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, AppTheme.spacingMD)
        .padding(.bottom, AppTheme.spacingSM)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppTheme.cardBorder)
                .frame(height: AppTheme.cardStrokeWidth)
        }
    }

    private func errorBanner(message: String, retry: @escaping () -> Void) -> some View {
        HStack(spacing: AppTheme.spacingSM) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(AppTheme.destructive)
            Text(message)
                .font(AppTheme.captionTypographyFont)
                .foregroundStyle(AppTheme.destructive)
            Spacer()
            Button(action: retry) {
                Text(String(localized: "common_retry"))
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.accent)
            }
        }
        .padding(AppTheme.spacingMD)
        .background(AppTheme.destructive.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
    }

    private var incompleteSessionBanner: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
            HStack(alignment: .top, spacing: AppTheme.spacingSM) {
                Image(systemName: "arrow.clockwise.circle.fill")
                    .foregroundStyle(AppTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "home_incomplete_banner_title"))
                        .font(AppTheme.bodyTypographyFont.weight(.semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text(String(localized: "home_incomplete_banner_message"))
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: AppTheme.spacingSM) {
                Button {
                    resumeIncompleteSession()
                } label: {
                    Text(String(localized: "home_incomplete_resume"))
                        .font(AppTheme.captionTypographyFont.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(.white)
                        .background(AppTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                Button {
                    showDiscardIncompleteConfirm = true
                } label: {
                    Text(String(localized: "home_incomplete_discard"))
                        .font(AppTheme.captionTypographyFont.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(AppTheme.destructive)
                        .background(AppTheme.destructive.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(AppTheme.spacingMD)
        .background(AppTheme.accentSoft.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
        )
        .accessibilityElement(children: .contain)
    }

    private func resumeIncompleteSession() {
        viewModel?.loadRecentSessions()
        guard let incomplete = viewModel?.incompleteSession,
              let draft = WorkoutSessionDraft(resuming: incomplete) else {
            return
        }
        sessionFlowRequest = SessionFlowRequest(draft: draft)
    }

    private func createViewModelAndLoadIfNeeded() {
        if viewModel == nil {
            let vm = HomeViewModel(
                workoutRepository: WorkoutRepository(modelContext: modelContext),
                modelContext: modelContext
            )
            viewModel = vm
            vm.loadRecentSessions()
        } else {
            viewModel?.loadRecentSessions()
        }
    }

    @MainActor
    private func commitTodaySimpleRecord() {
        guard SimpleRecordSaveGate.tryBegin(&isSavingSimpleRecord) else { return }
        guard let vm = viewModel else {
            isSavingSimpleRecord = false
            return
        }
        let list = vm.exercisesReadyForSimpleCommit()
        guard !list.isEmpty else {
            isSavingSimpleRecord = false
            return
        }
        simpleSaveError = nil
        saveTodaySimpleRecord(list: list, viewModel: vm)
        isSavingSimpleRecord = false
    }

    @MainActor
    private func saveTodaySimpleRecord(list: [Exercise], viewModel vm: HomeViewModel) {
        do {
            let saveContext = ModelContext(modelContext.container)
            let session = try SimpleWorkoutSave.commit(
                exercises: list,
                metricTextById: vm.metricDraftByExerciseId,
                displayWeightUnit: weightUnit,
                modelContext: saveContext
            )
            guard session.endedAt != nil else {
                throw NSError(
                    domain: "HomeView",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "simple_record_error_save_failed")]
                )
            }
            let sessionId = session.id
            let startedAt = session.startedAt
            let endedAt = session.endedAt ?? Date()
            AnalyticsEventService.log(.sessionCompleted(sessionId: sessionId))
            vm.clearTodaySelectionAfterCommit()
            vm.loadRecentSessions()
            WidgetDataStore.updateFrom(modelContext: modelContext)
            HapticHelper.success()
            WorkoutFinishInterstitialPolicy.recordIfPersisted(session.endedAt != nil)
            pendingInterstitialAfterSummary = true
            Task { @MainActor in
                if HealthKitSettings.saveWorkoutsEnabled && HealthKitWorkoutService.isHealthDataAvailable {
                    await HealthKitWorkoutService.shared.saveWorkoutIfEnabled(start: startedAt, end: endedAt)
                }
                RetentionNotificationService.scheduleReengagementIfNeeded()
                requestReviewIfTenthSession()
                completedSession = CompletedSessionItem(id: sessionId)
            }
        } catch {
            pendingInterstitialAfterSummary = false
            simpleSaveError = error.localizedDescription
            vm.loadRecentSessions()
            HapticHelper.light()
        }
    }

    private func presentPendingInterstitialIfNeeded() {
        guard pendingInterstitialAfterSummary else { return }
        pendingInterstitialAfterSummary = false
        WorkoutFinishInterstitialPresenter.shared.presentAfterSuccessfulSaveIfNeeded()
    }

    private func requestReviewIfTenthSession() {
        let key = "kintore.requestedReviewAt10"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let count = (try? WorkoutRepository(modelContext: modelContext).countCompletedSessions()) ?? 0
        guard count == 10 else { return }
        UserDefaults.standard.set(true, forKey: key)
        requestReview()
    }
}

// MARK: - 今日の結果

private struct HomeTodayMaxResultsSection: View {
    let records: [HomeTodayMaxRecord]
    let weightUnit: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
            Text(String(localized: "home_today_results_title"))
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppTheme.primaryText)
                .accessibilityAddTraits(.isHeader)

            if records.isEmpty {
                Text(String(localized: "home_today_results_empty"))
                    .font(AppTheme.bodySecondaryFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.vertical, AppTheme.spacingSM)
            } else {
                VStack(spacing: AppTheme.spacingSM) {
                    ForEach(records) { record in
                        NavigationLink(value: ExerciseNavTarget(id: record.exerciseId, name: record.exerciseName)) {
                            resultRow(record)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func resultRow(_ record: HomeTodayMaxRecord) -> some View {
        HStack(spacing: AppTheme.spacingSM) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exerciseName)
                    .font(AppTheme.bodyTypographyFont.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                Text(metricText(for: record))
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            Spacer(minLength: 0)
            if record.isPersonalBest {
                Text(String(localized: "home_today_results_pr_badge"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.accent)
                    .clipShape(Capsule())
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.tertiaryText)
        }
        .padding(AppTheme.spacingMD)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
        )
    }

    private func metricText(for record: HomeTodayMaxRecord) -> String {
        switch record.kind {
        case .time:
            let minutes = max(1, Int(round(Double(record.durationSeconds ?? 0) / 60.0)))
            return String(format: String(localized: "home_today_results_time_format"), minutes)
        case .strength, .weightedBodyweight, .cardio:
            let kg = record.maxWeightKg ?? 0
            let display = weightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
            return String(
                format: String(localized: "home_today_results_max_format"),
                AppFormatters.formatWeightNumber(display),
                weightUnit
            )
        }
    }
}

// MARK: - 成長の予告

private struct HomeGrowthTeaserCard: View {
    let weeklyPRCount: Int

    var body: some View {
        Button {
            UserDefaults.standard.set(2, forKey: AppDeepLinkHandler.mainTabIndexStorageKey)
        } label: {
            HStack(spacing: AppTheme.spacingMD) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 36, height: 36)
                    .background(AppTheme.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "home_growth_teaser_title"))
                        .font(AppTheme.bodyTypographyFont.weight(.semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text(teaserSubtitle)
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.tertiaryText)
            }
            .padding(AppTheme.spacingMD)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                    .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "home_growth_teaser_a11y"))
        .accessibilityHint(String(localized: "tab_statistics_a11y_hint"))
    }

    private var teaserSubtitle: String {
        if weeklyPRCount > 0 {
            return String(format: String(localized: "home_growth_teaser_pr_format"), weeklyPRCount)
        }
        return String(localized: "home_growth_teaser_empty")
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
    .modelContainer(for: [
        WorkoutSession.self, WorkoutExercise.self, WorkoutSet.self,
        Exercise.self, PersonalRecord.self, UserPreference.self
    ], inMemory: true)
}
