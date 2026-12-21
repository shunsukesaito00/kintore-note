import XCTest
import SwiftData
@testable import Kintore

final class RecordExperienceTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        container = try ModelContainerFactory.makeInMemory()
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
    }

    func testMetricValidatorRejectsInvalidWeightAndKeepsNormalRange() {
        XCTAssertEqual(failure(""), .empty)
        XCTAssertEqual(failure("0"), .notPositive)
        XCTAssertEqual(failure("-5"), .notPositive)
        XCTAssertEqual(failure("abc"), .notNumeric)
        XCTAssertEqual(failure("inf"), .notFinite)
        XCTAssertEqual(failure("nan"), .notFinite)
        XCTAssertEqual(failure("2000.1"), .tooLarge)
        XCTAssertEqual(successKg("62.5"), 62.5)
        XCTAssertEqual(successKg("300"), 300)
    }

    func testInterstitialPolicyUsesExistingCountAndShowsAfterFirstThreeEveryFourth() {
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 1))
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 2))
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 3))
        XCTAssertTrue(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 4))
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 5))
        XCTAssertTrue(WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: 8))

        let defaults = UserDefaults(suiteName: "kintore.tests.interstitial")!
        defaults.removePersistentDomain(forName: "kintore.tests.interstitial")
        defaults.set(10, forKey: WorkoutFinishInterstitialPolicy.completionCountKey)
        XCTAssertEqual(WorkoutFinishInterstitialPolicy.recordSuccessfulSave(defaults: defaults), 11)
        XCTAssertEqual(WorkoutFinishInterstitialPolicy.currentCount(defaults: defaults), 11)
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.recordIfPersisted(false, defaults: defaults))
        XCTAssertEqual(WorkoutFinishInterstitialPolicy.currentCount(defaults: defaults), 11)
    }

    func testSimpleSaveSameDayKeepsMaxAndPreservesOtherExercise() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let squat = makeExercise(name: "スクワット")

        _ = try SimpleWorkoutSave.commit(
            exercises: [bench, squat],
            metricTextById: [bench.id: "62.5", squat.id: "100"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        let session = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        XCTAssertNotNil(session.endedAt)
        let weights = Dictionary(uniqueKeysWithValues: session.workoutExercises.compactMap { we -> (String, Double)? in
            guard let name = we.exercise?.name, let weight = we.sets.first?.weight else { return nil }
            return (name, weight)
        })
        XCTAssertEqual(weights["ベンチプレス"], 62.5)
        XCTAssertEqual(weights["スクワット"], 100)
        XCTAssertEqual(session.resolvedRecordKind, .simple)
        XCTAssertEqual(session.recordKindRaw, WorkoutRecordKind.simple.rawValue)

        let completed = try WorkoutRepository(modelContext: context).countCompletedSessions()
        XCTAssertEqual(completed, 1)

        let pr = try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)
        XCTAssertEqual(pr?.weight, 62.5)
    }

    func testSimpleSaveSameDayRaisesMaxWhenHigher() throws {
        let bench = makeExercise(name: "ベンチプレス")
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "62.5"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        let session = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "70"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        XCTAssertEqual(session.workoutExercises.first?.sets.first?.weight, 70)
        XCTAssertEqual(try WorkoutRepository(modelContext: context).countCompletedSessions(), 1)
    }

    func testHistoryEditCanLowerSimpleRecord() throws {
        let bench = makeExercise(name: "ベンチプレス")
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "62.5"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        try HistoryMaxRecordEditor.update(
            day: Date(),
            exerciseId: bench.id,
            metricText: "60",
            displayWeightUnit: "kg",
            modelContext: context
        )
        let today = try WorkoutRepository(modelContext: context).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())
        XCTAssertEqual(today?.workoutExercises.first?.sets.first?.weight, 60)
        XCTAssertEqual(try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)?.weight, 60)
    }

    func testUnknownAndDetailedRecordsAreNotRewrittenByHistoryOrSimpleSave() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let unknown = try insertCompletedSession(exercise: bench, weight: 80, startedAt: Date(), extraSets: [75, 72.5])
        XCTAssertEqual(unknown.resolvedRecordKind, .unknown)
        XCTAssertFalse(HistoryMaxRecordEditor.canEdit(day: Date(), exerciseId: bench.id, modelContext: context))

        XCTAssertThrowsError(
            try HistoryMaxRecordEditor.update(
                day: Date(),
                exerciseId: bench.id,
                metricText: "60",
                displayWeightUnit: "kg",
                modelContext: context
            )
        )
        XCTAssertThrowsError(
            try HistoryMaxRecordEditor.delete(day: Date(), exerciseId: bench.id, modelContext: context)
        )
        XCTAssertEqual(unknown.workoutExercises.first?.sets.sorted { $0.orderIndex < $1.orderIndex }.compactMap(\.weight), [80, 75, 72.5])

        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "90"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        XCTAssertEqual(unknown.workoutExercises.first?.sets.sorted { $0.orderIndex < $1.orderIndex }.compactMap(\.weight), [80, 75, 72.5])
        XCTAssertEqual(try WorkoutRepository(modelContext: context).countCompletedSessions(), 2)

        let csv = try ExportService.buildSessionsCSV(modelContext: context, weightUnit: "kg")
        XCTAssertTrue(csv.contains("80"))
        XCTAssertTrue(csv.contains("75"))
        XCTAssertTrue(csv.contains("72.5"))
        XCTAssertTrue(csv.contains("90"))

        let trend = try ExerciseReviewService(modelContext: context).exerciseTrendPoints(exerciseId: bench.id, start: nil, limit: 100)
        XCTAssertEqual(trend.map(\.maxWeight).max(), 90)
        XCTAssertEqual(try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)?.weight, 90)
    }

    func testSimpleSaveDoesNotConsumeIncompleteDetailedSession() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let incomplete = WorkoutSession(startedAt: Date(), recordKindRaw: WorkoutRecordKind.detailed.rawValue)
        context.insert(incomplete)
        let we = WorkoutExercise(orderIndex: 0, session: incomplete, exercise: bench)
        context.insert(we)
        context.insert(WorkoutSet(weight: 77.5, orderIndex: 0, completedAt: Date(), workoutExercise: we))
        try context.save()

        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        XCTAssertNil(incomplete.endedAt)
        XCTAssertEqual(incomplete.workoutExercises.first?.sets.first?.weight, 77.5)
        XCTAssertEqual(try WorkoutRepository(modelContext: context).countCompletedSessions(), 1)
    }

    func testSaveFailureDoesNotPersistOrCountAsSuccess() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kintore-save-fail-\(UUID().uuidString).store")
        let schema = Schema(versionedSchema: KintoreSchemaV1.self)
        let writable = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let writableContainer = try ModelContainer(for: schema, configurations: [writable])
        let writableContext = ModelContext(writableContainer)
        let bench = Exercise(name: "ベンチプレス", bodyPartTag: "胸", isPreset: true)
        writableContext.insert(bench)
        try writableContext.save()
        let exerciseId = bench.id

        let readonly = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        let readonlyContainer = try ModelContainer(for: schema, configurations: [readonly])

        let uiContext = ModelContext(readonlyContainer)
        let saveContext = ModelContext(readonlyContainer)
        let saveBench = try XCTUnwrap(ExerciseRepository(modelContext: saveContext).fetchExercise(by: exerciseId))
        XCTAssertThrowsError(
            try SimpleWorkoutSave.commit(
                exercises: [saveBench],
                metricTextById: [saveBench.id: "60"],
                displayWeightUnit: "kg",
                modelContext: saveContext
            )
        )
        XCTAssertEqual(try WorkoutRepository(modelContext: uiContext).countCompletedSessions(), 0)

        let reopened = try ModelContainer(for: schema, configurations: [writable])
        let reopenedContext = ModelContext(reopened)
        XCTAssertEqual(try WorkoutRepository(modelContext: reopenedContext).countCompletedSessions(), 0)
        XCTAssertEqual(try reopenedContext.fetch(FetchDescriptor<WorkoutSession>()).count, 0)

        let defaults = UserDefaults(suiteName: "kintore.tests.savefail")!
        defaults.removePersistentDomain(forName: "kintore.tests.savefail")
        XCTAssertFalse(WorkoutFinishInterstitialPolicy.recordIfPersisted(false, defaults: defaults))
        XCTAssertEqual(WorkoutFinishInterstitialPolicy.currentCount(defaults: defaults), 0)
    }

    func testSiblingContextSeesSuccessfulSimpleSave() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let saveContext = ModelContext(container)
        let saveBench = try XCTUnwrap(ExerciseRepository(modelContext: saveContext).fetchExercise(by: bench.id))
        _ = try SimpleWorkoutSave.commit(
            exercises: [saveBench],
            metricTextById: [saveBench.id: "55"],
            displayWeightUnit: "kg",
            modelContext: saveContext
        )
        let uiContext = ModelContext(container)
        let today = try WorkoutRepository(modelContext: uiContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())
        XCTAssertEqual(today?.workoutExercises.first?.sets.first?.weight, 55)
        XCTAssertEqual(today?.resolvedRecordKind, .simple)
    }

    func testExistingUIContextSeesSiblingSimpleSave() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let uiContext = ModelContext(container)
        XCTAssertEqual(try WorkoutRepository(modelContext: uiContext).countCompletedSessions(), 0)

        let saveContext = ModelContext(container)
        let saveBench = try XCTUnwrap(ExerciseRepository(modelContext: saveContext).fetchExercise(by: bench.id))
        let saved = try SimpleWorkoutSave.commit(
            exercises: [saveBench],
            metricTextById: [saveBench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: saveContext
        )

        let uiRepo = WorkoutRepository(modelContext: uiContext)
        XCTAssertEqual(try uiRepo.countCompletedSessions(), 1)
        XCTAssertEqual(try uiRepo.fetchSession(by: saved.id)?.workoutExercises.first?.sets.first?.weight, 60)

        let raiseContext = ModelContext(container)
        let raiseBench = try XCTUnwrap(ExerciseRepository(modelContext: raiseContext).fetchExercise(by: bench.id))
        _ = try SimpleWorkoutSave.commit(
            exercises: [raiseBench],
            metricTextById: [raiseBench.id: "65"],
            displayWeightUnit: "kg",
            modelContext: raiseContext
        )
        XCTAssertEqual(
            try uiRepo.fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())?.workoutExercises.first?.sets.first?.weight,
            65
        )
    }

    func testHistoryEditSaveFailureRollsBackUnconfirmedValue() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kintore-history-fail-\(UUID().uuidString).store")
        let schema = Schema(versionedSchema: KintoreSchemaV1.self)
        let writable = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let writableContainer = try ModelContainer(for: schema, configurations: [writable])
        let writableContext = ModelContext(writableContainer)
        let bench = Exercise(name: "ベンチプレス", bodyPartTag: "胸", isPreset: true)
        writableContext.insert(bench)
        try writableContext.save()
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "70"],
            displayWeightUnit: "kg",
            modelContext: writableContext
        )
        let exerciseId = bench.id

        let readonly = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        let readonlyContainer = try ModelContainer(for: schema, configurations: [readonly])
        let uiContext = ModelContext(readonlyContainer)
        let editContext = ModelContext(readonlyContainer)
        XCTAssertEqual(
            try WorkoutRepository(modelContext: uiContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())?.workoutExercises.first?.sets.first?.weight,
            70
        )
        XCTAssertThrowsError(
            try HistoryMaxRecordEditor.update(
                day: Date(),
                exerciseId: exerciseId,
                metricText: "80",
                displayWeightUnit: "kg",
                modelContext: editContext
            )
        )
        let uiSession = try XCTUnwrap(WorkoutRepository(modelContext: uiContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date()))
        XCTAssertEqual(uiSession.workoutExercises.first?.sets.first?.weight, 70)

        let reopened = try ModelContainer(for: schema, configurations: [writable])
        let reopenedContext = ModelContext(reopened)
        let persisted = try XCTUnwrap(WorkoutRepository(modelContext: reopenedContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date()))
        XCTAssertEqual(persisted.workoutExercises.first?.sets.first?.weight, 70)
    }

    func testSimpleSaveAcceptsExercisesFromAnotherContext() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let uiContext = ModelContext(container)
        let uiBench = try XCTUnwrap(ExerciseRepository(modelContext: uiContext).fetchExercise(by: bench.id))
        let saveContext = ModelContext(container)
        let saved = try SimpleWorkoutSave.commit(
            exercises: [uiBench],
            metricTextById: [uiBench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: saveContext
        )
        XCTAssertEqual(saved.workoutExercises.first?.sets.first?.weight, 60)
        XCTAssertEqual(saved.resolvedRecordKind, .simple)
        XCTAssertEqual(
            try WorkoutRepository(modelContext: uiContext).fetchSession(by: saved.id)?.workoutExercises.first?.exercise?.id,
            bench.id
        )
    }

    func testExistingUIContextSeesSiblingHistoryEdit() throws {
        let bench = makeExercise(name: "ベンチプレス")
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "70"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        let uiContext = ModelContext(container)
        XCTAssertEqual(
            try WorkoutRepository(modelContext: uiContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())?.workoutExercises.first?.sets.first?.weight,
            70
        )

        let editContext = ModelContext(container)
        try HistoryMaxRecordEditor.update(
            day: Date(),
            exerciseId: bench.id,
            metricText: "65",
            displayWeightUnit: "kg",
            modelContext: editContext
        )
        XCTAssertEqual(
            try WorkoutRepository(modelContext: uiContext).fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())?.workoutExercises.first?.sets.first?.weight,
            65
        )
    }

    func testDetailedResumeSavePersistsKindInSameWrite() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let incomplete = WorkoutSession(startedAt: Date(), recordKindRaw: nil)
        context.insert(incomplete)
        let we = WorkoutExercise(orderIndex: 0, session: incomplete, exercise: bench)
        context.insert(we)
        context.insert(WorkoutSet(weight: 77.5, orderIndex: 0, completedAt: Date(), workoutExercise: we))
        try context.save()

        var draft = try XCTUnwrap(WorkoutSessionDraft(resuming: incomplete))
        draft.exercises[0].sets[0].weight = 80
        draft.exercises[0].sets[0].isCompleted = true
        let saved = try WorkoutRepository(modelContext: context).completeIncompleteSession(
            sessionId: incomplete.id,
            from: draft,
            exerciseLookup: [bench.id: bench],
            template: nil,
            recordKindRaw: WorkoutRecordKind.detailed.rawValue
        )
        XCTAssertEqual(saved.recordKindRaw, WorkoutRecordKind.detailed.rawValue)
        XCTAssertEqual(saved.resolvedRecordKind, .detailed)
        XCTAssertEqual(saved.workoutExercises.first?.sets.first?.weight, 80)
    }

    func testExistingTemplateDataIsNotDeletedBySimpleSave() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let template = WorkoutTemplate(name: "胸の日")
        context.insert(template)
        context.insert(WorkoutTemplateItem(orderIndex: 0, template: template, exercise: bench))
        try context.save()

        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        let templates = try context.fetch(FetchDescriptor<WorkoutTemplate>())
        XCTAssertEqual(templates.count, 1)
        XCTAssertEqual(templates.first?.name, "胸の日")
        XCTAssertEqual(templates.first?.items.count, 1)
    }

    func testSimpleSavePersistsKindInSameWrite() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let session = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "60"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        XCTAssertEqual(session.recordKindRaw, WorkoutRecordKind.simple.rawValue)
        let sessionId = session.id
        let reloaded = try XCTUnwrap(WorkoutRepository(modelContext: context).fetchSession(by: sessionId))
        XCTAssertEqual(reloaded.resolvedRecordKind, .simple)
    }

    func testSaveGateRejectsOverlappingSave() {
        var isSaving = false
        XCTAssertTrue(SimpleRecordSaveGate.tryBegin(&isSaving))
        XCTAssertFalse(SimpleRecordSaveGate.tryBegin(&isSaving))
        XCTAssertTrue(isSaving)
    }

    func testSimpleSaveCreatesNewSessionOnNextDay() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        try insertCompletedSession(exercise: bench, weight: 80, startedAt: yesterday)

        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "82.5"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        let repo = WorkoutRepository(modelContext: context)
        XCTAssertEqual(try repo.countCompletedSessions(), 2)
        let today = try repo.fetchMostRecentCompletedSessionOnSameCalendarDay(asOf: Date())
        XCTAssertEqual(today?.workoutExercises.first?.sets.first?.weight, 82.5)
        let yesterdaySessions = try repo.fetchSessions(
            from: Calendar.current.startOfDay(for: yesterday),
            to: Calendar.current.startOfDay(for: Date())
        )
        XCTAssertEqual(yesterdaySessions.first?.workoutExercises.first?.sets.first?.weight, 80)
    }

    func testHistoryEditAndDeleteRecalculatePRAndRemoveEmptySession() throws {
        let bench = makeExercise(name: "ベンチプレス")
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "70"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        try HistoryMaxRecordEditor.update(
            day: Date(),
            exerciseId: bench.id,
            metricText: "65",
            displayWeightUnit: "kg",
            modelContext: context
        )
        var pr = try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)
        XCTAssertEqual(pr?.weight, 65)

        try HistoryMaxRecordEditor.delete(day: Date(), exerciseId: bench.id, modelContext: context)
        XCTAssertEqual(try WorkoutRepository(modelContext: context).countCompletedSessions(), 0)
        pr = try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)
        XCTAssertNil(pr)
    }

    func testHistoryDeleteDoesNotTouchOtherDay() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        try insertCompletedSession(exercise: bench, weight: 90, startedAt: yesterday)
        _ = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "50"],
            displayWeightUnit: "kg",
            modelContext: context
        )

        try HistoryMaxRecordEditor.delete(day: Date(), exerciseId: bench.id, modelContext: context)

        let repo = WorkoutRepository(modelContext: context)
        XCTAssertEqual(try repo.countCompletedSessions(), 1)
        let remaining = try repo.fetchSessions(
            from: Calendar.current.startOfDay(for: yesterday),
            to: Calendar.current.startOfDay(for: Date())
        )
        XCTAssertEqual(remaining.first?.workoutExercises.first?.sets.first?.weight, 90)
        let pr = try PersonalRecordService(modelContext: context).fetchPersonalRecord(exerciseId: bench.id)
        XCTAssertEqual(pr?.weight, 90)
    }

    func testInvalidHistoryEditDoesNotChangeSavedValue() throws {
        let bench = makeExercise(name: "ベンチプレス")
        let session = try SimpleWorkoutSave.commit(
            exercises: [bench],
            metricTextById: [bench.id: "55"],
            displayWeightUnit: "kg",
            modelContext: context
        )
        XCTAssertThrowsError(
            try HistoryMaxRecordEditor.update(
                day: Date(),
                exerciseId: bench.id,
                metricText: "0",
                displayWeightUnit: "kg",
                modelContext: context
            )
        )
        XCTAssertEqual(session.workoutExercises.first?.sets.first?.weight, 55)
    }

    private func failure(_ text: String) -> MetricInputValidator.Failure? {
        switch MetricInputValidator.parse(text, kind: .strength, displayWeightUnit: "kg") {
        case .success:
            return nil
        case .failure(let failure):
            return failure
        }
    }

    private func successKg(_ text: String) -> Double? {
        switch MetricInputValidator.parse(text, kind: .strength, displayWeightUnit: "kg") {
        case .success(let value):
            return value.weightKg
        case .failure:
            return nil
        }
    }

    private func makeExercise(name: String) -> Exercise {
        let exercise = Exercise(name: name, bodyPartTag: "胸", isPreset: true)
        context.insert(exercise)
        try? context.save()
        return exercise
    }

    @discardableResult
    private func insertCompletedSession(exercise: Exercise, weight: Double, startedAt: Date, extraSets: [Double] = []) throws -> WorkoutSession {
        let session = WorkoutSession(startedAt: startedAt, endedAt: startedAt.addingTimeInterval(60), durationSeconds: 60)
        context.insert(session)
        let we = WorkoutExercise(orderIndex: 0, session: session, exercise: exercise)
        context.insert(we)
        let set = WorkoutSet(weight: weight, orderIndex: 0, completedAt: startedAt, workoutExercise: we)
        context.insert(set)
        for (offset, extra) in extraSets.enumerated() {
            context.insert(WorkoutSet(weight: extra, orderIndex: offset + 1, completedAt: startedAt, workoutExercise: we))
        }
        try context.save()
        try PersonalRecordService(modelContext: context).recalculate(exerciseId: exercise.id)
        return session
    }
}
