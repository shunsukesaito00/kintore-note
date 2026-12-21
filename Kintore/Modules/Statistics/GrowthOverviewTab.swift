import SwiftUI
import SwiftData
import Charts

struct GrowthOverviewTab: View {
    let viewModel: StatisticsViewModel
    let weightUnit: String

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.sectionBlockSpacing) {
                heroCard
                statusRingsCard
                weeklyTrendCard
                bodyBalanceCard
                recentGrowthCard
            }
            .padding(.horizontal, AppTheme.screenHorizontalPaddingCompact)
            .padding(.top, AppTheme.screenEdgeTopPadding)
            .padding(.bottom, AppTheme.screenEdgeBottomPadding)
        }
        .background(AppTheme.appBackground)
    }

    private var heroCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("今週の状態")
                            .font(AppTheme.title3Font)
                            .foregroundStyle(AppTheme.primaryText)
                        Text(viewModel.insightMessage ?? "記録が増えるほど、成長の流れがここに見えてきます")
                            .font(AppTheme.captionTypographyFont)
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: viewModel.insightIcon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(10)
                        .background(AppTheme.accentSoft)
                        .clipShape(Circle())
                }

                HStack(spacing: AppTheme.spacingSM) {
                    VisualMetricPill(title: "今週", value: "\(viewModel.workoutCountWeek)回", delta: signed(viewModel.weekSessionDelta, suffix: "回"), icon: "calendar")
                    VisualMetricPill(title: "今月", value: "\(viewModel.workoutCountMonth)回", delta: signed(viewModel.monthSessionDelta, suffix: "回"), icon: "chart.bar.fill")
                }
            }
        }
    }

    private var statusRingsCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingMD) {
                SectionHeaderView(title: "コンディション")
                HStack(spacing: AppTheme.spacingSM) {
                    VisualMetricRing(
                        title: "週目標",
                        value: "\(Int((viewModel.weeklyGoalProgress ?? 0) * 100))%",
                        caption: "\(viewModel.workoutCountWeek)/\(max(viewModel.weeklyWorkoutGoalSessions, 1))",
                        progress: viewModel.weeklyGoalProgress ?? 0
                    )
                    VisualMetricRing(
                        title: "30日実施",
                        value: "\(viewModel.recent30DaysTrainingCount)",
                        caption: "日",
                        progress: Double(viewModel.recent30DaysTrainingCount) / 30.0,
                        tint: AppTheme.accentSecondary
                    )
                    VisualMetricRing(
                        title: "継続",
                        value: "\(viewModel.currentStreakWeeks)",
                        caption: "週",
                        progress: min(1, Double(viewModel.currentStreakWeeks) / 8.0),
                        tint: AppTheme.warning
                    )
                }
            }
        }
    }

    private var weeklyTrendCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                HStack {
                    SectionHeaderView(title: "頻度の推移")
                    Spacer()
                    Text("直近\(viewModel.chartWeekCount)週")
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                }

                if viewModel.weeklySessionCounts.isEmpty {
                    emptyState("まだ週別データがありません")
                } else {
                    Chart {
                        ForEach(viewModel.weeklySessionCounts, id: \.weekStart) { item in
                            BarMark(
                                x: .value("Week", item.weekStart),
                                y: .value("Sessions", item.count)
                            )
                            .foregroundStyle(AppTheme.accentGradient)
                            .cornerRadius(5)
                        }
                    }
                    .modernChartWeekDateAxes(dateDesiredCount: 6, yAxisDesiredCount: 3)
                    .frame(height: AppTheme.statisticsChartHeightStandard)
                }

                HStack(spacing: AppTheme.spacingSM) {
                    compactStat(icon: "calendar", value: "\(viewModel.recent30DaysTrainingCount)", label: "30日内の実施日")
                    compactStat(icon: "list.bullet.rectangle", value: AppFormatters.formatWeightNumber(viewModel.averageExercises), label: "平均種目数")
                    compactStat(icon: "clock", value: AppFormatters.formatDuration(seconds: Int(viewModel.averageDuration)), label: "平均時間")
                }
            }
        }
    }

    private var bodyBalanceCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                SectionHeaderView(title: "部位バランス")
                if viewModel.bodyPartBalanceTopItems.isEmpty {
                    emptyState("部位バランスは記録後に表示されます")
                } else {
                    VStack(spacing: AppTheme.spacingSM) {
                        ForEach(viewModel.bodyPartBalanceTopItems, id: \.bodyPart) { item in
                            bodyBalanceRow(item)
                        }
                    }
                }

                if !viewModel.undertrainedBodyParts.isEmpty {
                    Text("最近少なめ: \(viewModel.undertrainedBodyParts.joined(separator: " / "))")
                        .font(AppTheme.captionTypographyFont)
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
        }
    }

    private var recentGrowthCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: AppTheme.spacingSM) {
                SectionHeaderView(title: "最近の成長")
                if viewModel.recentPRs.isEmpty {
                    emptyState("PR更新はここに表示されます")
                } else {
                    ForEach(Array(viewModel.recentPRs.prefix(5)), id: \.0.id) { pr, name in
                        HStack(spacing: AppTheme.spacingSM) {
                            Image(systemName: "trophy.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.warning)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name)
                                    .font(AppTheme.bodySemiboldFont)
                                    .foregroundStyle(AppTheme.primaryText)
                                    .lineLimit(1)
                                Text(AppFormatters.formatDateWithWeekday(pr.achievedAt))
                                    .font(AppTheme.captionTypographyFont)
                                    .foregroundStyle(AppTheme.secondaryText)
                            }
                            Spacer()
                            Text("\(displayWeight(pr.weight))\(weightUnit)")
                                .font(.system(.body, design: .rounded).weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private func dashboardMetric(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(AppTheme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(unit)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.tertiaryText)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppTheme.spacingSM)
        .background(AppTheme.inputFill.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
    }

    private func compactStat(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(AppTheme.accent)
            Text(value)
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundStyle(AppTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppTheme.spacingSM)
        .background(AppTheme.memoInputCellFill)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.chipCornerRadius, style: .continuous))
    }

    private func bodyBalanceRow(_ item: StatisticsViewModel.BodyPartBalanceItem) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(item.bodyPart)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Text("\(item.count)回")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppTheme.memoInputCellFill)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppTheme.accentGradient)
                        .frame(width: max(6, geo.size.width * item.ratio))
                }
            }
            .frame(height: 8)
        }
    }

    private func emptyState(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.captionTypographyFont)
            .foregroundStyle(AppTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, AppTheme.spacingSM)
    }

    private func displayWeight(_ kg: Double) -> String {
        weightUnit == "lb"
            ? AppFormatters.formatWeightNumber(AppFormatters.kilogramsToPounds(kg))
            : AppFormatters.formatWeightNumber(kg)
    }

    private func signed(_ value: Int, suffix: String) -> String {
        "\(value >= 0 ? "+" : "")\(value)\(suffix)"
    }
}
