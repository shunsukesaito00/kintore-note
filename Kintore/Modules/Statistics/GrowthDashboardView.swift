import SwiftUI
import SwiftData
import Charts

struct ExerciseNavLinkTarget: Hashable {
    let id: UUID
    let name: String
}

enum GrowthTab: String, CaseIterable {
    case exercises
    case summary
    case trends
    case balance

    var displayName: String {
        switch self {
        case .exercises: return String(localized: "growth_tab_exercise")
        case .summary: return "概要"
        case .trends: return "記録推移"
        case .balance: return "分析"
        }
    }
}

private struct GrowthSharePayload: Identifiable {
    let id = UUID()
    let viewModel: StatisticsViewModel
    let weightUnit: String
}

struct GrowthDashboardView: View {
    @AppStorage(AppTheme.weightUnitStorageKey) private var weightUnit: String = "kg"
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel: StatisticsViewModel?
    @State private var selectedTab: GrowthTab = .exercises
    @State private var growthSharePayload: GrowthSharePayload?

    var body: some View {
        Group {
            if let vm = viewModel {
                dashboardContent(vm: vm)
            } else {
                ProgressView(String(localized: "home_loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { createViewModelIfNeeded() }
            }
        }
        .navigationTitle(String(localized: "nav_statistics_title"))
        .navigationBarTitleDisplayMode(.inline)
        .appTabRootChrome()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if let vm = viewModel {
                        growthSharePayload = GrowthSharePayload(viewModel: vm, weightUnit: weightUnit)
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppTheme.accent)
                }
                .accessibilityLabel(String(localized: "growth_share_summary"))
                .accessibilityHint(String(localized: "growth_share_summary_a11y_hint"))
            }
        }
        .sheet(item: $growthSharePayload) { payload in
            GrowthSharePreviewSheet(
                viewModel: payload.viewModel,
                weightUnit: payload.weightUnit,
                onDismiss: { growthSharePayload = nil }
            )
        }
        .onAppear {
            AnalyticsEventService.log(.statisticsScreenViewed)
            if viewModel != nil {
                viewModel?.load(modelContext: modelContext)
            }
        }
    }

    private func createViewModelIfNeeded() {
        guard viewModel == nil else { return }
        viewModel = StatisticsViewModel()
        viewModel?.load(modelContext: modelContext)
    }

    @ViewBuilder
    private func dashboardContent(vm: StatisticsViewModel) -> some View {
        VStack(spacing: 0) {
            tabBar
            // ページ式 TabView だと内側の Picker / チップがタップを取れないため、明示切替にする
            Group {
                switch selectedTab {
                case .exercises:
                    GrowthExerciseTab(viewModel: vm, weightUnit: weightUnit)
                case .summary:
                    GrowthOverviewTab(viewModel: vm, weightUnit: weightUnit)
                case .trends:
                    GrowthTrendsTab(viewModel: vm, weightUnit: weightUnit)
                case .balance:
                    GrowthBalanceTab(viewModel: vm, weightUnit: weightUnit)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(AppTheme.animationTabTransition(reduceMotion: reduceMotion), value: selectedTab)
        }
        .background(AppTheme.appBackground)
    }

    private var tabBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(GrowthTab.allCases, id: \.self) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: AppTheme.spacingXS) {
                            Text(tab.displayName)
                                .font(AppTheme.bodySecondaryFont.weight(.semibold))
                                .foregroundStyle(selectedTab == tab ? AppTheme.accent : AppTheme.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(selectedTab == tab ? AppTheme.accent : Color.clear)
                                .frame(height: 3)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppTheme.spacingSM)
                        .contentShape(Rectangle())
                        .animation(AppTheme.animationTabTransition(reduceMotion: reduceMotion), value: selectedTab)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
                }
            }
            .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)

            Rectangle()
                .fill(AppTheme.separator.opacity(0.55))
                .frame(height: 1)
        }
        .background(AppTheme.appBackground)
    }
}

struct VisualMetricRing: View {
    let title: String
    let value: String
    let caption: String
    let progress: Double
    var tint: Color = AppTheme.accent

