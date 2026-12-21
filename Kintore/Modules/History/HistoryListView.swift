// File: Modules/History/HistoryListView.swift
// 履歴: 日×種目最大値の閲覧（セッション詳細は補助）

import SwiftUI
import SwiftData

struct HistoryListView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppTheme.weightUnitStorageKey) private var weightUnit: String = "kg"
    @State private var viewModel: HistoryListViewModel?
    @State private var selectedDate: Date = Date()
    @State private var selectedBodyPart: String = ""
    @State private var selectedDayGroup: HistoryDayMaxGroup?
    @State private var editTarget: HistoryMaxEditTarget?
    @State private var deleteTarget: HistoryMaxEditTarget?
    @State private var historyActionError: String?
    @State private var calendarReloadToken = 0

    var body: some View {
        Group {
            if let vm = viewModel {
                historyContent(vm: vm)
            } else {
                ProgressView(String(localized: "home_loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(String(localized: "nav_history_title"))
        .navigationBarTitleDisplayMode(.inline)
        .appTabRootChrome()
        .onAppear {
            createViewModelAndLoadIfNeeded()
            calendarReloadToken += 1
        }
        .sheet(item: $editTarget) { target in
            HistoryMaxEditSheet(
                target: target,
                weightUnit: weightUnit,
                onCancel: { editTarget = nil },
                onSave: { text in
                    saveHistoryEdit(target: target, text: text)
                }
            )
            .presentationDetents([.medium])
            .standardSheetChrome()
        }
        .alert(String(localized: "history_delete_confirm_title"), isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button(String(localized: "common_cancel"), role: .cancel) { deleteTarget = nil }
            Button(String(localized: "history_delete_confirm_action"), role: .destructive) {
                if let deleteTarget {
                    deleteHistoryRecord(deleteTarget)
                }
            }
        } message: {
            Text(String(localized: "history_delete_confirm_message"))
        }
        .alert(String(localized: "history_action_failed_title"), isPresented: Binding(
            get: { historyActionError != nil },
            set: { if !$0 { historyActionError = nil } }
        )) {
            Button(String(localized: "common_ok"), role: .cancel) { historyActionError = nil }
        } message: {
            Text(historyActionError ?? "")
        }
    }

    @ViewBuilder
    private func historyContent(vm: HistoryListViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionBlockSpacing) {
                bodyPartFilterRow(vm: vm)
                    .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)

                CalendarView(
                    onDaySelected: {
                        selectedDate = $0
                        refreshSelectedDay(vm: vm)
                    },
                    selectedBodyPart: selectedBodyPart,
                    selectedDate: selectedDate,
                    reloadToken: calendarReloadToken,
                    horizontalInset: AppTheme.screenHorizontalPaddingCompact
                )

                selectedDaySection(vm: vm)
                    .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)

                timelineSection(vm: vm)
                    .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
            }
            .padding(.top, AppTheme.screenEdgeTopPadding)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding)
        }
    }

    // MARK: - Filter

    private var calendarBodyParts: [String] {
        var parts = [""]
        let tags = Set(
            (viewModel?.sessions ?? []).flatMap { session in
                session.workoutExercises.compactMap { we -> String? in
                    let part = we.exercise?.bodyPartTag.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return part.isEmpty ? nil : part
                }
            }
        )
        parts.append(contentsOf: tags.sorted { $0.localizedCompare($1) == .orderedAscending })
        return parts
    }

    @ViewBuilder
    private func bodyPartFilterRow(vm: HistoryListViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.spacingSM) {
                ForEach(calendarBodyParts, id: \.self) { bodyPart in
                    let label = bodyPart.isEmpty ? String(localized: "history_filter_all") : bodyPart
                    let isActive = selectedBodyPart == bodyPart
                    Button {
                        selectedBodyPart = bodyPart
                        refreshSelectedDay(vm: vm)
                    } label: {
                        Text(label)
                            .font(.subheadline.weight(isActive ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isActive ? AppTheme.accent : AppTheme.memoInputCellFill)
                            .foregroundStyle(isActive ? .white : AppTheme.primaryText)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Selected day (primary)

    @ViewBuilder
    private func selectedDaySection(vm: HistoryListViewModel) -> some View {
        let group = selectedDayGroup ?? vm.maxGroup(on: selectedDate, bodyPart: selectedBodyPart.isEmpty ? nil : selectedBodyPart)
        VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
            SectionHeaderView(title: String(localized: "history_day_max_section"))
            Text(AppFormatters.formatDateWithWeekday(selectedDate))
                .font(AppTheme.bodySemiboldFont)
                .foregroundStyle(AppTheme.primaryText)

            if group.records.isEmpty {
                Text(String(localized: "history_day_max_empty"))
                    .font(AppTheme.bodySecondaryFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.vertical, AppTheme.spacingMD)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: AppTheme.spacingSM) {
                    ForEach(group.records) { row in
                        historyMaxRow(row, day: selectedDate)
                    }
                }
                if !group.sessionIds.isEmpty {
                    sessionAuxiliaryLinks(sessionIds: group.sessionIds)
                }
            }
        }
    }

    // MARK: - Timeline

    @ViewBuilder
    private func timelineSection(vm: HistoryListViewModel) -> some View {
        let groups = vm.timelineDayGroups(bodyPart: selectedBodyPart.isEmpty ? nil : selectedBodyPart)
        VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
            SectionHeaderView(title: String(localized: "history_timeline_max_title"))
            if groups.isEmpty && !vm.isLoading && !vm.isLoadingMore {
                Text(String(localized: "history_empty_all"))
                    .font(AppTheme.bodySecondaryFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.vertical, AppTheme.spacingMD)
                    .onAppear { fillTimelineForFilterIfNeeded(vm: vm) }
            } else {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                        Text(AppFormatters.formatDateWithWeekday(group.dayStart))
                            .font(AppTheme.subheadlineFont.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.top, index == 0 ? 0 : AppTheme.spacingSM)

                        VStack(spacing: AppTheme.spacingSM) {
                            ForEach(group.records) { row in
                                historyMaxRow(row, day: group.dayStart)
                            }
                        }

                        if !group.sessionIds.isEmpty {
                            sessionAuxiliaryLinks(sessionIds: group.sessionIds)
                        }
                    }
                    .onAppear {
                        if index == groups.count - 1 {
                            vm.loadMore()
                        }
                    }
                }
                if vm.isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppTheme.spacingMD)
                }
            }
        }
        .onChange(of: selectedBodyPart) { _, _ in
            fillTimelineForFilterIfNeeded(vm: vm)
        }
        .onChange(of: vm.isLoadingMore) { _, loading in
            if !loading { fillTimelineForFilterIfNeeded(vm: vm) }
        }
    }

    private func fillTimelineForFilterIfNeeded(vm: HistoryListViewModel) {
        guard !selectedBodyPart.isEmpty else { return }
        let groups = vm.timelineDayGroups(bodyPart: selectedBodyPart)
        guard groups.isEmpty, vm.hasMore, !vm.isLoadingMore else { return }
        vm.loadMore()
    }

    // MARK: - Rows

    private func historyMaxRow(_ row: HistoryExerciseMaxRow, day: Date) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingXS) {
            NavigationLink(value: ExerciseNavTarget(id: row.exerciseId, name: row.exerciseName)) {
                maxRowCard(row)
            }
            .buttonStyle(.plain)
            if row.canEdit {
                HStack(spacing: AppTheme.spacingSM) {
                    Button(String(localized: "history_edit_action")) {
                        editTarget = HistoryMaxEditTarget(day: day, row: row)
                    }
                    .font(AppTheme.captionTypographyFont.weight(.semibold))
                    Button(String(localized: "history_delete_action"), role: .destructive) {
                        deleteTarget = HistoryMaxEditTarget(day: day, row: row)
                    }
                    .font(AppTheme.captionTypographyFont.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            } else {
                Text(String(localized: "history_readonly_hint"))
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func saveHistoryEdit(target: HistoryMaxEditTarget, text: String) {
        do {
            let saveContext = ModelContext(modelContext.container)
            try HistoryMaxRecordEditor.update(
                day: target.day,
                exerciseId: target.row.exerciseId,
                metricText: text,
                displayWeightUnit: weightUnit,
                modelContext: saveContext
            )
            editTarget = nil
            reloadHistory()
            WidgetDataStore.updateFrom(modelContext: modelContext)
        } catch {
            historyActionError = error.localizedDescription
            reloadHistory()
        }
    }

    private func deleteHistoryRecord(_ target: HistoryMaxEditTarget) {
        do {
            let saveContext = ModelContext(modelContext.container)
            try HistoryMaxRecordEditor.delete(
                day: target.day,
                exerciseId: target.row.exerciseId,
                modelContext: saveContext
            )
            deleteTarget = nil
            reloadHistory()
            WidgetDataStore.updateFrom(modelContext: modelContext)
        } catch {
            deleteTarget = nil
            historyActionError = error.localizedDescription
            reloadHistory()
        }
    }

    private func reloadHistory() {
        viewModel?.load()
        if let viewModel {
            refreshSelectedDay(vm: viewModel)
        }
        calendarReloadToken += 1
    }

    private func maxRowCard(_ row: HistoryExerciseMaxRow) -> some View {
        HStack(spacing: AppTheme.spacingSM) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.exerciseName)
                    .font(AppTheme.bodyTypographyFont.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                HStack(spacing: AppTheme.spacingXS) {
                    if !row.bodyPart.isEmpty {
                        Text(row.bodyPart)
                            .font(AppTheme.captionTypographyFont)
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    Text(metricText(for: row))
                        .font(AppTheme.captionTypographyFont.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                }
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

    private func metricText(for row: HistoryExerciseMaxRow) -> String {
        switch row.kind {
        case .time:
            let minutes = max(1, Int(round(Double(row.durationSeconds ?? 0) / 60.0)))
            return String(format: String(localized: "history_max_time_format"), minutes)
        case .strength, .weightedBodyweight, .cardio:
            let kg = row.maxWeightKg ?? 0
            let display = weightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
            return String(
                format: String(localized: "history_max_weight_format"),
                AppFormatters.formatWeightNumber(display),
                weightUnit
            )
        }
    }

    @ViewBuilder
    private func sessionAuxiliaryLinks(sessionIds: [UUID]) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingXS) {
            ForEach(Array(sessionIds.enumerated()), id: \.element) { index, sessionId in
                NavigationLink(value: sessionId) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.caption)
                        Text(
                            sessionIds.count == 1
                                ? String(localized: "history_session_detail_link")
                                : String(format: String(localized: "history_session_detail_link_n"), index + 1)
                        )
                        .font(AppTheme.captionTypographyFont.weight(.medium))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(AppTheme.secondaryText)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 4)
    }

    // MARK: - Load

    private func createViewModelAndLoadIfNeeded() {
        if viewModel == nil {
            let vm = HistoryListViewModel(
                workoutRepository: WorkoutRepository(modelContext: modelContext)
            )
            viewModel = vm
            vm.load()
            refreshSelectedDay(vm: vm)
        } else {
            viewModel?.load()
            if let viewModel {
                refreshSelectedDay(vm: viewModel)
            }
        }
    }

    private func refreshSelectedDay(vm: HistoryListViewModel) {
        selectedDayGroup = vm.maxGroup(
            on: selectedDate,
            bodyPart: selectedBodyPart.isEmpty ? nil : selectedBodyPart
        )
    }
}

private struct HistoryMaxEditTarget: Identifiable {
    let id = UUID()
    let day: Date
    let row: HistoryExerciseMaxRow
}

private struct HistoryMaxEditSheet: View {
    let target: HistoryMaxEditTarget
    let weightUnit: String
    let onCancel: () -> Void
    let onSave: (String) -> Void
    @State private var text: String
    @State private var errorMessage: String?

    init(target: HistoryMaxEditTarget, weightUnit: String, onCancel: @escaping () -> Void, onSave: @escaping (String) -> Void) {
        self.target = target
        self.weightUnit = weightUnit
        self.onCancel = onCancel
        self.onSave = onSave
        let initial: String
        if target.row.kind == .time {
            initial = "\(max(1, Int(round(Double(target.row.durationSeconds ?? 0) / 60.0))))"
        } else {
            let kg = target.row.maxWeightKg ?? 0
            let display = weightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
            initial = AppFormatters.formatWeightNumber(display)
        }
        _text = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AppTheme.spacingMD) {
                Text(target.row.exerciseName)
                    .font(AppTheme.bodySemiboldFont)
                TextField(
                    target.row.kind == .time ? String(localized: "history_edit_time_placeholder") : String(localized: "home_today_training_weight_placeholder"),
                    text: $text
                )
                .keyboardType(target.row.kind == .time ? .numberPad : .decimalPad)
                .multilineTextAlignment(.center)
                .font(.title.weight(.bold).monospacedDigit())
                if let errorMessage {
                    Text(errorMessage)
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.destructive)
                }
                Spacer()
            }
            .padding()
            .navigationTitle(String(localized: "history_edit_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common_cancel"), action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "common_save")) {
                        switch MetricInputValidator.parse(text, kind: target.row.kind, displayWeightUnit: weightUnit) {
                        case .success:
                            onSave(text)
                        case .failure(let failure):
                            errorMessage = MetricInputValidator.errorMessage(for: failure, kind: target.row.kind)
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        HistoryListView()
    }
    .modelContainer(for: [WorkoutSession.self, WorkoutExercise.self, WorkoutSet.self, Exercise.self], inMemory: true)
}
