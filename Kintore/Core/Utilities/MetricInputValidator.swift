// File: Core/Utilities/MetricInputValidator.swift
// ホーム最大値入力の検証。通常の重量範囲は制限しすぎない。

import Foundation

enum MetricInputValidator {
    /// 人体で現実的な上限を大きく上回る値だけを過大として拒否する。
    static let maximumWeightKg: Double = 2000
    static let maximumDurationMinutes: Int = 24 * 60

    enum Failure: Error, Equatable {
        case empty
        case notNumeric
        case notPositive
        case notFinite
        case tooLarge
    }

    static func parse(
        _ rawText: String,
        kind: ExerciseKind,
        displayWeightUnit: String
    ) -> Result<(weightKg: Double?, durationSeconds: Int?), Failure> {
        let trimmed = rawText
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }

        switch kind {
        case .strength, .weightedBodyweight, .cardio:
            guard let value = Double(trimmed) else { return .failure(.notNumeric) }
            guard value.isFinite else { return .failure(.notFinite) }
            guard value > 0 else { return .failure(.notPositive) }
            let kg = displayWeightUnit == "lb" ? AppFormatters.poundsToKilograms(value) : value
            guard kg.isFinite else { return .failure(.notFinite) }
            guard kg <= maximumWeightKg else { return .failure(.tooLarge) }
            return .success((weightKg: kg, durationSeconds: nil))
        case .time:
            guard let minutes = Int(trimmed) else { return .failure(.notNumeric) }
            guard minutes > 0 else { return .failure(.notPositive) }
            guard minutes <= maximumDurationMinutes else { return .failure(.tooLarge) }
            return .success((weightKg: nil, durationSeconds: minutes * 60))
        }
    }

    static func isValid(_ rawText: String, kind: ExerciseKind, displayWeightUnit: String) -> Bool {
        if case .success = parse(rawText, kind: kind, displayWeightUnit: displayWeightUnit) {
            return true
        }
        return false
    }

    static func errorMessage(for failure: Failure, kind: ExerciseKind) -> String {
        switch failure {
        case .empty:
            return kind == .time
                ? String(localized: "metric_error_empty_time")
                : String(localized: "metric_error_empty_weight")
        case .notNumeric:
            return String(localized: "metric_error_not_numeric")
        case .notPositive:
            return kind == .time
                ? String(localized: "metric_error_time_positive")
                : String(localized: "metric_error_weight_positive")
        case .notFinite:
            return String(localized: "metric_error_not_finite")
        case .tooLarge:
            return kind == .time
                ? String(localized: "metric_error_time_too_large")
                : String(localized: "metric_error_weight_too_large")
        }
    }
}
