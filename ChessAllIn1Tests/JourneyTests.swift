import Foundation
import Testing
@testable import Chess___All_in_1

struct LessonCatalogTests {
    @Test func thirtySessionsHaveThreeValidExercisesEach() throws {
        let lessons = try LessonCatalog.makeLessons()
        #expect(lessons.count == 30)
        #expect(Set(lessons.map(\.id)).count == 30)
        #expect(lessons.map(\.number) == Array(1...30))
        for concept in LearningConcept.allCases {
            #expect(lessons.filter { $0.concept == concept }.count == 6)
        }
        for lesson in lessons {
            #expect(lesson.exercises.count == 3)
            #expect(Set(lesson.exercises.map { $0.state.positionKey }).count == 3)
            for exercise in lesson.exercises {
                #expect(exercise.state.isValidSavedPosition)
                #expect(!exercise.state.inCheck(exercise.state.turn.opposite))
                #expect(!exercise.state.computeStatus().isOver)
                #expect(exercise.goal.accepts(exercise.answer, in: exercise.state))
                #expect(exercise.state.legalMoves(from: exercise.answer.from).contains(exercise.answer))
            }
        }
    }

    @Test func everyAuthoredPositionWorksFromBothSidesAndMirrored() throws {
        for seed in LessonCatalog.seeds {
            for transform in [PositionTransform.original, .mirror, .otherSide] {
                let exercise = try seed.exercise(transform: transform)
                #expect(exercise.goal.accepts(exercise.answer, in: exercise.state))
            }
        }
    }

    @Test func alternativeLegalSolutionsAreAccepted() throws {
        let lessons = try LessonCatalog.makeLessons()
        let safety = try #require(lessons.first { $0.concept == .safety }?.exercises.first)
        let alternatives = safety.state.allLegalMoves().filter {
            $0 != safety.answer && safety.goal.accepts($0, in: safety.state)
        }
        #expect(!alternatives.isEmpty)
        let multiMate = LessonSeed(id: "multi-mate", concept: .mate, title: "Mate", prompt: "Mate",
                                   pieces: "wKf7 wQg6 bKh8", answer: "g6g7", target: nil)
        let mate = try multiMate.exercise(transform: .original)
        let alternativeMate = Move(from: try Pos.algebraic("g6"), to: try Pos.algebraic("h6"))
        #expect(alternativeMate != mate.answer)
        #expect(mate.goal.accepts(alternativeMate, in: mate.state))
    }

    @Test func wrongLegalMoveDoesNotSatisfyGoal() throws {
        let exercise = try #require(try LessonCatalog.makeLessons().first?.exercises.first)
        let quiet = Move(from: try Pos.algebraic("a1"), to: try Pos.algebraic("a2"))
        #expect(exercise.state.allLegalMoves().contains(quiet))
        #expect(!exercise.goal.accepts(quiet, in: exercise.state))
        #expect(!exercise.goal.accepts(Move(from: Pos(r: -1, c: 0), to: Pos(r: 0, c: 0)), in: exercise.state))
    }

    @Test func malformedContentFailsExplicitly() {
        #expect(throws: LessonContentError.self) { try Pos.algebraic("z9") }
        let invalid = LessonSeed(id: "bad", concept: .mate, title: "Bad", prompt: "Bad",
                                 pieces: "wKe1 bKe8", answer: "e1e2", target: nil)
        #expect(throws: LessonContentError.self) { try invalid.exercise(transform: .original) }
    }
}

@MainActor
struct JourneyStoreTests {
    private func solve(_ store: JourneyStore) throws {
        let exercise = try #require(store.activeExercise)
        store.attempt(exercise.answer)
        #expect(store.activeRun?.solved == true)
    }

    private func complete(_ store: JourneyStore, hintedChallenge: Bool = false) throws {
        for stage in 0..<3 {
            if stage == 2 && hintedChallenge { store.revealHint() }
            try solve(store)
            store.advance()
        }
        #expect(store.activeRun?.finished == true)
    }

    @Test func hintsRevealInOrderAndNeverPlayTheMove() throws {
        let store = JourneyStore(saveURL: nil)
        #expect(!store.contentUnavailable)
        let lesson = try #require(store.lessons.first)
        store.start(lesson.id)
        let key = store.board?.positionKey
        #expect(store.hintText == nil)
        for level in 1...3 {
            store.revealHint()
            #expect(store.activeRun?.hintLevel == level)
            #expect(store.hintText != nil)
            #expect(store.board?.positionKey == key)
            #expect(store.activeRun?.solved == false)
        }
        store.revealHint()
        #expect(store.activeRun?.hintLevel == 3)
    }