    var body: some View {
        VStack(spacing: AppTheme.spacingSM) {
            ZStack {
                Circle()
                    .stroke(AppTheme.memoInputCellFill, lineWidth: 9)
                Circle()
                    .trim(from: 0, to: min(1, max(0, progress)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(value)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text(caption)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(width: 88, height: 88)

            Text(title)
                .font(AppTheme.captionTypographyFont.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(AppTheme.spacingMD)
        .background(AppTheme.memoInputCellFill)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
    }
}

struct VisualMetricPill: View {
    let title: String
    let value: String
    let delta: String?
    let icon: String
    var isPositive: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacingXS) {
            HStack {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                Spacer()
                if let delta {
                    Text(delta)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(isPositive ? AppTheme.accent : AppTheme.destructive)
                }
            }
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(AppTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.spacingMD)
        .background(AppTheme.inputFill.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
    }
}

struct MiniSparkline: View {
    let points: [(date: Date, value: Double)]
    var tint: Color = AppTheme.accent

    var body: some View {
        if points.isEmpty {
            Color.clear.frame(height: 44)
        } else {
            Chart(points, id: \.date) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                AreaMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [tint.opacity(0.28), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 54)
        }
    }
}

struct VisualTrendChart: View {
    let points: [(date: Date, value: Double)]
    var tint: Color = AppTheme.accent

    var body: some View {
        if points.isEmpty {
            VStack(spacing: AppTheme.spacingSM) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title2)
                    .foregroundStyle(AppTheme.tertiaryText)
                Text("表示できる推移データがまだありません")
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 180)
        } else {
            Chart(points, id: \.date) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [tint.opacity(0.42), tint.opacity(0.10), tint.opacity(0.01)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                if point.date == points.last?.date {
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(tint)
                    .symbolSize(90)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 5]))
                        .foregroundStyle(AppTheme.separator.opacity(0.45))
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(AppTheme.tertiaryText)
                }
            }
            .frame(height: 190)
        }
    }
}

struct VisualInsightBanner: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.spacingSM) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 30, height: 30)
                .background(AppTheme.accentSoft)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppTheme.bodySemiboldFont)
                    .foregroundStyle(AppTheme.primaryText)
                Text(message)
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AppTheme.spacingMD)
        .background(AppTheme.accentSoft.opacity(0.32))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
    }
}

private enum TrendMetric: String, CaseIterable {
    case maxWeight = "種目別MAX"
    case sessions = "トレーニング回数"
    case pr = "PR更新"
    case exercises = "平均種目数"
}

private enum TrendRange: String, CaseIterable {
    case oneWeek = "1W"
    case oneMonth = "1M"
    case threeMonths = "3M"
    case sixMonths = "6M"
    case all = "ALL"

    func startDate(from now: Date = Date()) -> Date? {
        switch self {
        case .oneWeek:
            return Calendar.current.date(byAdding: .day, value: -7, to: now)
        case .oneMonth:
            return Calendar.current.date(byAdding: .month, value: -1, to: now)
        case .threeMonths:
            return Calendar.current.date(byAdding: .month, value: -3, to: now)
        case .sixMonths:
            return Calendar.current.date(byAdding: .month, value: -6, to: now)
        case .all:
            return nil
        }
    }
}

struct GrowthTrendsTab: View {
    let viewModel: StatisticsViewModel
    let weightUnit: String
    @State private var selectedMetric: TrendMetric = .maxWeight
    @State private var selectedRange: TrendRange = .threeMonths
    @State private var selectedExerciseId: UUID?

    private var rangeStartDate: Date? {
        selectedRange.startDate()
    }

    /// 荷重系種目のみ（種目別MAXチャート用）
    private var loadExerciseSnapshots: [StatisticsViewModel.ExerciseGrowthSnapshot] {
        viewModel.exerciseGrowthSnapshots.filter { $0.kind.usesLoadVolume && !$0.trendPoints.isEmpty }
    }

    private var selectedExerciseSnapshot: StatisticsViewModel.ExerciseGrowthSnapshot? {
        if let id = selectedExerciseId,
           let match = loadExerciseSnapshots.first(where: { $0.exerciseId == id }) {
            return match
        }
        return loadExerciseSnapshots.first
    }

    private var filteredWeeklySessionCounts: [(weekStart: Date, count: Int)] {
        guard let start = rangeStartDate else { return viewModel.weeklySessionCounts }
        return viewModel.weeklySessionCounts.filter { $0.weekStart >= start }
    }

