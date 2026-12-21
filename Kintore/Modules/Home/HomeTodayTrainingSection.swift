// File: Modules/Home/HomeTodayTrainingSection.swift
// 本日のトレーニング選択：全メニュー表示＋最大荷重の1行入力

import SwiftUI

private struct HomeWeightSheetTarget: Identifiable {
    let id = UUID()
    let exerciseId: UUID
    let exerciseName: String
    let exerciseKind: ExerciseKind
    let wasPreviouslySelected: Bool
}

struct HomeTodayTrainingSection: View {
    @AppStorage(AppTheme.weightUnitStorageKey) private var weightUnit: String = "kg"
    @Bindable var viewModel: HomeViewModel
    @State private var weightSheetTarget: HomeWeightSheetTarget?
    var onEditMenu: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "home_today_training_select_title"))
                    .font(.headline.weight(.semibold))
                Spacer(minLength: 8)
                Button {
                    onEditMenu()
                } label: {
                    Text("編集")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppTheme.accentSoft)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "home_user_menu_add_a11y"))
            }

            if viewModel.todayTrainingGroups.isEmpty {
                Button {
                    onEditMenu()
                } label: {
                    Text(String(localized: "home_user_menu_empty"))
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                    categorySelector
                    if let group = viewModel.selectedTodayBodyPartGroup {
                        bodyPartBlock(group: group)
                    }
                }
            }
        }
        .padding(AppTheme.spacingMD)
        .background(AppTheme.memoRecordSurface)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
        )
        .shadow(color: .black.opacity(AppTheme.subtlePanelShadowOpacity), radius: AppTheme.subtlePanelShadowRadius, x: 0, y: AppTheme.subtlePanelShadowY)
        .sheet(item: $weightSheetTarget) { target in
            HomeMaxWeightInputSheet(
                exerciseName: target.exerciseName,
                exerciseKind: target.exerciseKind,
                initialValue: viewModel.metricDraftByExerciseId[target.exerciseId]
                    ?? viewModel.todaySavedMetricText(exerciseId: target.exerciseId, kind: target.exerciseKind, displayWeightUnit: weightUnit)
                    ?? "",
                history: viewModel.maxHistoryForSheet(exerciseId: target.exerciseId, kind: target.exerciseKind),
                onCancel: { currentText in
                    let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !target.wasPreviouslySelected, trimmed.isEmpty {
                        viewModel.setTodayExerciseSelected(target.exerciseId, selected: false)
                    }
                },
                onSave: { value in
                    if let error = viewModel.metricValidationError(
                        exerciseId: target.exerciseId,
                        text: value,
                        kind: target.exerciseKind,
                        displayWeightUnit: weightUnit
                    ) {
                        return error
                    }
                    viewModel.applyTodayMetricFromSheet(exerciseId: target.exerciseId, text: value, kind: target.exerciseKind)
                    return nil
                }
            )
            .presentationDetents([.height(440), .medium])
            .standardSheetChrome()
        }
    }

    private var categorySelector: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingXS) {
            Text("カテゴリ")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.spacingXS) {
                    ForEach(viewModel.todayTrainingGroups) { group in
                        categoryChip(group: group)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func categoryChip(group: HomeTodayBodyPartGroup) -> some View {
        let selected = group.bodyPartKey == viewModel.selectedTodayBodyPartKey
        return Button {
            viewModel.selectTodayBodyPart(group.bodyPartKey)
        } label: {
            Text(group.displayTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? .white : AppTheme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? AppTheme.accent : AppTheme.memoInputCellFill)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(selected ? AppTheme.accent.opacity(0.4) : AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.displayTitle)
        .accessibilityHint("このカテゴリの種目を表示")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func bodyPartBlock(group: HomeTodayBodyPartGroup) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
            Text(group.displayTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .textCase(.none)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: AppTheme.spacingSM), GridItem(.flexible(), spacing: AppTheme.spacingSM)],
                spacing: AppTheme.spacingSM
            ) {
                ForEach(group.exercises, id: \.id) { ex in
                    exerciseCard(exercise: ex)
                }
            }
        }
    }

    private func exerciseCard(exercise ex: Exercise) -> some View {
        let selected = viewModel.selectedTodayExerciseIds.contains(ex.id)
        let kind = ExerciseKind(stored: ex.exerciseKind)
        let draft = (viewModel.metricDraftByExerciseId[ex.id] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let savedToday = viewModel.todaySavedMetricText(exerciseId: ex.id, kind: kind, displayWeightUnit: weightUnit)
        let displayValue = !draft.isEmpty ? draft : savedToday
        let hasWeight = displayValue != nil
        let unitText = kind == .time ? "分" : weightUnit
        let stateText: String = {
            if !draft.isEmpty { return kind == .time ? "記録済み" : "MAX" }
            if savedToday != nil { return String(localized: "home_today_card_saved_badge") }
            return String(localized: "home_today_card_empty_badge")
        }()
        let previousHint: String? = {
            guard kind == .strength || kind == .weightedBodyweight,
                  let kg = viewModel.bestPastWeightKg(exerciseId: ex.id, kind: kind) else { return nil }
            let display = weightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
            return String(
                format: String(localized: "home_today_card_previous_max_format"),
                AppFormatters.formatWeightNumber(display),
                weightUnit
            )
        }()
        return Button {
            weightSheetTarget = HomeWeightSheetTarget(
                exerciseId: ex.id,
                exerciseName: ex.name,
                exerciseKind: kind,
                wasPreviouslySelected: selected
            )
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: AppTheme.spacingXS) {
                    Spacer(minLength: 0)
                    Text(stateText)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(hasWeight ? .white : AppTheme.tertiaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(hasWeight ? AppTheme.accent : AppTheme.memoInputCellFill)
                        .clipShape(Capsule())
                }
                Text(ex.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let displayValue {
                    Text(draft.isEmpty
                         ? String(format: String(localized: "home_today_card_today_format"), displayValue, unitText)
                         : "\(displayValue)\(unitText)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(1)
                } else if let previousHint {
                    Text(previousHint)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(AppTheme.spacingSM)
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
            .background(selected ? AppTheme.accentSoft : AppTheme.memoInputCellFill)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.buttonCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.buttonCornerRadius, style: .continuous)
                    .stroke(selected ? AppTheme.accent.opacity(0.42) : AppTheme.cardBorder, lineWidth: selected ? 1.2 : AppTheme.cardStrokeWidth)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ex.name) \(String(localized: "home_max_record_button"))")
        .accessibilityHint(String(localized: "home_today_weight_sheet_a11y_hint"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct HomeMenuEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: HomeViewModel
    let onDismiss: () -> Void
    @State private var draftNameByBodyPart: [String: String] = [:]
    @State private var addErrorMessage: String?
    @FocusState private var focusedBodyPartKey: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionBlockSpacing) {
                    ForEach(viewModel.homeMenuEditGroups) { group in
                        bodyPartEditBlock(group)
                    }
                }
                .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
                .padding(.top, AppTheme.screenEdgeTopPadding)
                .padding(.bottom, AppTheme.screenEdgeBottomPadding)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppTheme.appBackground)
            .navigationTitle("メニュー編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") {
                        onDismiss()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完了") { focusedBodyPartKey = nil }
                }
            }
            .alert(
                String(localized: "home_menu_add_failed_title"),
                isPresented: Binding(
                    get: { addErrorMessage != nil },
                    set: { if !$0 { addErrorMessage = nil } }
                )
            ) {
                Button(String(localized: "common_ok"), role: .cancel) { addErrorMessage = nil }
            } message: {
                Text(addErrorMessage ?? "")
            }
        }
    }

    private func bodyPartEditBlock(_ group: HomeTodayBodyPartGroup) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                Text(group.displayTitle)
                    .font(AppTheme.bodySemiboldFont)
                    .foregroundStyle(AppTheme.primaryText)

                if group.exercises.isEmpty {
                    Text(String(localized: "home_menu_edit_empty_group"))
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 0) {
                        ForEach(group.exercises, id: \.id) { exercise in
                            menuEditRow(exercise)
                            if exercise.id != group.exercises.last?.id {
                                MemoFlowHairlineDivider()
                            }
                        }
                    }
                    .background(AppTheme.memoInputCellFill)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                }

                addMenuRow(for: group)
            }
        }
    }

    private func menuEditRow(_ exercise: Exercise) -> some View {
        let isHidden = viewModel.hiddenHomeExerciseIds.contains(exercise.id)
        return HStack(spacing: AppTheme.spacingSM) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(AppTheme.bodySemiboldFont)
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                if isHidden {
                    Text("ホーム非表示")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            Spacer()
            Button {
                if isHidden {
                    viewModel.unhideExerciseOnHome(exercise.id)
                } else {
                    viewModel.hideExerciseFromHome(exercise.id)
                }
            } label: {
                Text(isHidden ? "戻す" : "消去")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isHidden ? AppTheme.accent : AppTheme.destructive)
                    .padding(.horizontal, AppTheme.spacingSM)
                    .padding(.vertical, 6)
                    .background((isHidden ? AppTheme.accentSoft : AppTheme.destructive.opacity(0.08)))
                    .clipShape(Capsule())
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, AppTheme.spacingSM)
        .frame(minHeight: 46)
    }

    private func addMenuRow(for group: HomeTodayBodyPartGroup) -> some View {
        HStack(spacing: AppTheme.spacingSM) {
            TextField("メニュー名を追加", text: draftBinding(for: group.bodyPartKey))
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($focusedBodyPartKey, equals: group.bodyPartKey)
                .onSubmit { addMenu(for: group) }
                .font(AppTheme.bodyTypographyFont)
                .padding(.horizontal, AppTheme.spacingSM)
                .frame(minHeight: 40)
                .background(AppTheme.inputFill)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))

            Button {
                addMenu(for: group)
            } label: {
                Text("追加")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, AppTheme.spacingSM)
                    .frame(minHeight: 40)
                    .background(canAddMenu(for: group) ? AppTheme.accent : AppTheme.tertiaryText)
                    .clipShape(Capsule())
            }
            .buttonStyle(.borderless)
            .disabled(!canAddMenu(for: group))
        }
    }

    private func draftBinding(for key: String) -> Binding<String> {
        Binding(
            get: { draftNameByBodyPart[key] ?? "" },
            set: { draftNameByBodyPart[key] = $0 }
        )
    }

    private func canAddMenu(for group: HomeTodayBodyPartGroup) -> Bool {
        !(draftNameByBodyPart[group.bodyPartKey] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func addMenu(for group: HomeTodayBodyPartGroup) {
        let key = group.bodyPartKey
        let name = (draftNameByBodyPart[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do {
            _ = try viewModel.addHomeExercise(name: name, bodyPartKey: key)
            draftNameByBodyPart[key] = ""
            focusedBodyPartKey = nil
        } catch {
            addErrorMessage = error.localizedDescription
        }
    }
}

private struct HomeMaxWeightInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppTheme.weightUnitStorageKey) private var weightUnit: String = "kg"
    let exerciseName: String
    let exerciseKind: ExerciseKind
    let initialValue: String
    let history: HomeExerciseMaxHistory
    let onCancel: (String) -> Void
    let onSave: (String) -> String?
    @State private var text: String
    @State private var errorMessage: String?

    init(exerciseName: String, exerciseKind: ExerciseKind, initialValue: String, history: HomeExerciseMaxHistory, onCancel: @escaping (String) -> Void, onSave: @escaping (String) -> String?) {
        self.exerciseName = exerciseName
        self.exerciseKind = exerciseKind
        self.initialValue = initialValue
        self.history = history
        self.onCancel = onCancel
        self.onSave = onSave
        _text = State(initialValue: initialValue)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.memoRecordSurface.ignoresSafeArea()

                VStack(spacing: AppTheme.spacingSM) {
                    if exerciseKind == .strength || exerciseKind == .weightedBodyweight {
                        Text(String(localized: "home_today_weight_sheet_ranking_title"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.primaryText)
                            .frame(maxWidth: .infinity, alignment: .center)
                        rankingPanel
                    }

                    VStack(spacing: AppTheme.spacingSM) {
                        Text(exerciseKind == .time ? "今回の分数" : String(localized: "home_today_weight_sheet_current_max"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText)
                        TextField(exerciseKind == .time ? "分を入力" : String(localized: "home_today_training_weight_placeholder"), text: $text)
                            .keyboardType(exerciseKind == .time ? .numberPad : .decimalPad)
                            .font(.system(.title, design: .rounded).weight(.heavy).monospacedDigit())
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, AppTheme.spacingMD)
                            .padding(.vertical, AppTheme.spacingSM)
                            .background(AppTheme.memoRecordSurface)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                                    .stroke(AppTheme.accent.opacity(0.35), lineWidth: 1)
                            )
                            .shadow(color: AppTheme.accent.opacity(0.12), radius: 12, x: 0, y: 4)
                            .frame(maxWidth: 220)
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.destructive)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    HStack(spacing: AppTheme.spacingSM) {
                        Button(String(localized: "common_cancel")) {
                            onCancel(text)
                            dismiss()
                        }
                        .buttonStyle(.bordered)

                        Button(String(localized: "home_today_weight_sheet_save")) {
                            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            if let error = onSave(trimmed) {
                                errorMessage = error
                                return
                            }
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(AppTheme.spacingMD)
            }
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.memoRecordSurface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    private var rankingPanel: some View {
        VStack(spacing: AppTheme.spacingSM) {
            if history.rankedWeights.isEmpty {
                Text(String(localized: "home_today_weight_sheet_no_history"))
                    .font(.caption)
                    .foregroundStyle(AppTheme.tertiaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppTheme.spacingSM)
            } else {
                ForEach(history.rankedWeights) { item in
                    rankingRow(item)
                }
            }
        }
        .padding(AppTheme.spacingSM)
        .background(AppTheme.memoRecordSurface)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
        )
    }

    private func rankingRow(_ item: HomeExerciseMaxHistory.RankedWeight) -> some View {
        HStack(spacing: AppTheme.spacingSM) {
            ZStack {
                Circle()
                    .fill(rankFill(for: item.rank))
                    .frame(width: 28, height: 28)
                Text("\(item.rank)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(item.rank == 1 ? String(localized: "home_today_weight_sheet_best_record") : String(localized: "home_today_weight_sheet_rank_record"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                Text(item.dateText)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.tertiaryText)
            }

            Spacer(minLength: 0)

            Text("\(AppFormatters.formatWeightNumber(item.weight)) \(weightUnit)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(AppTheme.primaryText)
        }
        .padding(.horizontal, AppTheme.spacingSM)
        .padding(.vertical, 6)
        .background(item.rank == 1 ? AppTheme.accentSoft : AppTheme.memoRecordSurface)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.buttonCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.buttonCornerRadius, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: AppTheme.cardStrokeWidth)
        )
    }

    private func rankFill(for rank: Int) -> Color {
        switch rank {
        case 1: return AppTheme.warning
        case 2: return AppTheme.accent
        default: return AppTheme.secondaryText.opacity(0.7)
        }
    }
}