    @Test func wrongMoveKeepsPositionAndRecordsRetry() throws {
        let store = JourneyStore(saveURL: nil)
        let lesson = try #require(store.lessons.first)
        store.start(lesson.id)
        let key = store.board?.positionKey
        store.attempt(Move(from: try Pos.algebraic("a1"), to: try Pos.algebraic("a2")))
        #expect(store.board?.positionKey == key)
        #expect(store.activeRun?.retries == 1)
        #expect(store.activeRun?.results.isEmpty == true)
        #expect(store.feedback != nil)
        store.advance()
        #expect(store.activeRun?.stage == 0)
    }

    @Test func completionAndIndependentProgressAreIdempotent() throws {
        let store = JourneyStore(saveURL: nil)
        let lesson = try #require(store.lessons.first)
        store.start(lesson.id)
        try complete(store)
        #expect(store.completedCount == 1)
        #expect(store.independentCount == 1)
        store.advance()
        #expect(store.completedCount == 1)
        store.start(lesson.id)
        #expect(store.activeRun?.stage == 0)
        #expect(store.completedCount == 1)
        try complete(store, hintedChallenge: true)
        #expect(store.completedCount == 1)
        #expect(store.independentCount == 1)
    }

    @Test func hintedChallengeCompletesWithoutIndependentBadge() throws {
        let store = JourneyStore(saveURL: nil)
        let lesson = try #require(store.lessons.first)
        store.start(lesson.id)
        try complete(store, hintedChallenge: true)
        #expect(store.completedCount == 1)
        #expect(store.independentCount == 0)
    }

    @Test func switchingSessionsPreservesEveryUnfinishedRun() throws {
        let store = JourneyStore(saveURL: nil)
        let first = try #require(store.lessons.first)
        let second = try #require(store.lessons.dropFirst().first)
        store.start(first.id)
        store.revealHint()
        try solve(store)
        store.advance()
        store.revealHint()
        let firstRun = store.activeRun
        store.start(second.id)
        #expect(store.activeRun?.stage == 0)
        store.start(first.id)
        #expect(store.activeRun == firstRun)
    }

    @Test func progressAndSolvedBoardSurviveRelaunch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("journey.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = JourneyStore(saveURL: url)
        let lesson = try #require(store.lessons.first)
        store.start(lesson.id)
        store.revealHint()
        try solve(store)
        let solvedKey = store.board?.positionKey
        let restored = JourneyStore(saveURL: url)
        #expect(restored.activeRun == store.activeRun)
        #expect(restored.board?.positionKey == solvedKey)
        #expect(restored.activeRun?.solved == true)
        restored.advance()
        #expect(restored.activeRun?.stage == 1)
        #expect(restored.activeRun?.hintLevel == 0)
        try solve(restored)
        restored.advance()
        try solve(restored)
        restored.advance()
        let finished = JourneyStore(saveURL: url)
        #expect(finished.completedCount == 1)
        #expect(finished.independentCount == 1)
        #expect(finished.activeRun?.finished == true)
        finished.resetProgress()
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(finished.completedCount == 0)
        #expect(finished.activeLesson == nil)
    }

    @Test func corruptedProgressIsPreserved() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("journey.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data("invalid progress".utf8)
        try bytes.write(to: url)
        let store = JourneyStore(saveURL: url)
        #expect(store.storageMessage != nil)
        store.save()
        #expect(try Data(contentsOf: url) == bytes)
        store.resetProgress()
        #expect(store.storageMessage == nil)
    }

    @Test func malformedRunWithTooManyResultsIsRejected() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("journey.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lesson = try #require(try LessonCatalog.makeLessons().first)
        var file = JourneyStore.ProgressFile()
        let result = LessonResult(move: lesson.exercises[0].answer, hintsUsed: 0, retries: 0)
        file.runs[lesson.id] = LessonRun(stage: 3, hintLevel: 0, retries: 0, results: [result, result, result, result])
        let data = try JSONEncoder().encode(file)
        try data.write(to: url)
        let store = JourneyStore(saveURL: url)
        #expect(store.storageMessage != nil)
        #expect(store.completedCount == 0)
        #expect(try Data(contentsOf: url) == data)
    }

    @Test func allSessionsCanBeCompletedWithoutDoubleCounting() throws {
        let store = JourneyStore(saveURL: nil)
        for lesson in store.lessons {
            store.start(lesson.id)
            try complete(store)
        }
        #expect(store.completedCount == 30)
        #expect(store.independentCount == 30)
        for concept in LearningConcept.allCases {
            #expect(store.completedCount(for: concept) == 6)
            #expect(store.independentCount(for: concept) == 6)
        }
    }
}
