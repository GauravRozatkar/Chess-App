import SwiftUI
import Foundation
import UIKit

struct GameSettings: Codable, Equatable {
    enum Mode: String, CaseIterable, Codable {
        case computer = "Vs Computer"
        case twoPlayer = "Pass and Play"
    }

    var mode: Mode = .computer
    var level = 2
    /// 0 = white, 1 = black, 2 = random.
    var colorChoice = 0
    var timeControl = 0
    var themeIndex = 0
    var hapticsOn = true
    var showHints = true
    /// Move-list notation is for experienced players, so it is hidden by default.
    var showMoveList = false

    init() {}

    private enum CodingKeys: String, CodingKey {
        case mode, level, colorChoice, timeControl, themeIndex, hapticsOn, showHints
        // New key so the move list starts hidden, even where an earlier build saved it as shown.
        case showMoveList = "moveListVisible"
    }

    // Custom decoding keeps saves from earlier versions readable when new settings are added.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GameSettings()
        mode = try container.decodeIfPresent(Mode.self, forKey: .mode) ?? defaults.mode
        level = try container.decodeIfPresent(Int.self, forKey: .level) ?? defaults.level
        colorChoice = try container.decodeIfPresent(Int.self, forKey: .colorChoice) ?? defaults.colorChoice
        timeControl = try container.decodeIfPresent(Int.self, forKey: .timeControl) ?? defaults.timeControl
        themeIndex = try container.decodeIfPresent(Int.self, forKey: .themeIndex) ?? defaults.themeIndex
        hapticsOn = try container.decodeIfPresent(Bool.self, forKey: .hapticsOn) ?? defaults.hapticsOn
        showHints = try container.decodeIfPresent(Bool.self, forKey: .showHints) ?? defaults.showHints
        showMoveList = try container.decodeIfPresent(Bool.self, forKey: .showMoveList) ?? defaults.showMoveList
    }

    var isValid: Bool {
        (1...3).contains(level) && (0...2).contains(colorChoice)
            && Self.supportedClocks.contains(timeControl) && (0..<4).contains(themeIndex)
    }

    /// Minutes per player offered for new games; 0 means no clock.
    static let clockOptions = [0, 10, 30, 60, 480]
    /// Also accepts clocks offered by earlier versions so existing saved games still open.
    static let supportedClocks: Set<Int> = Set(clockOptions).union([3, 5, 15])

    static func clockName(_ minutes: Int) -> String {
        switch minutes {
        case 0: "No clock"
        case 60: "1 hour"
        case let m where m > 60 && m.isMultiple(of: 60): "\(m / 60) hours"
        default: "\(minutes) minutes"
        }
    }
}

@MainActor @Observable
final class GameModel {
    struct Snapshot: Codable {
        var state: ChessState
        var lastMove: Move?
        var capW: [Piece]
        var capB: [Piece]
        var log: [String]
        var whiteTime: Double
        var blackTime: Double
        var positionKeys: [String]
    }

    struct SavedGame: Codable {
        var version = 1
        var settings: GameSettings
        var activeSettings: GameSettings
        var playerColor: PieceColor
        var state: ChessState
        var status: GameStatus
        var lastMove: Move?
        var capturedByWhite: [Piece]
        var capturedByBlack: [Piece]
        var log: [String]
        var history: [Snapshot]
        var whiteTime: Double
        var blackTime: Double
        var positionKeys: [String]
        var pendingPromotion: [Move]?
        var flipped: Bool
        var hasGame: Bool
    }

    var settings = GameSettings()
    private(set) var activeSettings = GameSettings()
    private(set) var playerColor: PieceColor = .white
    private(set) var state = ChessState.initial()
    private(set) var status: GameStatus = .ongoing
    private(set) var selected: Pos?
    private(set) var legalMoves: [Move] = []
    private(set) var lastMove: Move?
    private(set) var hint: Move?
    private(set) var capturedByWhite: [Piece] = []
    private(set) var capturedByBlack: [Piece] = []
    private(set) var log: [String] = []
    private(set) var history: [Snapshot] = []
    private(set) var pendingPromotion: [Move]?
    private(set) var isThinking = false
    private(set) var isPlaying = false
    private(set) var hasGame = false
    private(set) var whiteTime = 0.0
    private(set) var blackTime = 0.0
    var flipped = false
    var storageMessage: String?
    var reduceMotion = false

    @ObservationIgnored private var positionKeys: [String] = []
    @ObservationIgnored private var unreadableSave = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var work: Task<Move?, Never>?
    @ObservationIgnored private var lastTick: ContinuousClock.Instant?
    @ObservationIgnored private let saveURL: URL?

