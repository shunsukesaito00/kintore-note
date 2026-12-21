import XCTest
import SwiftData
@testable import Kintore

final class LegacyStoreMigrationTests: XCTestCase {
    func testLegacyStoreOpensAndKeepsUnknownRecords() throws {
        let bundle = Bundle(for: LegacyStoreMigrationTests.self)
        let storeURL = try XCTUnwrap(
            bundle.url(forResource: "legacy", withExtension: "store", subdirectory: "legacy-v1")
                ?? bundle.url(forResource: "legacy", withExtension: "store")
        )

        let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("kintore-legacy-open-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        let workStore = workDir.appendingPathComponent("legacy.store")
        try FileManager.default.copyItem(at: storeURL, to: workStore)
        for suffix in ["-shm", "-wal"] {
            let src = URL(fileURLWithPath: storeURL.path + suffix)
            if FileManager.default.fileExists(atPath: src.path) {
                try FileManager.default.copyItem(at: src, to: URL(fileURLWithPath: workStore.path + suffix))
            }
        }

        let schema = Schema(versionedSchema: KintoreSchemaV1.self)
        let config = ModelConfiguration(schema: schema, url: workStore, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt)]))
        XCTAssertEqual(sessions.count, 2)
        XCTAssertTrue(sessions.allSatisfy { $0.recordKindRaw == nil })
        XCTAssertTrue(sessions.allSatisfy { $0.resolvedRecordKind == .unknown })

        let weights = sessions.flatMap(\.workoutExercises).flatMap(\.sets).compactMap(\.weight).sorted()
        XCTAssertEqual(weights, [70, 72.5, 75, 80])

        let exerciseId = try XCTUnwrap(sessions.first?.workoutExercises.first?.exercise?.id)
        XCTAssertThrowsError(
            try HistoryMaxRecordEditor.delete(day: sessions[0].startedAt, exerciseId: exerciseId, modelContext: context)
        )
        let after = try context.fetch(FetchDescriptor<WorkoutSet>())
        XCTAssertEqual(after.compactMap(\.weight).sorted(), [70, 72.5, 75, 80])
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).count, 2)
        XCTAssertEqual(try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: exerciseId)?.weight, 80)
    }
}
