import Foundation
import Observation

nonisolated struct LessonResult: Codable, Equatable, Sendable {
    let move: Move
    let hintsUsed: Int
    let retries: Int
}

nonisolated struct LessonRun: Codable, Equatable, Sendable {
    var stage = 0
    var hintLevel = 0
    var retries = 0
    var results: [LessonResult] = []

    var solved: Bool { stage < 3 && results.count > stage }
    var finished: Bool { stage == 3 }
}

nonisolated struct LessonChapter: Identifiable, Sendable {
    let concept: LearningConcept
    let lessons: [BreakLesson]
    var id: LearningConcept { concept }
}

@MainActor @Observable
final class JourneyStore {
    struct ProgressFile: Codable {
        var version = 1
        var runs: [String: LessonRun] = [:]
        var completed: Set<String> = []
        var independent: Set<String> = []
        var activeLessonID: String?
    }

    private(set) var lessons: [BreakLesson] = []
    private(set) var chapters: [LessonChapter] = []
    private(set) var progress = ProgressFile()
    private(set) var board: ChessState?
    private(set) var selected: Pos?
    private(set) var legalMoves: [Move] = []
    private(set) var feedback: LocalizedStringResource?
    private(set) var contentUnavailable = false
    var storageMessage: String?

    @ObservationIgnored private let saveURL: URL?
    @ObservationIgnored private var unreadableSave = false

    init(saveURL: URL? = JourneyStore.defaultSaveURL) {
        self.saveURL = saveURL
        do {
            lessons = try LessonCatalog.makeLessons()
            chapters = LearningConcept.allCases.map { concept in
                LessonChapter(concept: concept, lessons: lessons.filter { $0.concept == concept })
            }
        } catch {
            contentUnavailable = true
            return
        }
        restore()
        loadBoard()
    }

    nonisolated static var defaultSaveURL: URL? {
        GameModel.defaultSaveURL?.deletingLastPathComponent().appendingPathComponent("journey-progress.json")
    }

    var activeLesson: BreakLesson? { lessons.first { $0.id == progress.activeLessonID } }
    var activeRun: LessonRun? {
        guard let id = progress.activeLessonID else { return nil }
        return progress.runs[id]
    }

    var activeExercise: LessonExercise? {
        guard let lesson = activeLesson, let run = activeRun, (0..<3).contains(run.stage) else { return nil }
        return lesson.exercises[run.stage]
    }

    var suggestedLesson: BreakLesson? {
        if let lesson = activeLesson, let run = activeRun, !run.finished { return lesson }
        return lessons.first { !progress.completed.contains($0.id) }
            ?? lessons.first { !progress.independent.contains($0.id) }
            ?? lessons.first
    }

    var completedCount: Int { progress.completed.count }
    var independentCount: Int { progress.independent.count }

    func completedCount(for concept: LearningConcept) -> Int {
        lessons.filter { $0.concept == concept && progress.completed.contains($0.id) }.count
    }

    func independentCount(for concept: LearningConcept) -> Int {
        lessons.filter { $0.concept == concept && progress.independent.contains($0.id) }.count
    }

    func start(_ lessonID: String) {
        guard lessons.contains(where: { $0.id == lessonID }), !contentUnavailable else { return }
        // Each session keeps its own unfinished run, so browsing never discards another lesson.
        if progress.runs[lessonID] == nil || progress.runs[lessonID]?.finished == true {
            progress.runs[lessonID] = LessonRun()
        }
        progress.activeLessonID = lessonID
        loadBoard()
        save()
    }

    func tap(_ square: Pos) {
        guard square.valid, let board, let run = activeRun, !run.solved, !run.finished else { return }
        if selected == square {
            selected = nil
            legalMoves = []
            return
        }
        if let move = legalMoves.first(where: { $0.to == square }) {
            attempt(move)
        } else if board[square]?.color == board.turn {
            selected = square
            legalMoves = board.legalMoves(from: square)
            feedback = nil
        } else {
            selected = nil
            legalMoves = []
        }
    }