    /// Minimum time the computer appears to think, so its reply is easy to follow.
    static let computerMoveDelay: Duration = .milliseconds(1500)

    init(saveURL: URL? = GameModel.defaultSaveURL) {
        self.saveURL = saveURL
        restore()
    }

    nonisolated static var defaultSaveURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("ChessAllIn1", isDirectory: true)
            .appendingPathComponent("saved-game.json")
    }

    var mode: GameSettings.Mode { activeSettings.mode }
    var level: Int { activeSettings.level }
    var timeControl: Int { activeSettings.timeControl }
    var themeIndex: Int { settings.themeIndex }
    var hapticsOn: Bool { settings.hapticsOn }
    var showHints: Bool { settings.showHints }
    var showMoveList: Bool { settings.showMoveList }
    var levelName: String { ["Easy", "Medium", "Hard"][level - 1] }
    var isHumanTurn: Bool { mode == .twoPlayer || state.turn == playerColor }
    var canResume: Bool { hasGame && !status.isOver }

    var statusText: String {
        if !isPlaying && canResume { return "Game paused" }
        switch status {
        case .ongoing: return isThinking ? "Thinking…" : "\(state.turn.name) to move"
        case .check(let color): return "\(color.name) is in check"
        default: return status.title
        }
    }

    var hintDescription: String? {
        guard let hint else { return nil }
        return "Hint: \(squareName(hint.from)) to \(squareName(hint.to))"
    }

    func isKingHighlighted(_ position: Pos) -> Bool {
        guard let piece = state[position], piece.type == .king else { return false }
        switch status {
        case .check(let color): return color == piece.color
        case .checkmate(let winner): return winner != piece.color
        default: return false
        }
    }

    func newGame(useDraftSettings: Bool = true) {
        unreadableSave = false
        cancelWork()
        if useDraftSettings {
            activeSettings = settings
            switch settings.colorChoice {
            case 0: playerColor = .white
            case 1: playerColor = .black
            default: playerColor = Bool.random() ? .white : .black
            }
        }
        state = ChessState.initial()
        status = .ongoing
        clearSelection()
        lastMove = nil
        hint = nil
        capturedByWhite = []
        capturedByBlack = []
        log = []
        history = []
        hasGame = true
        pendingPromotion = nil
        flipped = mode == .computer && playerColor == .black
        whiteTime = Double(timeControl * 60)
        blackTime = whiteTime
        positionKeys = [state.positionKey]
        lastTick = isPlaying ? .now : nil
        save()
        startComputerIfNeeded()
    }

    /// Pause on menus and scene interruptions. No background time is charged.
    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        if !playing { updateClock() }
        isPlaying = playing
        lastTick = playing ? .now : nil
        if playing {
            startComputerIfNeeded()
        } else {
            cancelWork()
            save()
        }
    }

    func tap(_ position: Pos) {
        updateClock()
        guard position.valid, isPlaying, !isThinking, !status.isOver, isHumanTurn, pendingPromotion == nil else { return }
        hint = nil
        if selected != nil {
            let moves = legalMoves.filter { $0.to == position }
            if !moves.isEmpty {
                if moves.count > 1 {
                    pendingPromotion = moves
                    save()
                } else {
                    play(moves[0])
                }
                return
            }
        }
        if selected == position {
            clearSelection()
        } else if let piece = state[position], piece.color == state.turn {
            selected = position
            legalMoves = state.legalMoves(from: position)
            if hapticsOn { UISelectionFeedbackGenerator().selectionChanged() }
        } else {
            clearSelection()
        }
    }

    func cancelPromotion() {
        pendingPromotion = nil
        clearSelection()
        save()
    }

    func choosePromotion(_ type: PieceType) {
        if let move = pendingPromotion?.first(where: { $0.promotion == type }) { play(move) }
    }

    func play(_ move: Move) {
        updateClock()
        guard isPlaying, !status.isOver, move.from.valid, move.to.valid,
              let piece = state[move.from], piece.color == state.turn,
              state.legalMoves(from: move.from).contains(move) else { return }
        let notationBeforeMove = moveNotation(move)
        history.append(Snapshot(state: state, lastMove: lastMove, capW: capturedByWhite,
                                capB: capturedByBlack, log: log, whiteTime: whiteTime,
                                blackTime: blackTime, positionKeys: positionKeys))
        let captured = state.apply(move)
        if let captured {
            if piece.color == .white { capturedByWhite.append(captured) } else { capturedByBlack.append(captured) }
        }
        lastMove = move
        clearSelection()
        hint = nil
        pendingPromotion = nil
        positionKeys.append(state.positionKey)
        status = currentPositionStatus()
        var notation = notationBeforeMove
        switch status {
        case .check: notation += "+"
        case .checkmate: notation += "#"
        default: break
        }
        log.append(notation)
        lastTick = .now
        save()
        announce("\(notation). \(statusText)")
        if hapticsOn {
            if status.isOver { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else { UIImpactFeedbackGenerator(style: captured == nil ? .light : .medium).impactOccurred() }
        }
        startComputerIfNeeded()
    }

    func undo() {
        updateClock()
        guard isPlaying, !history.isEmpty else { return }
        cancelWork()
        var snapshot = history.removeLast()
        if mode == .computer, !history.isEmpty, snapshot.state.turn != playerColor {
            snapshot = history.removeLast()
        }
        state = snapshot.state
        lastMove = snapshot.lastMove
        capturedByWhite = snapshot.capW
        capturedByBlack = snapshot.capB
        log = snapshot.log
        whiteTime = snapshot.whiteTime
        blackTime = snapshot.blackTime
        positionKeys = snapshot.positionKeys
        clearSelection()
        hint = nil
        pendingPromotion = nil
        status = currentPositionStatus()
        lastTick = .now
        save()
        announce("Move undone. \(statusText)")
        startComputerIfNeeded()
    }

    func resign() {
        updateClock()
        guard isPlaying, !status.isOver else { return }
        let loser = mode == .computer ? playerColor : state.turn
        cancelWork()
        pendingPromotion = nil
        clearSelection()
        status = .resigned(winner: loser.opposite)
        save()
        announce("\(status.title). \(status.detail)")
    }

    func requestHint() {
        updateClock()
        guard isPlaying, !isThinking, !status.isOver, isHumanTurn, pendingPromotion == nil else { return }
        cancelWork()
        let currentGeneration = generation
        isThinking = true
        let snapshot = state
        let worker = Task.detached(priority: .userInitiated) { ChessAI.bestMove(state: snapshot, level: 3) }
        work = worker
        Task { [weak self] in
            let move = await worker.value
            guard let self, currentGeneration == self.generation, self.isPlaying else { return }
            self.updateClock()
            guard currentGeneration == self.generation, !self.status.isOver else { return }
            self.work = nil
            self.isThinking = false
            self.hint = move
            if let message = self.hintDescription { self.announce(message) }
        }
    }

    func updateClock(now: ContinuousClock.Instant = .now) {
        guard isPlaying, hasGame, !status.isOver, timeControl > 0 else {
            lastTick = isPlaying ? now : nil
            return
        }
        defer { lastTick = now }
        guard let previous = lastTick else { return }
        let components = previous.duration(to: now).components
        let elapsed = max(0, Double(components.seconds) + Double(components.attoseconds) / 1e18)
        advanceClock(by: elapsed)
    }

    /// Separate elapsed-time application makes clock behavior deterministic to verify.
    func advanceClock(by elapsed: Double) {
        guard isPlaying, hasGame, !status.isOver, timeControl > 0, elapsed.isFinite, elapsed >= 0 else { return }
        if state.turn == .white { whiteTime = max(0, whiteTime - elapsed) }
        else { blackTime = max(0, blackTime - elapsed) }
        if (state.turn == .white ? whiteTime : blackTime) == 0 {
            let winner = state.turn.opposite
            cancelWork()
            pendingPromotion = nil
            clearSelection()
            status = state.hasMatingMaterial(winner) ? .timeout(winner: winner) : .draw("Time expired; opponent cannot checkmate")
            save()
            announce("\(status.title). \(status.detail)")
        }
    }

    struct DrawClaim {
        var reason: String
        var intendedMove: Move?
    }

    var drawClaim: DrawClaim? {
        guard hasGame, !status.isOver, isHumanTurn, pendingPromotion == nil else { return nil }
        if state.halfmoveClock >= 100 { return DrawClaim(reason: "Fifty-move rule", intendedMove: nil) }
        if positionKeys.filter({ $0 == state.positionKey }).count >= 3 {
            return DrawClaim(reason: "Threefold repetition", intendedMove: nil)
        }
        for move in state.allLegalMoves() {
            var next = state
            next.apply(move)
            if next.halfmoveClock >= 100 { return DrawClaim(reason: "Fifty-move rule", intendedMove: move) }
            if positionKeys.filter({ $0 == next.positionKey }).count >= 2 {
                return DrawClaim(reason: "Threefold repetition", intendedMove: move)
            }
        }
        return nil
    }

    var drawClaimMessage: String {
        guard let claim = drawClaim else { return "No draw can currently be claimed." }
        if let move = claim.intendedMove {
            return "\(claim.reason), declaring the intended move \(moveNotation(move)). This ends the game as a draw."
        }
        return "\(claim.reason). This ends the game as a draw."
    }

    func claimDraw() {
        updateClock()
        guard isPlaying, let claim = drawClaim else { return }
        cancelWork()
        status = .draw(claim.reason)
        clearSelection()
        hint = nil
        save()
        announce("\(status.title). \(status.detail)")
    }

    func save() {
        // Preserve an unreadable save until the player explicitly replaces or deletes it.
        guard !unreadableSave, let saveURL else { return }
        do {
            let saved = SavedGame(settings: settings, activeSettings: activeSettings, playerColor: playerColor,
                                  state: state, status: status, lastMove: lastMove,
                                  capturedByWhite: capturedByWhite, capturedByBlack: capturedByBlack,
                                  log: log, history: history, whiteTime: whiteTime, blackTime: blackTime,
                                  positionKeys: positionKeys, pendingPromotion: pendingPromotion,
                                  flipped: flipped, hasGame: hasGame)
            let data = try JSONEncoder().encode(saved)
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: saveURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            storageMessage = nil
        } catch {
            storageMessage = "Your latest progress could not be saved. Check available device storage and try again."
        }
    }

    func deleteLocalData() {
        setPlaying(false)
        cancelWork()
        do {
            if let saveURL, FileManager.default.fileExists(atPath: saveURL.path) {
                try FileManager.default.removeItem(at: saveURL)
            }
            unreadableSave = false
            settings = GameSettings()
            activeSettings = GameSettings()
            playerColor = .white
            state = ChessState.initial()
            status = .ongoing
            hasGame = false
            clearSelection()
            lastMove = nil
            hint = nil
            pendingPromotion = nil
            capturedByWhite = []
            capturedByBlack = []
            log = []
            history = []
            positionKeys = []
            whiteTime = 0
            blackTime = 0
            flipped = false
            storageMessage = nil
        } catch {
            storageMessage = "Saved data could not be deleted. Please try again."
        }
    }

    private func restore() {
        guard let saveURL, FileManager.default.fileExists(atPath: saveURL.path) else { return }
        do {
            let saved = try JSONDecoder().decode(SavedGame.self, from: Data(contentsOf: saveURL))
            guard saved.version == 1, saved.settings.isValid, saved.activeSettings.isValid,
                  saved.state.isValidSavedPosition,
                  saved.whiteTime.isFinite, saved.blackTime.isFinite,
                  saved.whiteTime >= 0, saved.blackTime >= 0,
                  saved.whiteTime <= Double(saved.activeSettings.timeControl * 60),
                  saved.blackTime <= Double(saved.activeSettings.timeControl * 60),
                  saved.history.count == saved.log.count,
                  saved.positionKeys.count == (saved.hasGame ? saved.log.count + 1 : 0),
                  saved.history.allSatisfy({
                      $0.state.isValidSavedPosition && $0.whiteTime.isFinite && $0.blackTime.isFinite
                          && $0.whiteTime >= 0 && $0.blackTime >= 0
                          && $0.whiteTime <= Double(saved.activeSettings.timeControl * 60)
                          && $0.blackTime <= Double(saved.activeSettings.timeControl * 60)
                          && ($0.lastMove.map { $0.from.valid && $0.to.valid } ?? true)
                  }),
                  saved.lastMove.map({ $0.from.valid && $0.to.valid }) ?? true else {
                throw CocoaError(.coderReadCorrupt)
            }
            settings = saved.settings
            activeSettings = saved.activeSettings
            playerColor = saved.playerColor
            state = saved.state
            status = saved.status
            lastMove = saved.lastMove
            capturedByWhite = saved.capturedByWhite
            capturedByBlack = saved.capturedByBlack
            log = saved.log
            history = saved.history
            whiteTime = saved.whiteTime
            blackTime = saved.blackTime
            positionKeys = saved.positionKeys
            pendingPromotion = saved.pendingPromotion?.filter { move in
                move.from.valid && move.to.valid && state[move.from]?.color == state.turn
                    && state.legalMoves(from: move.from).contains(move)
            }
            if pendingPromotion?.isEmpty == true { pendingPromotion = nil }
            flipped = saved.flipped
            hasGame = saved.hasGame
        } catch {
            unreadableSave = true
            storageMessage = "The saved game could not be opened. You can start a new game; the previous save has not been deleted."
        }
    }

    private func currentPositionStatus() -> GameStatus {
        let result = state.computeStatus()
        if result.isOver { return result }
        if positionKeys.filter({ $0 == state.positionKey }).count >= 5 { return .draw("Fivefold repetition") }
        return result
    }

    private func clearSelection() {
        selected = nil
        legalMoves = []
    }

    private func cancelWork() {
        generation += 1
        work?.cancel()
        work = nil
        isThinking = false
    }

    private func startComputerIfNeeded() {
        guard isPlaying, hasGame, !status.isOver, mode == .computer,
              state.turn != playerColor, !isThinking, pendingPromotion == nil else { return }
        // The computer claims an available draw instead of searching a position already drawable.
        if state.halfmoveClock >= 100 || positionKeys.filter({ $0 == state.positionKey }).count >= 3 {
            status = .draw(state.halfmoveClock >= 100 ? "Fifty-move rule" : "Threefold repetition")
            save()
            return
        }
        cancelWork()
        let currentGeneration = generation
        isThinking = true
        let snapshot = state
        let difficulty = level
        let worker = Task.detached(priority: .userInitiated) { ChessAI.bestMove(state: snapshot, level: difficulty) }
        work = worker
        let started = ContinuousClock.now
        Task { [weak self] in
            let move = await worker.value
            // Give the player a moment to see their own move land before the reply appears.
            let remaining = GameModel.computerMoveDelay - (ContinuousClock.now - started)
            if remaining > .zero { try? await Task.sleep(for: remaining) }
            guard let self, currentGeneration == self.generation, self.isPlaying else { return }
            self.isThinking = false
            self.work = nil
            if let move { self.play(move) }
        }
    }

    func moveNotation(_ move: Move) -> String {
        guard let piece = state[move.from] else { return "" }
        if piece.type == .king && abs(move.to.c - move.from.c) == 2 {
            return move.to.c > move.from.c ? "O-O" : "O-O-O"
        }
        var text = piece.type.letter
        if piece.type != .pawn {
            let others = state.allLegalMoves().filter {
                $0.from != move.from && $0.to == move.to && state[$0.from]?.type == piece.type
            }
            if !others.isEmpty {
                if !others.contains(where: { $0.from.c == move.from.c }) { text += fileLetter(move.from.c) }
                else if !others.contains(where: { $0.from.r == move.from.r }) { text += String(8 - move.from.r) }
                else { text += squareName(move.from) }
            }
        }
        let capture = state[move.to] != nil || (piece.type == .pawn && move.to == state.enPassant && move.from.c != move.to.c)
        if capture {
            if piece.type == .pawn { text += fileLetter(move.from.c) }
            text += "x"
        }
        text += squareName(move.to)
        if let promotion = move.promotion { text += "=" + promotion.letter }
        return text
    }

    private func announce(_ message: String) {
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

/// All windows show one shared game. Scene activity controls playback collectively,
/// so closing or backgrounding one window cannot pause another active window.
@MainActor @Observable
final class AppSession {
    let game: GameModel
    let journey: JourneyStore
    var inGame = false {
        didSet { updatePlayback() }
    }

    @ObservationIgnored private var activeScenes: Set<UUID> = []

    init(game: GameModel? = nil, journey: JourneyStore? = nil) {
        self.game = game ?? GameModel()
        self.journey = journey ?? JourneyStore()
    }

    func setSceneActive(_ active: Bool, id: UUID) {
        if active { activeScenes.insert(id) }
        else { activeScenes.remove(id) }
        updatePlayback()
    }

    private func updatePlayback() {
        game.setPlaying(inGame && !activeScenes.isEmpty)
    }
}

extension ChessState {
    nonisolated var isValidSavedPosition: Bool {
        guard board.count == 8, board.allSatisfy({ $0.count == 8 }), halfmoveClock >= 0 else { return false }
        let pieces = board.flatMap { $0 }.compactMap { $0 }
        guard !board[0].contains(where: { $0?.type == .pawn }),
              !board[7].contains(where: { $0?.type == .pawn }) else { return false }
        return pieces.filter({ $0.type == .king && $0.color == .white }).count == 1
            && pieces.filter({ $0.type == .king && $0.color == .black }).count == 1
            && Set(pieces.map(\.id)).count == pieces.count
            && (enPassant.map { $0.valid && ($0.r == 2 || $0.r == 5) } ?? true)
    }
}