    private var filteredWeeklyPrCounts: [(weekStart: Date, count: Int)] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: viewModel.recentPRs.map(\.0)) { pr in
            cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: pr.achievedAt)) ?? pr.achievedAt
        }
        let sortedWeeks = grouped.keys.sorted()
        let rows = sortedWeeks.map { week in
            (weekStart: week, count: grouped[week]?.count ?? 0)
        }
        guard let start = rangeStartDate else { return rows }
        return rows.filter { $0.weekStart >= start }
    }

    private var filteredWeeklyAverageExerciseCounts: [(weekStart: Date, average: Double)] {
        guard let start = rangeStartDate else { return viewModel.weeklyAverageExerciseCounts }
        return viewModel.weeklyAverageExerciseCounts.filter { $0.weekStart >= start }
    }

    private var exerciseMaxTrendPoints: [(date: Date, value: Double)] {
        guard let snapshot = selectedExerciseSnapshot else { return [] }
        let points = snapshot.trendPoints.map { ($0.date, displayWeightValue($0.maxWeight)) }
        guard let start = rangeStartDate else { return points }
        return points.filter { $0.0 >= start }
    }

    private var trendPoints: [(date: Date, value: Double)] {
        switch selectedMetric {
        case .maxWeight:
            return exerciseMaxTrendPoints
        case .sessions:
            return filteredWeeklySessionCounts.map { ($0.weekStart, Double($0.count)) }
        case .pr:
            return filteredWeeklyPrCounts.map { ($0.weekStart, Double($0.count)) }
        case .exercises:
            return filteredWeeklyAverageExerciseCounts.map { ($0.weekStart, $0.average) }
        }
    }

    private var headlineValue: String {
        switch selectedMetric {
        case .maxWeight:
            guard let snapshot = selectedExerciseSnapshot else { return "—" }
            return "\(displayWeight(snapshot.maxWeightKg))\(weightUnit)"
        case .sessions:
            return "\(filteredWeeklySessionCounts.reduce(0) { $0 + $1.count })回"
        case .pr:
            return "\(filteredWeeklyPrCounts.reduce(0) { $0 + $1.count })件"
        case .exercises:
            let values = filteredWeeklyAverageExerciseCounts.map(\.average).filter { $0 > 0 }
            let avg = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
            return AppFormatters.formatWeightNumber(avg)
        }
    }

    private var deltaText: String {
        let values = trendPoints.map(\.value)
        let latest = values.last ?? 0
        let previous = values.dropLast().last ?? 0
        let delta = latest - previous
        switch selectedMetric {
        case .maxWeight: return signed(delta, suffix: weightUnit)
        case .sessions: return signed(Int(delta), suffix: "回")
        case .pr: return signed(Int(delta), suffix: "件")
        case .exercises: return signed(delta, suffix: "")
        }
    }

    private var chartTitle: String {
        switch selectedMetric {
        case .maxWeight:
            if let name = selectedExerciseSnapshot?.name {
                return "\(name) のMAX推移"
            }
            return "種目別MAX推移"
        case .sessions:
            return "週ごとのトレーニング回数"
        case .pr:
            return "PR更新数"
        case .exercises:
            return "1回あたりの平均種目数"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.sectionBlockSpacing) {
                heroTrendCard
                periodComparisonCard
                exerciseMaxListCard
                prCard
            }
            .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
            .padding(.top, AppTheme.spacingMD)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding)
        }
        .background(AppTheme.appBackground)
        .onAppear { ensureSelectedExercise() }
        .onChange(of: viewModel.exerciseGrowthSnapshots.count) { _, _ in
            ensureSelectedExercise()
        }
    }

    private func ensureSelectedExercise() {
        if selectedExerciseId == nil || !loadExerciseSnapshots.contains(where: { $0.exerciseId == selectedExerciseId }) {
            selectedExerciseId = loadExerciseSnapshots.first?.exerciseId
        }
    }

    private var heroTrendCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chartTitle)
                            .font(AppTheme.title3Font)
                            .foregroundStyle(AppTheme.primaryText)
                    }
                    Spacer()
                    Text(deltaText)
                        .font(AppTheme.chipLabelFont.weight(.bold))
                        .foregroundStyle(deltaText.hasPrefix("-") ? AppTheme.destructive : AppTheme.accent)
                        .padding(.horizontal, AppTheme.spacingSM)
                        .padding(.vertical, 6)
                        .background(AppTheme.accentSoft.opacity(0.5))
                        .clipShape(Capsule())
                }

                Text(headlineValue)
                    .font(AppTheme.homeHeroVolumeFont)
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: AppTheme.spacingSM),
                        GridItem(.flexible(), spacing: AppTheme.spacingSM)
                    ],
                    spacing: AppTheme.spacingSM
                ) {
                    ForEach(TrendMetric.allCases, id: \.self) { metric in
                        metricButton(metric)
                    }
                }

                if selectedMetric == .maxWeight, !loadExerciseSnapshots.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AppTheme.spacingSM) {
                            ForEach(loadExerciseSnapshots.prefix(12)) { snapshot in
                                exerciseChip(snapshot)
                            }
                        }
                    }
                }

                HStack(spacing: AppTheme.spacingSM) {
                    ForEach(TrendRange.allCases, id: \.self) { range in
                        rangeButton(range)
                    }
                }

                if selectedMetric == .maxWeight, trendPoints.isEmpty {
                    Text(String(localized: "growth_trends_exercise_max_empty"))
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, AppTheme.spacingMD)
                } else {
                    VisualTrendChart(
                        points: trendPoints,
                        tint: selectedMetric == .maxWeight ? AppTheme.accent : AppTheme.accentSecondary
                    )
                }
            }
        }
    }

    private func metricButton(_ metric: TrendMetric) -> some View {
        let isSelected = selectedMetric == metric
        return Button {
            selectedMetric = metric
        } label: {
            Text(metric.rawValue)
                .font(AppTheme.bodySecondaryFont.weight(.semibold))
                .foregroundStyle(isSelected ? .white : AppTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 40)
                .padding(.horizontal, AppTheme.spacingSM)
                .background(isSelected ? AppTheme.accent : AppTheme.memoInputCellFill)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func exerciseChip(_ snapshot: StatisticsViewModel.ExerciseGrowthSnapshot) -> some View {
        let isSelected = snapshot.exerciseId == (selectedExerciseId ?? selectedExerciseSnapshot?.exerciseId)
        return Button {
            selectedExerciseId = snapshot.exerciseId
        } label: {
            Text(snapshot.name)
                .font(AppTheme.chipLabelFont.weight(.semibold))
                .foregroundStyle(isSelected ? .white : AppTheme.primaryText)
                .padding(.horizontal, AppTheme.spacingMD)
                .padding(.vertical, AppTheme.spacingSM)
                .frame(minHeight: 36)
                .background(isSelected ? AppTheme.accent : AppTheme.memoInputCellFill)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func rangeButton(_ range: TrendRange) -> some View {
        let isSelected = selectedRange == range
        return Button {
            selectedRange = range
        } label: {
            Text(range.rawValue)
                .font(AppTheme.chipLabelFont.weight(.bold))
                .foregroundStyle(isSelected ? .white : AppTheme.secondaryText)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(isSelected ? AppTheme.primaryText : AppTheme.inputFill.opacity(0.75))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var periodComparisonCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                SectionHeaderView(title: "期間比較")
                HStack(spacing: AppTheme.spacingSM) {
                    VisualMetricPill(title: "今週", value: "\(viewModel.workoutCountWeek)回", delta: signed(viewModel.weekSessionDelta, suffix: "回"), icon: "calendar")
                    VisualMetricPill(title: "今月", value: "\(viewModel.workoutCountMonth)回", delta: signed(viewModel.monthSessionDelta, suffix: "回"), icon: "calendar.badge.clock")
                }
                HStack(spacing: AppTheme.spacingSM) {
                    VisualMetricPill(title: "今週MAX更新", value: "\(viewModel.prAchievedWeek)件", delta: nil, icon: "trophy.fill")
                    VisualMetricPill(title: "今月MAX更新", value: "\(viewModel.prAchievedMonth)件", delta: nil, icon: "medal.fill")
                }
            }
        }
    }

    private var exerciseMaxListCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                SectionHeaderView(title: String(localized: "growth_trends_exercise_max_list_title"))
                if loadExerciseSnapshots.isEmpty {
                    Text(String(localized: "growth_trends_exercise_max_empty"))
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                } else {
                    ForEach(loadExerciseSnapshots.prefix(8)) { snapshot in
                        NavigationLink(value: ExerciseNavLinkTarget(id: snapshot.exerciseId, name: snapshot.name)) {
                            HStack(spacing: AppTheme.spacingSM) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(snapshot.name)
                                        .font(AppTheme.bodySemiboldFont)
                                        .foregroundStyle(AppTheme.primaryText)
                                        .lineLimit(1)
                                    Text(snapshot.bodyPart.isEmpty ? "—" : snapshot.bodyPart)
                                        .font(AppTheme.captionTypographyFont)
                                        .foregroundStyle(AppTheme.secondaryText)
                                }
                                Spacer(minLength: 0)
                                Text("\(displayWeight(snapshot.maxWeightKg))\(weightUnit)")
                                    .font(.system(.body, design: .rounded).weight(.bold))
                                    .foregroundStyle(AppTheme.accent)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.tertiaryText)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var prCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                SectionHeaderView(title: "PR更新")
                HStack(spacing: AppTheme.spacingSM) {
                    VisualMetricPill(title: "今週", value: "\(viewModel.prAchievedWeek)件", delta: nil, icon: "trophy.fill")
                    VisualMetricPill(title: "今月", value: "\(viewModel.prAchievedMonth)件", delta: nil, icon: "medal.fill")
                    VisualMetricPill(title: "全期間", value: "\(viewModel.prRecordCountAll)種目", delta: nil, icon: "star.fill")
                }
            }
        }
    }

    private func signed(_ value: Int, suffix: String) -> String {
        "\(value >= 0 ? "+" : "")\(value)\(suffix)"
    }

    private func signed(_ value: Double, suffix: String) -> String {
        "\(value >= 0 ? "+" : "")\(AppFormatters.formatWeightNumber(value))\(suffix)"
    }

    private func displayWeightValue(_ kg: Double) -> Double {
        weightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
    }

    private func displayWeight(_ kg: Double) -> String {
        AppFormatters.formatWeightNumber(displayWeightValue(kg))
    }
}

