import SwiftUI
import SwiftData
import Charts

/// 種目別タブ: 登録種目を一覧とミニチャートで表示
struct GrowthExerciseTab: View {
    let viewModel: StatisticsViewModel
    let weightUnit: String

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.sectionBlockSpacing) {
                headerCard
                if viewModel.exerciseGrowthSnapshots.isEmpty {
                    emptyCard
                } else {
                    ForEach(viewModel.exerciseGrowthSnapshots) { snapshot in
                        ExerciseGrowthCard(snapshot: snapshot, displayWeightUnit: weightUnit)
                    }
                }
            }
            .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
            .padding(.top, AppTheme.spacingMD)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding)
        }
        .background(AppTheme.appBackground)
    }

    private var headerCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                SectionHeaderView(title: "種目ごとの成長")
                Text("最大重量、直近記録、実施回数を種目ごとに確認できます。気になる種目をタップすると詳細グラフへ進みます。")
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
    }

    private var emptyCard: some View {
        SectionCard {
            VStack(spacing: AppTheme.spacingSM) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.title2)
                    .foregroundStyle(AppTheme.tertiaryText)
                Text("まだ種目別の成長データがありません")
                    .font(AppTheme.bodySemiboldFont)
                    .foregroundStyle(AppTheme.primaryText)
                Text("記録を追加すると、種目ごとの推移がここに表示されます。")
                    .font(AppTheme.captionTypographyFont)
                    .foregroundStyle(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ExerciseGrowthCard: View {
    let snapshot: StatisticsViewModel.ExerciseGrowthSnapshot
    let displayWeightUnit: String

    var body: some View {
        NavigationLink(value: ExerciseNavLinkTarget(id: snapshot.exerciseId, name: snapshot.name)) {
            SectionCard {
                VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                    HStack(alignment: .top, spacing: AppTheme.spacingSM) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(snapshot.name)
                                .font(AppTheme.bodySemiboldFont)
                                .foregroundStyle(AppTheme.primaryText)
                                .lineLimit(2)
                            Text(snapshot.bodyPart)
                                .font(AppTheme.captionTypographyFont)
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(primaryMaxValue)
                                .font(AppTheme.weightDisplayPrimaryFont)
                                .foregroundStyle(AppTheme.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                            Text(changeText)
                                .font(AppTheme.bodySecondaryFont.weight(.semibold))
                                .foregroundStyle(changeColor)
                        }
                        Image(systemName: "chevron.right")
                            .font(AppTheme.captionTypographyFont.weight(.semibold))
                            .foregroundStyle(AppTheme.tertiaryText)
                    }

                    HStack(spacing: AppTheme.spacingSM) {
                        metric(title: "直近", value: recentValue)
                        metric(title: "実施", value: "\(snapshot.executionCount)回")
                        metric(title: "更新", value: changeText)
                    }

                    miniChart
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var primaryMaxValue: String {
        switch snapshot.kind {
        case .strength, .weightedBodyweight:
            return "\(displayWeight(snapshot.maxWeightKg))\(displayWeightUnit)"
        case .time:
            let maxSeconds = snapshot.trendPoints.map(\.sessionMaxDurationSeconds).max() ?? 0
            return AppFormatters.formatDuration(seconds: maxSeconds)
        case .cardio:
            let maxMeters = snapshot.trendPoints.map(\.sessionMaxDistanceMeters).max() ?? 0
            return "\(AppFormatters.formatWeightNumber(maxMeters / 1000))km"
        }
    }

    private var recentValue: String {
        switch snapshot.kind {
        case .strength, .weightedBodyweight:
            return "\(displayWeight(snapshot.recentWeightKg))\(displayWeightUnit)"
        case .time:
            let seconds = snapshot.trendPoints.last?.sessionMaxDurationSeconds ?? 0
            return AppFormatters.formatDuration(seconds: seconds)
        case .cardio:
            let meters = snapshot.trendPoints.last?.sessionTotalDistanceMeters ?? 0
            return "\(AppFormatters.formatWeightNumber(meters / 1000))km"
        }
    }

    private var changeText: String {
        guard snapshot.trendPoints.count >= 2 else { return "NEW" }
        let points = snapshot.trendPoints
        switch snapshot.kind {
        case .strength, .weightedBodyweight:
            let latest = displayYWeight(points.last?.maxWeight ?? 0)
            let previous = displayYWeight(points.dropLast().last?.maxWeight ?? 0)
            let delta = latest - previous
            return "\(delta >= 0 ? "+" : "")\(AppFormatters.formatWeightNumber(delta))\(displayWeightUnit)"
        case .time:
            let latest = points.last?.sessionMaxDurationSeconds ?? 0
            let previous = points.dropLast().last?.sessionMaxDurationSeconds ?? 0
            let delta = latest - previous
            return "\(delta >= 0 ? "+" : "")\(delta)秒"
        case .cardio:
            let latest = points.last?.sessionMaxDistanceMeters ?? 0
            let previous = points.dropLast().last?.sessionMaxDistanceMeters ?? 0
            let delta = (latest - previous) / 1000
            return "\(delta >= 0 ? "+" : "")\(AppFormatters.formatWeightNumber(delta))km"
        }
    }

    private var changeColor: Color {
        changeText.hasPrefix("-") ? AppTheme.destructive : AppTheme.accent
    }

    @ViewBuilder
    private var miniChart: some View {
        let points = snapshot.trendPoints
        if points.isEmpty {
            Color.clear.frame(height: 48)
        } else if snapshot.kind.usesLoadVolume {
            Chart(points) { p in
                LineMark(
                    x: .value("Date", p.date),
                    y: .value("W", displayYWeight(p.maxWeight))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(AppTheme.accent)
                    AreaMark(
                    x: .value("Date", p.date),
                    y: .value("W", displayYWeight(p.maxWeight))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.accent.opacity(0.35), AppTheme.accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    )
                if p.date == points.last?.date {
                    PointMark(
                        x: .value("Date", p.date),
                        y: .value("W", displayYWeight(p.maxWeight))
                    )
                    .foregroundStyle(AppTheme.accent)
                    .symbolSize(54)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 64)
        } else {
            Chart(points) { p in
                AreaMark(
                    x: .value("Date", p.date),
                    y: .value("V", nonLoadYValue(p))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.accentSecondary.opacity(0.28), AppTheme.accentSecondary.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                LineMark(
                    x: .value("Date", p.date),
                    y: .value("V", nonLoadYValue(p))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(AppTheme.accentSecondary)
                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 64)
        }
    }

    private func metric(title: String, value: String) -> some View {
        VStack(spacing: AppTheme.spacingXS) {
            Text(value)
                .font(AppTheme.secondaryMetricDisplayFont)
                .foregroundStyle(AppTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(title)
                .font(AppTheme.captionTypographyFont)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppTheme.spacingSM)
        .background(AppTheme.memoInputCellFill)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
    }

    private func displayYWeight(_ kg: Double) -> Double {
        displayWeightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
    }

    private func displayWeight(_ kg: Double) -> String {
        AppFormatters.formatWeightNumber(displayYWeight(kg))
    }

    private func nonLoadYValue(_ point: ExerciseTrendPointDTO) -> Double {
        switch snapshot.kind {
        case .time:
            return Double(point.sessionMaxDurationSeconds)
        case .cardio:
            return point.sessionTotalDistanceMeters
        case .strength, .weightedBodyweight:
            return point.totalVolume
        }
    }
}
