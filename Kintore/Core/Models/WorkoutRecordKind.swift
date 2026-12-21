import Foundation

/// 記録種別。永続値がない既存記録は unknown。
enum WorkoutRecordKind: String {
    case simple
    case detailed
    case unknown

    static func resolve(_ raw: String?) -> WorkoutRecordKind {
        guard let raw, let kind = WorkoutRecordKind(rawValue: raw), kind != .unknown else {
            return .unknown
        }
        return kind
    }
}

extension WorkoutSession {
    var resolvedRecordKind: WorkoutRecordKind {
        WorkoutRecordKind.resolve(recordKindRaw)
    }

    var isSimpleRecord: Bool {
        resolvedRecordKind == .simple
    }
}