struct GrowthBalanceTab: View {
    let viewModel: StatisticsViewModel
    let weightUnit: String

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.sectionBlockSpacing) {
                insightCard
                bodyPartShareCard
                weekdayCard
                heatmapCard
            }
            .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
            .padding(.top, AppTheme.spacingMD)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding)
        }
        .background(AppTheme.appBackground)
    }

    private var insightCard: some View {
        SectionCard {
            VisualInsightBanner(
                icon: "circle.grid.cross.fill",
                title: "バランス",
                message: viewModel.undertrainedBodyParts.isEmpty
                    ? "部位の偏りは大きくありません。今のペースを維持しましょう。"
                    : "次回は \(viewModel.undertrainedBodyParts.prefix(3).joined(separator: " / ")) を入れるとバランスが整います。"
            )
        }
    }

    private var bodyPartShareCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                SectionHeaderView(title: "部位別シェア")
                if viewModel.bodyPartVolumes.isEmpty {
                    Text("記録が増えると、部位ごとの比率が表示されます。")
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                } else {
                    let total = max(1, viewModel.bodyPartVolumes.reduce(0) { $0 + $1.volume })
                    ForEach(Array(viewModel.bodyPartVolumes.prefix(7)), id: \.bodyPart) { item in
                        shareRow(
                            title: item.bodyPart,
                            value: "\(displayWeight(item.volume))\(weightUnit)",
                            ratio: item.volume / total
                        )
                    }
                }
            }
        }
    }

    private var weekdayCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                SectionHeaderView(title: "曜日別の傾向")
                let maxCount = max(viewModel.weekdaySessionSummaries.map(\.count).max() ?? 1, 1)
                ForEach(viewModel.weekdaySessionSummaries) { item in
                    shareRow(title: item.label, value: "\(item.count)回", ratio: Double(item.count) / Double(maxCount))
                }
            }
        }
    }

    private var heatmapCard: some View {
        SectionCard {
            TrainingHeatmapView(dailyCounts: viewModel.trainingDaysLast12Weeks)
        }
    }

    private func shareRow(title: String, value: String, ratio: Double) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(title)
                    .font(AppTheme.captionTypographyFont.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Text(value)
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(AppTheme.memoInputCellFill)
                    Capsule()
                        .fill(AppTheme.accentGradient)
                        .frame(width: max(6, geo.size.width * min(1, max(0, ratio))))
                }
            }
            .frame(height: 10)
        }
    }

    private func displayWeight(_ kg: Double) -> String {
        weightUnit == "lb"
            ? AppFormatters.formatWeightNumber(AppFormatters.kilogramsToPounds(kg))
            : AppFormatters.formatWeightNumber(kg)
    }
}

#Preview {
    NavigationStack {
        GrowthDashboardView()
    }
    .modelContainer(for: [WorkoutSession.self, WorkoutExercise.self, WorkoutSet.self, Exercise.self, PersonalRecord.self], inMemory: true)
}
