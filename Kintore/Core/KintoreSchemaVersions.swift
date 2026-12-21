// File: Core/KintoreSchemaVersions.swift
// SwiftData の VersionedSchema 足場。破壊的変更時は V2 を追加し、MigrationPlan で段階を定義する。

import SwiftData

enum KintoreSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Exercise.self,
            WorkoutTemplate.self,
            WorkoutTemplateItem.self,
            WorkoutSession.self,
            WorkoutExercise.self,
            WorkoutSet.self,
            MemoTag.self,
            PersonalRecord.self,
            UserPreference.self,
        ]
    }
}

/// 将来 Schema V2 で破壊的変更を入れるときは、`schemas` に V1/V2 を並べ `stages` を定義し、
/// `ModelContainerFactory` の `ModelContainer` 生成に `migrationPlan: KintoreMigrationPlan.self` を再度渡す。
/// 現状は既存 App Group ストアとの互換のため migrationPlan は使わない。
enum KintoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [KintoreSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