    func attempt(_ move: Move) {
        guard let id = progress.activeLessonID, var run = activeRun,
              !run.solved, !run.finished, let exercise = activeExercise,
              move.from.valid, move.to.valid,
              exercise.state[move.from]?.color == exercise.state.turn,
              exercise.state.legalMoves(from: move.from).contains(move) else { return }
        selected = nil
        legalMoves = []
        if exercise.goal.accepts(move, in: exercise.state) {
            run.results.append(LessonResult(move: move, hintsUsed: run.hintLevel, retries: run.retries))
            feedback = exercise.concept.success
            if run.stage == 2 {
                progress.completed.insert(id)
                if run.hintLevel == 0 && run.retries == 0 { progress.independent.insert(id) }
            }
        } else {
            run.retries += 1
            feedback = exercise.concept.retry
        }
        progress.runs[id] = run
        loadBoard(clearFeedback: false)
        save()
    }

    func revealHint() {
        guard let id = progress.activeLessonID, var run = activeRun,
              !run.solved, !run.finished, run.hintLevel < 3 else { return }
        run.hintLevel += 1
        progress.runs[id] = run
        feedback = nil
        save()
    }

    func advance() {
        guard let id = progress.activeLessonID, var run = activeRun, run.solved else { return }
        run.stage += 1
        run.hintLevel = 0
        run.retries = 0
        progress.runs[id] = run
        loadBoard()
        save()
    }

    var hintText: LocalizedStringResource? {
        guard let exercise = activeExercise, let run = activeRun else { return nil }
        switch run.hintLevel {
        case 1: return exercise.concept.notice
        case 2: return exercise.concept.understand
        case 3: return "Choose: move the outlined piece to the square marked with an arrow. You can still try the move yourself."
        default: return nil
        }
    }

    var nextHintTitle: LocalizedStringResource {
        switch activeRun?.hintLevel ?? 0 {
        case 0: "Notice"
        case 1: "Understand"
        default: "Show the move"
        }
    }

    func resetProgress() {
        do {
            if let saveURL, FileManager.default.fileExists(atPath: saveURL.path) {
                try FileManager.default.removeItem(at: saveURL)
            }
            progress = ProgressFile()
            unreadableSave = false
            board = nil
            selected = nil
            legalMoves = []
            feedback = nil
            storageMessage = nil
        } catch {
            storageMessage = "Learning progress could not be deleted. Please try again."
        }
    }

    func save() {
        guard let saveURL else { return }
        guard !unreadableSave else {
            storageMessage = "Learning progress is temporary because the previous save could not be opened. Existing data is preserved. Use Delete Learning Progress in Progress to enable saving again."
            return
        }
        do {
            let data = try JSONEncoder().encode(progress)
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: saveURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            storageMessage = nil
        } catch {
            storageMessage = "Your learning progress could not be saved. Check available device storage and try again."
        }
    }

    private func loadBoard(clearFeedback: Bool = true) {
        selected = nil
        legalMoves = []
        if clearFeedback { feedback = nil }
        guard let exercise = activeExercise, let run = activeRun else {
            board = nil
            return
        }
        var state = exercise.state
        if run.solved {
            state.apply(run.results[run.stage].move)
        }
        board = state
    }

    private func restore() {
        guard let saveURL, FileManager.default.fileExists(atPath: saveURL.path) else { return }
        do {
            let saved = try JSONDecoder().decode(ProgressFile.self, from: Data(contentsOf: saveURL))
            let ids = Set(lessons.map(\.id))
            guard saved.version == 1, saved.completed.isSubset(of: ids), saved.independent.isSubset(of: saved.completed),
                  saved.activeLessonID.map({ ids.contains($0) }) ?? true else { throw CocoaError(.coderReadCorrupt) }
            for (id, run) in saved.runs {
                guard let lesson = lessons.first(where: { $0.id == id }),
                      (0...3).contains(run.stage), (0...3).contains(run.hintLevel), run.retries >= 0,
                      run.results.count == run.stage || (run.stage < 3 && run.results.count == run.stage + 1) else {
                    throw CocoaError(.coderReadCorrupt)
                }
                for (index, result) in run.results.enumerated() {
                    guard (0...3).contains(result.hintsUsed), result.retries >= 0,
                          lesson.exercises[index].goal.accepts(result.move, in: lesson.exercises[index].state) else {
                        throw CocoaError(.coderReadCorrupt)
                    }
                }
            }
            progress = saved
        } catch {
            // Do not overwrite an unreadable progress file through normal autosaving.
            unreadableSave = true
            storageMessage = "Saved learning progress could not be opened. Existing data has been preserved. You can use Delete Learning Progress in Progress to start fresh."
        }
    }
}
