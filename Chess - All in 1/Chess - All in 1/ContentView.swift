import SwiftUI
import UIKit
import Combine

// MARK: - Core Models

nonisolated enum PieceColor: Sendable {
    case white, black
    var opposite: PieceColor { self == .white ? .black : .white }
    var name: String { self == .white ? "White" : "Black" }
}

nonisolated enum PieceType: Sendable {
    case king, queen, rook, bishop, knight, pawn

    var value: Int {
        switch self {
        case .pawn: 100
        case .knight: 320
        case .bishop: 330
        case .rook: 500
        case .queen: 900
        case .king: 0
        }
    }
    var points: Int {
        switch self {
        case .pawn: 1
        case .knight, .bishop: 3
        case .rook: 5
        case .queen: 9
        case .king: 0
        }
    }
    var letter: String {
        switch self {
        case .king: "K"
        case .queen: "Q"
        case .rook: "R"
        case .bishop: "B"
        case .knight: "N"
        case .pawn: ""
        }
    }
    var glyph: String {
        switch self {
        case .king: "\u{265A}\u{FE0E}"
        case .queen: "\u{265B}\u{FE0E}"
        case .rook: "\u{265C}\u{FE0E}"
        case .bishop: "\u{265D}\u{FE0E}"
        case .knight: "\u{265E}\u{FE0E}"
        case .pawn: "\u{265F}\u{FE0E}"
        }
    }
}

nonisolated struct Piece: Identifiable, Sendable {
    let id = UUID()
    var type: PieceType
    var color: PieceColor
    var hasMoved = false
}

nonisolated struct Pos: Hashable, Sendable {
    var r: Int
    var c: Int
    var valid: Bool { (0..<8).contains(r) && (0..<8).contains(c) }
}

nonisolated struct Move: Hashable, Sendable {
    let from: Pos
    let to: Pos
    var promotion: PieceType? = nil
}

nonisolated enum GameStatus: Equatable, Sendable {
    case ongoing
    case check(PieceColor)
    case checkmate(winner: PieceColor)
    case stalemate
    case draw(String)
    case timeout(winner: PieceColor)
    case resigned(winner: PieceColor)

    var isOver: Bool {
        switch self {
        case .ongoing, .check: return false
        default: return true
        }
    }
    var title: String {
        switch self {
        case .checkmate: return "Checkmate"
        case .stalemate, .draw: return "Draw"
        case .timeout: return "Time Out"
        case .resigned: return "Resignation"
        case .check: return "Check"
        case .ongoing: return ""
        }
    }
    var detail: String {
        switch self {
        case .checkmate(let w), .timeout(let w), .resigned(let w): return "\(w.name) wins"
        case .stalemate: return "Stalemate"
        case .draw(let reason): return reason
        default: return ""
        }
    }
}

nonisolated func fileLetter(_ c: Int) -> String { String(Array("abcdefgh")[c]) }
nonisolated func squareName(_ p: Pos) -> String { fileLetter(p.c) + String(8 - p.r) }

// MARK: - Chess Engine (rules)

nonisolated struct ChessState: Sendable {
    var board: [[Piece?]] = Array(repeating: Array(repeating: nil, count: 8), count: 8)
    var turn: PieceColor = .white
    var enPassant: Pos? = nil
    var halfmoveClock = 0

    static let knightOffsets: [(Int, Int)] = [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)]

    subscript(p: Pos) -> Piece? {
        get { board[p.r][p.c] }
        set { board[p.r][p.c] = newValue }
    }

    static func initial() -> ChessState {
        var s = ChessState()
        let back: [PieceType] = [.rook, .knight, .bishop, .queen, .king, .bishop, .knight, .rook]
        for c in 0..<8 {
            s.board[0][c] = Piece(type: back[c], color: .black)
            s.board[1][c] = Piece(type: .pawn, color: .black)
            s.board[6][c] = Piece(type: .pawn, color: .white)
            s.board[7][c] = Piece(type: back[c], color: .white)
        }
        return s
    }

    func kingPos(_ color: PieceColor) -> Pos? {
        for r in 0..<8 {
            for c in 0..<8 {
                if let p = board[r][c], p.type == .king, p.color == color { return Pos(r: r, c: c) }
            }
        }
        return nil
    }

    func inCheck(_ color: PieceColor) -> Bool {
        guard let k = kingPos(color) else { return false }
        return isAttacked(k, by: color.opposite)
    }

    func isAttacked(_ p: Pos, by color: PieceColor) -> Bool {
        let dir = color == .white ? -1 : 1
        for dc in [-1, 1] {
            let a = Pos(r: p.r - dir, c: p.c + dc)
            if a.valid, let pc = self[a], pc.color == color, pc.type == .pawn { return true }
        }
        for (dr, dc) in Self.knightOffsets {
            let a = Pos(r: p.r + dr, c: p.c + dc)
            if a.valid, let pc = self[a], pc.color == color, pc.type == .knight { return true }
        }
        for dr in -1...1 {
            for dc in -1...1 where !(dr == 0 && dc == 0) {
                let a = Pos(r: p.r + dr, c: p.c + dc)
                if a.valid, let pc = self[a], pc.color == color, pc.type == .king { return true }
            }
        }
        let dirs: [(Int, Int)] = [(-1, -1), (-1, 1), (1, -1), (1, 1), (-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            let diagonal = dr != 0 && dc != 0
            var t = Pos(r: p.r + dr, c: p.c + dc)
            while t.valid {
                if let pc = self[t] {
                    if pc.color == color {
                        if pc.type == .queen || (diagonal && pc.type == .bishop) || (!diagonal && pc.type == .rook) {
                            return true
                        }
                    }
                    break
                }
                t = Pos(r: t.r + dr, c: t.c + dc)
            }
        }
        return false
    }

    func pseudoMoves(from p: Pos) -> [Move] {
        guard let piece = self[p] else { return [] }
        var out: [Move] = []
        switch piece.type {
        case .pawn:
            let dir = piece.color == .white ? -1 : 1
            let startRow = piece.color == .white ? 6 : 1
            let promoRow = piece.color == .white ? 0 : 7
            func addPawn(_ to: Pos) {
                if to.r == promoRow {
                    for t in [PieceType.queen, .rook, .bishop, .knight] {
                        out.append(Move(from: p, to: to, promotion: t))
                    }
                } else {
                    out.append(Move(from: p, to: to))
                }
            }
            let one = Pos(r: p.r + dir, c: p.c)
            if one.valid && self[one] == nil {
                addPawn(one)
                let two = Pos(r: p.r + 2 * dir, c: p.c)
                if p.r == startRow && self[two] == nil { out.append(Move(from: p, to: two)) }
            }
            for dc in [-1, 1] {
                let t = Pos(r: p.r + dir, c: p.c + dc)
                guard t.valid else { continue }
                if let target = self[t], target.color != piece.color {
                    addPawn(t)
                } else if t == enPassant {
                    out.append(Move(from: p, to: t))
                }
            }
        case .knight:
            for (dr, dc) in Self.knightOffsets {
                let t = Pos(r: p.r + dr, c: p.c + dc)
                if t.valid, self[t]?.color != piece.color { out.append(Move(from: p, to: t)) }
            }
        case .bishop, .rook, .queen:
            var dirs: [(Int, Int)] = []
            if piece.type != .rook { dirs += [(-1, -1), (-1, 1), (1, -1), (1, 1)] }
            if piece.type != .bishop { dirs += [(-1, 0), (1, 0), (0, -1), (0, 1)] }
            for (dr, dc) in dirs {
                var t = Pos(r: p.r + dr, c: p.c + dc)
                while t.valid {
                    if let other = self[t] {
                        if other.color != piece.color { out.append(Move(from: p, to: t)) }
                        break
                    }
                    out.append(Move(from: p, to: t))
                    t = Pos(r: t.r + dr, c: t.c + dc)
                }
            }
        case .king:
            for dr in -1...1 {
                for dc in -1...1 where !(dr == 0 && dc == 0) {
                    let t = Pos(r: p.r + dr, c: p.c + dc)
                    if t.valid, self[t]?.color != piece.color { out.append(Move(from: p, to: t)) }
                }
            }
            let opp = piece.color.opposite
            if !piece.hasMoved && !isAttacked(p, by: opp) {
                let r = p.r
                if let rook = self[Pos(r: r, c: 7)], rook.type == .rook, rook.color == piece.color, !rook.hasMoved,
                   self[Pos(r: r, c: 5)] == nil, self[Pos(r: r, c: 6)] == nil,
                   !isAttacked(Pos(r: r, c: 5), by: opp), !isAttacked(Pos(r: r, c: 6), by: opp) {
                    out.append(Move(from: p, to: Pos(r: r, c: 6)))
                }
                if let rook = self[Pos(r: r, c: 0)], rook.type == .rook, rook.color == piece.color, !rook.hasMoved,
                   self[Pos(r: r, c: 1)] == nil, self[Pos(r: r, c: 2)] == nil, self[Pos(r: r, c: 3)] == nil,
                   !isAttacked(Pos(r: r, c: 3), by: opp), !isAttacked(Pos(r: r, c: 2), by: opp) {
                    out.append(Move(from: p, to: Pos(r: r, c: 2)))
                }
            }
        }
        return out
    }

    func legalMoves(from p: Pos) -> [Move] {
        guard let piece = self[p] else { return [] }
        return pseudoMoves(from: p).filter { m in
            var s = self
            s.apply(m)
            return !s.inCheck(piece.color)
        }
    }

    func allLegalMoves() -> [Move] {
        var all: [Move] = []
        for r in 0..<8 {
            for c in 0..<8 {
                if let p = board[r][c], p.color == turn {
                    all += legalMoves(from: Pos(r: r, c: c))
                }
            }
        }
        return all
    }

    func hasAnyLegalMove() -> Bool {
        for r in 0..<8 {
            for c in 0..<8 {
                if let p = board[r][c], p.color == turn, !legalMoves(from: Pos(r: r, c: c)).isEmpty {
                    return true
                }
            }
        }
        return false
    }

    @discardableResult
    mutating func apply(_ m: Move) -> Piece? {
        guard var piece = self[m.from] else { return nil }
        var captured = self[m.to]
        if piece.type == .pawn && m.to == enPassant && captured == nil && m.from.c != m.to.c {
            let capPos = Pos(r: m.from.r, c: m.to.c)
            captured = self[capPos]
            self[capPos] = nil
        }
        if piece.type == .king && abs(m.to.c - m.from.c) == 2 {
            let rookFrom = Pos(r: m.from.r, c: m.to.c > m.from.c ? 7 : 0)
            let rookTo = Pos(r: m.from.r, c: m.to.c > m.from.c ? 5 : 3)
            var rook = self[rookFrom]
            rook?.hasMoved = true
            self[rookTo] = rook
            self[rookFrom] = nil
        }
        enPassant = nil
        if piece.type == .pawn && abs(m.to.r - m.from.r) == 2 {
            enPassant = Pos(r: (m.from.r + m.to.r) / 2, c: m.from.c)
        }
        halfmoveClock = (piece.type == .pawn || captured != nil) ? 0 : halfmoveClock + 1
        piece.hasMoved = true
        if let promo = m.promotion {
            piece = Piece(type: promo, color: piece.color, hasMoved: true)
        }
        self[m.to] = piece
        self[m.from] = nil
        turn = turn.opposite
        return captured
    }

    var insufficientMaterial: Bool {
        var minors = 0
        for row in board {
            for case let p? in row {
                switch p.type {
                case .king: break
                case .knight, .bishop: minors += 1
                default: return false
                }
            }
        }
        return minors <= 1
    }

    func computeStatus() -> GameStatus {
        let checked = inCheck(turn)
        if !hasAnyLegalMove() { return checked ? .checkmate(winner: turn.opposite) : .stalemate }
        if halfmoveClock >= 100 { return .draw("Fifty-move rule") }
        if insufficientMaterial { return .draw("Insufficient material") }
        return checked ? .check(turn) : .ongoing
    }
}

// MARK: - Computer Opponent

nonisolated enum ChessAI {
    static func evaluate(_ s: ChessState) -> Int {
        var score = 0
        for r in 0..<8 {
            for c in 0..<8 {
                guard let p = s.board[r][c] else { continue }
                var v = p.type.value
                let dist = max(abs(2 * r - 7), abs(2 * c - 7))
                switch p.type {
                case .knight, .bishop: v += (7 - dist) * 6
                case .queen: v += (7 - dist) * 2
                case .pawn:
                    let adv = p.color == .white ? (6 - r) : (r - 1)
                    v += adv * 8 + (7 - dist) * 3
                default: break
                }
                score += p.color == .white ? v : -v
            }
        }
        return score
    }

    static func orderedMoves(_ s: ChessState) -> [Move] {
        let scored = s.allLegalMoves().map { m -> (Move, Int) in
            var x = 0
            if let t = s[m.to] { x += 10 * t.type.points - (s[m.from]?.type.points ?? 0) }
            if m.promotion != nil { x += 80 }
            return (m, x)
        }
        return scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    static func search(_ s: ChessState, depth: Int, alpha: Int, beta: Int) -> Int {
        if depth == 0 { return evaluate(s) }
        var alpha = alpha
        var beta = beta
        let moves = orderedMoves(s)
        if moves.isEmpty {
            if s.inCheck(s.turn) { return s.turn == .white ? -100_000 - depth : 100_000 + depth }
            return 0
        }
        if s.turn == .white {
            var best = -10_000_000
            for m in moves {
                var n = s
                n.apply(m)
                let v = search(n, depth: depth - 1, alpha: alpha, beta: beta)
                best = max(best, v)
                alpha = max(alpha, v)
                if beta <= alpha { break }
            }
            return best
        } else {
            var best = 10_000_000
            for m in moves {
                var n = s
                n.apply(m)
                let v = search(n, depth: depth - 1, alpha: alpha, beta: beta)
                best = min(best, v)
                beta = min(beta, v)
                if beta <= alpha { break }
            }
            return best
        }
    }

    static func bestMove(state: ChessState, level: Int) -> Move? {
        let depth = max(1, min(3, level))
        let noise = level <= 1 ? 120 : (level == 2 ? 10 : 0)
        let moves = orderedMoves(state)
        guard !moves.isEmpty else { return nil }
        let white = state.turn == .white
        var best = moves[0]
        var bestScore = white ? -10_000_000 : 10_000_000
        for m in moves {
            var n = state
            n.apply(m)
            if n.inCheck(n.turn) && !n.hasAnyLegalMove() { return m }
            var v = search(n, depth: depth - 1, alpha: -1_000_000, beta: 1_000_000)
            if noise > 0 { v += Int.random(in: -noise...noise) }
            let better = white ? (v > bestScore) : (v < bestScore)
            if better {
                best = m
                bestScore = v
            }
        }
        return best
    }
}

// MARK: - Game Model

struct PlacedPiece: Identifiable {
    let id: UUID
    let pos: Pos
    let piece: Piece
}

struct BoardTheme {
    let name: String
    let light: Color
    let dark: Color
    static let all: [BoardTheme] = [
        BoardTheme(name: "Green", light: Color(red: 0.93, green: 0.93, blue: 0.82), dark: Color(red: 0.46, green: 0.59, blue: 0.34)),
        BoardTheme(name: "Wood", light: Color(red: 0.94, green: 0.85, blue: 0.71), dark: Color(red: 0.71, green: 0.53, blue: 0.39)),
        BoardTheme(name: "Ice", light: Color(red: 0.87, green: 0.89, blue: 0.90), dark: Color(red: 0.55, green: 0.64, blue: 0.68)),
        BoardTheme(name: "Violet", light: Color(red: 0.92, green: 0.90, blue: 0.96), dark: Color(red: 0.49, green: 0.39, blue: 0.67))
    ]
}

enum Palette {
    static let bg = Color(red: 0.19, green: 0.18, blue: 0.17)
    static let card = Color(red: 0.15, green: 0.14, blue: 0.13)
    static let accent = Color(red: 0.51, green: 0.71, blue: 0.30)
}

@MainActor @Observable
final class GameModel {
    enum Mode: String, CaseIterable {
        case computer = "Vs Computer"
        case twoPlayer = "Pass and Play"
    }

    struct Snapshot {
        var state: ChessState
        var lastMove: Move?
        var capW: [Piece]
        var capB: [Piece]
        var log: [String]
    }

    var state = ChessState.initial()
    var status: GameStatus = .ongoing
    var selected: Pos?
    var legalMoves: [Move] = []
    var lastMove: Move?
    var hint: Move?
    var capturedByWhite: [Piece] = []
    var capturedByBlack: [Piece] = []
    var log: [String] = []
    var history: [Snapshot] = []
    var pendingPromotion: [Move]?
    var isThinking = false
    var flipped = false

    var mode: Mode = .computer
    var level = 2
    var playerColor: PieceColor = .white
    var themeIndex = 0
    var hapticsOn = true
    var showHints = true
    var timeControl = 0
    var whiteTime = 0.0
    var blackTime = 0.0

    @ObservationIgnored private var generation = 0

    var levelName: String { ["", "Easy", "Medium", "Hard"][max(1, min(3, level))] }
    var isHumanTurn: Bool { mode == .twoPlayer || state.turn == playerColor }

    var statusText: String {
        switch status {
        case .ongoing: return isThinking ? "Thinking..." : "\(state.turn.name) to move"
        case .check(let c): return "\(c.name) is in check"
        default: return status.title
        }
    }

    var placedPieces: [PlacedPiece] {
        var out: [PlacedPiece] = []
        for r in 0..<8 {
            for c in 0..<8 {
                if let p = state.board[r][c] { out.append(PlacedPiece(id: p.id, pos: Pos(r: r, c: c), piece: p)) }
            }
        }
        return out
    }

    func isKingHighlighted(_ p: Pos) -> Bool {
        guard let piece = state[p], piece.type == .king else { return false }
        switch status {
        case .check(let c): return c == piece.color
        case .checkmate(let w): return w != piece.color
        default: return false
        }
    }

    // MARK: Actions

    func newGame() {
        generation += 1
        state = ChessState.initial()
        status = .ongoing
        selected = nil
        legalMoves = []
        lastMove = nil
        hint = nil
        capturedByWhite = []
        capturedByBlack = []
        log = []
        history = []
        pendingPromotion = nil
        isThinking = false
        flipped = (mode == .computer && playerColor == .black)
        whiteTime = Double(timeControl * 60)
        blackTime = whiteTime
        if mode == .computer && playerColor == .black { runAI() }
    }

    func tap(_ p: Pos) {
        guard !isThinking, !status.isOver, isHumanTurn, pendingPromotion == nil else { return }
        hint = nil
        if selected != nil {
            let moves = legalMoves.filter { $0.to == p }
            if !moves.isEmpty {
                if moves.count > 1 { pendingPromotion = moves } else { play(moves[0]) }
                return
            }
        }
        if let piece = state[p], piece.color == state.turn {
            selected = p
            legalMoves = state.legalMoves(from: p)
            if hapticsOn { UISelectionFeedbackGenerator().selectionChanged() }
        } else {
            selected = nil
            legalMoves = []
        }
    }

    func choosePromotion(_ type: PieceType) {
        if let m = pendingPromotion?.first(where: { $0.promotion == type }) { play(m) }
    }

    func play(_ move: Move) {
        guard let piece = state[move.from] else { return }
        history.append(Snapshot(state: state, lastMove: lastMove, capW: capturedByWhite, capB: capturedByBlack, log: log))
        var after = state
        let captured = after.apply(move)
        if let cap = captured {
            if piece.color == .white { capturedByWhite.append(cap) } else { capturedByBlack.append(cap) }
        }
        let newStatus = after.computeStatus()
        withAnimation(.easeInOut(duration: 0.22)) {
            state = after
            lastMove = move
            selected = nil
            legalMoves = []
            hint = nil
            pendingPromotion = nil
        }
        status = newStatus
        log.append(notation(move, piece: piece, captured: captured, status: newStatus))
        feedback(captured: captured != nil)
        if !status.isOver, mode == .computer, state.turn != playerColor { runAI() }
    }

    func undo() {
        guard !history.isEmpty else { return }
        generation += 1
        isThinking = false
        var snap = history.removeLast()
        if mode == .computer, !history.isEmpty, snap.state.turn != playerColor {
            snap = history.removeLast()
        }
        withAnimation(.easeInOut(duration: 0.22)) {
            state = snap.state
            lastMove = snap.lastMove
            capturedByWhite = snap.capW
            capturedByBlack = snap.capB
            log = snap.log
            selected = nil
            legalMoves = []
            hint = nil
            pendingPromotion = nil
        }
        status = state.computeStatus()
        if mode == .computer, state.turn != playerColor, !status.isOver { runAI() }
    }

    func resign() {
        guard !status.isOver else { return }
        let loser = mode == .computer ? playerColor : state.turn
        generation += 1
        isThinking = false
        status = .resigned(winner: loser.opposite)
    }

    func requestHint() {
        guard !isThinking, !status.isOver, isHumanTurn else { return }
        generation += 1
        let gen = generation
        isThinking = true
        let snapshot = state
        Task {
            let move = await Task.detached(priority: .userInitiated) {
                ChessAI.bestMove(state: snapshot, level: 3)
            }.value
            guard gen == generation else { return }
            isThinking = false
            withAnimation { hint = move }
        }
    }

    func tick(_ dt: Double) {
        guard timeControl > 0, !status.isOver, !history.isEmpty, pendingPromotion == nil else { return }
        if state.turn == .white {
            whiteTime -= dt
            if whiteTime <= 0 { whiteTime = 0; flag(.black) }
        } else {
            blackTime -= dt
            if blackTime <= 0 { blackTime = 0; flag(.white) }
        }
    }

    private func flag(_ winner: PieceColor) {
        generation += 1
        isThinking = false
        status = .timeout(winner: winner)
        if hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    }

    private func runAI() {
        generation += 1
        let gen = generation
        isThinking = true
        let snapshot = state
        let lvl = level
        Task {
            let start = Date()
            let move = await Task.detached(priority: .userInitiated) {
                ChessAI.bestMove(state: snapshot, level: lvl)
            }.value
            let elapsed = Date().timeIntervalSince(start)
            if elapsed < 0.45 {
                try? await Task.sleep(for: .milliseconds(Int((0.45 - elapsed) * 1000)))
            }
            guard gen == generation, let move else { return }
            isThinking = false
            play(move)
        }
    }

    private func notation(_ m: Move, piece: Piece, captured: Piece?, status: GameStatus) -> String {
        var s = ""
        if piece.type == .king && abs(m.to.c - m.from.c) == 2 {
            s = m.to.c > m.from.c ? "O-O" : "O-O-O"
        } else {
            s += piece.type.letter
            if captured != nil {
                if piece.type == .pawn { s += fileLetter(m.from.c) }
                s += "x"
            }
            s += squareName(m.to)
            if let p = m.promotion { s += "=" + p.letter }
        }
        switch status {
        case .check: s += "+"
        case .checkmate: s += "#"
        default: break
        }
        return s
    }

    private func feedback(captured: Bool) {
        guard hapticsOn else { return }
        switch status {
        case .checkmate, .stalemate, .draw:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .check:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        default:
            UIImpactFeedbackGenerator(style: captured ? .medium : .light).impactOccurred()
        }
    }
}

// MARK: - Root

struct ContentView: View {
    @State private var game = GameModel()
    @State private var inGame = false

    var body: some View {
        ZStack {
            if inGame {
                GameView(game: game) {
                    withAnimation(.easeInOut) { inGame = false }
                }
                .transition(.move(edge: .trailing))
            } else {
                HomeView(
                    game: game,
                    canResume: !game.history.isEmpty && !game.status.isOver,
                    onResume: { withAnimation(.easeInOut) { inGame = true } },
                    onStart: {
                        game.newGame()
                        withAnimation(.easeInOut) { inGame = true }
                    }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Home Screen

struct HomeView: View {
    @Bindable var game: GameModel
    var canResume: Bool
    var onResume: () -> Void
    var onStart: () -> Void
    @State private var colorChoice = 0

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    header

                    Spacer(minLength: 16)

                    settingsCard

                    Spacer(minLength: 16)

                    buttons
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.bg.ignoresSafeArea())
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(PieceType.knight.glyph)
                .font(.system(size: 84))
                .foregroundStyle(Palette.accent)
            Text("Grandmaster")
                .font(.system(size: 38, weight: .heavy, design: .rounded))
            Text("Play. Learn. Win.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var settingsCard: some View {
        VStack(spacing: 22) {
            Picker("Mode", selection: $game.mode) {
                ForEach(GameModel.Mode.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.large)

            if game.mode == .computer {
                row("Level") {
                    Picker("Level", selection: $game.level) {
                        Text("Easy").tag(1)
                        Text("Medium").tag(2)
                        Text("Hard").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                }
                row("Play as") {
                    Picker("Color", selection: $colorChoice) {
                        Text("White").tag(0)
                        Text("Black").tag(1)
                        Text("Random").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                }
            }

            row("Clock") {
                Picker("Time", selection: $game.timeControl) {
                    Text("None").tag(0)
                    Text("3 min").tag(3)
                    Text("5 min").tag(5)
                    Text("10 min").tag(10)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
            }

            row("Theme") {
                HStack(spacing: 12) {
                    ForEach(BoardTheme.all.indices, id: \.self) { i in
                        let t = BoardTheme.all[i]
                        Button {
                            game.themeIndex = i
                        } label: {
                            HStack(spacing: 0) {
                                Rectangle().fill(t.light)
                                Rectangle().fill(t.dark)
                            }
                            .frame(height: 38)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(game.themeIndex == i ? Palette.accent : Color.clear, lineWidth: 3)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(spacing: 12) {
                Toggle("Haptic feedback", isOn: $game.hapticsOn)
                Toggle("Show legal moves", isOn: $game.showHints)
            }
            .font(.body)
            .tint(Palette.accent)
        }
        .padding(18)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            if canResume {
                Button(action: onResume) {
                    Text("Resume Game")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.accent, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }

            Button {
                switch colorChoice {
                case 0: game.playerColor = .white
                case 1: game.playerColor = .black
                default: game.playerColor = Bool.random() ? .white : .black
                }
                onStart()
            } label: {
                Text("Start New Game")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            content()
        }
    }
}

// MARK: - Game Screen

struct GameView: View {
    @Bindable var game: GameModel
    var onExit: () -> Void
    @State private var showMenu = false
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 8) {
            header
            PlayerBar(game: game, color: game.flipped ? .white : .black)
            BoardView(game: game)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    ZStack {
                        if game.pendingPromotion != nil { promotionPicker }
                        if game.status.isOver { gameOverCard }
                    }
                }
            PlayerBar(game: game, color: game.flipped ? .black : .white)
            MoveStrip(log: game.log)
            toolbar
        }
        .padding(.horizontal, 10)
        .background(Palette.bg.ignoresSafeArea())
        .onReceive(timer) { _ in game.tick(0.1) }
        .confirmationDialog("Game Menu", isPresented: $showMenu, titleVisibility: .visible) {
            Button("Resign", role: .destructive) { game.resign() }
            Button("Main Menu") { onExit() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Button(action: onExit) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 40, height: 36)
            }
            .foregroundStyle(.white)
            Spacer()
            Text(game.statusText)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.1)))
            Spacer()
            Color.clear.frame(width: 40, height: 36)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            toolButton("line.3.horizontal", "Menu") { showMenu = true }
            toolButton("arrow.uturn.backward", "Undo", disabled: game.history.isEmpty) { game.undo() }
            toolButton("lightbulb", "Hint", disabled: game.isThinking || game.status.isOver || !game.isHumanTurn) { game.requestHint() }
            toolButton("arrow.triangle.2.circlepath", "Flip") { withAnimation(.easeInOut) { game.flipped.toggle() } }
            toolButton("plus", "New") { game.newGame() }
        }
        .padding(.bottom, 4)
    }

    private func toolButton(_ icon: String, _ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .foregroundStyle(.white)
    }

    private var gameOverCard: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(spacing: 12) {
                Text(game.status.title).font(.title.bold())
                Text(game.status.detail).font(.headline).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Button { game.newGame() } label: {
                        Text("Rematch")
                            .font(.headline)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Palette.accent, in: Capsule())
                    }
                    Button(action: onExit) {
                        Text("Menu")
                            .font(.headline)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.15), in: Capsule())
                    }
                }
                .foregroundStyle(.white)
            }
            .padding(24)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
            .shadow(radius: 20)
        }
        .transition(.opacity)
    }

    private var promotionPicker: some View {
        ZStack {
            Color.black.opacity(0.5)
                .onTapGesture { game.pendingPromotion = nil }
            VStack(spacing: 12) {
                Text("Promote to").font(.headline)
                HStack(spacing: 10) {
                    ForEach([PieceType.queen, .rook, .bishop, .knight], id: \.self) { t in
                        Button {
                            game.choosePromotion(t)
                        } label: {
                            PieceGlyph(piece: Piece(type: t, color: game.state.turn), size: 56)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
                        }
                    }
                }
            }
            .padding(18)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

// MARK: - Player Bar

struct PlayerBar: View {
    @Bindable var game: GameModel
    let color: PieceColor

    private var name: String {
        game.mode == .computer ? (color == game.playerColor ? "You" : "Computer") : color.name
    }
    private var captured: [Piece] {
        (color == .white ? game.capturedByWhite : game.capturedByBlack).sorted { $0.type.points > $1.type.points }
    }
    private var advantage: Int {
        let w = game.capturedByWhite.reduce(0) { $0 + $1.type.points }
        let b = game.capturedByBlack.reduce(0) { $0 + $1.type.points }
        return color == .white ? w - b : b - w
    }
    private var time: Double { color == .white ? game.whiteTime : game.blackTime }
    private var active: Bool { game.state.turn == color && !game.status.isOver }
    private var isAI: Bool { game.mode == .computer && color != game.playerColor }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(color == .white ? Color.white : Color(white: 0.1))
                Text(PieceType.king.glyph)
                    .font(.system(size: 22))
                    .foregroundStyle(color == .white ? Color.black : Color.white)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.subheadline.weight(.semibold))
                    if isAI {
                        Text(game.levelName)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                    if game.isThinking && isAI { ProgressView().controlSize(.mini) }
                }
                HStack(spacing: -5) {
                    ForEach(captured) { p in
                        Text(p.type.glyph)
                            .font(.system(size: 17))
                            .foregroundStyle(p.color == .white ? Color.white : Color(white: 0.6))
                    }
                    if advantage > 0 {
                        Text("+\(advantage)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 10)
                    }
                }
                .frame(height: 20)
            }
            Spacer()
            if game.timeControl > 0 {
                let t = max(0, Int(ceil(time)))
                Text(String(format: "%d:%02d", t / 60, t % 60))
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(active ? (t < 10 ? Color.red : Color.black) : Color.white.opacity(0.7))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(active ? Color.white.opacity(0.95) : Color.white.opacity(0.1)))
            }
        }
        .frame(height: 44)
    }
}

// MARK: - Move List

struct MoveStrip: View {
    let log: [String]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(stride(from: 0, to: log.count, by: 2)), id: \.self) { i in
                        Text("\(i / 2 + 1). \(log[i]) \(i + 1 < log.count ? log[i + 1] : "")")
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .id(i)
                    }
                    if log.isEmpty {
                        Text("Make your first move")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 34)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 10))
            .onChange(of: log.count) { _, _ in
                let last = ((log.count - 1) / 2) * 2
                withAnimation { proxy.scrollTo(last, anchor: .trailing) }
            }
        }
    }
}

// MARK: - Board

struct PieceGlyph: View {
    let piece: Piece
    let size: CGFloat

    var body: some View {
        Text(piece.type.glyph)
            .font(.system(size: size * 0.84))
            .lineLimit(1)
            .foregroundStyle(piece.color == .white ? Color.white : Color(red: 0.10, green: 0.10, blue: 0.11))
            .shadow(color: piece.color == .white ? Color.black.opacity(0.9) : Color.white.opacity(0.3), radius: 0.7)
            .shadow(color: Color.black.opacity(0.35), radius: 2, y: 2)
            .frame(width: size, height: size)
    }
}

struct BoardView: View {
    @Bindable var game: GameModel

    private func logical(_ dr: Int, _ dc: Int) -> Pos {
        game.flipped ? Pos(r: 7 - dr, c: 7 - dc) : Pos(r: dr, c: dc)
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let sq = size / 8
            let theme = BoardTheme.all[game.themeIndex]
            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { dr in
                        HStack(spacing: 0) {
                            ForEach(0..<8, id: \.self) { dc in
                                squareView(pos: logical(dr, dc), dr: dr, dc: dc, sq: sq, theme: theme)
                            }
                        }
                    }
                }
                ZStack {
                    ForEach(game.placedPieces) { item in
                        let dr = game.flipped ? 7 - item.pos.r : item.pos.r
                        let dc = game.flipped ? 7 - item.pos.c : item.pos.c
                        PieceGlyph(piece: item.piece, size: sq)
                            .position(x: (CGFloat(dc) + 0.5) * sq, y: (CGFloat(dr) + 0.5) * sq)
                            .transition(.opacity)
                    }
                }
                .frame(width: size, height: size)
                .allowsHitTesting(false)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    @ViewBuilder
    private func squareView(pos: Pos, dr: Int, dc: Int, sq: CGFloat, theme: BoardTheme) -> some View {
        let isLight = (pos.r + pos.c) % 2 == 0
        ZStack {
            Rectangle().fill(isLight ? theme.light : theme.dark)
            if let lm = game.lastMove, lm.from == pos || lm.to == pos {
                Rectangle().fill(Color.yellow.opacity(0.38))
            }
            if game.selected == pos {
                Rectangle().fill(Color.yellow.opacity(0.5))
            }
            if let h = game.hint, h.from == pos || h.to == pos {
                Rectangle().fill(Color.blue.opacity(0.45))
            }
            if game.isKingHighlighted(pos) {
                Rectangle().fill(
                    RadialGradient(colors: [Color.red, Color.red.opacity(0)], center: .center, startRadius: 0, endRadius: sq * 0.7)
                )
            }
            if dc == 0 {
                Text("\(8 - pos.r)")
                    .font(.system(size: sq * 0.2, weight: .bold))
                    .foregroundStyle(isLight ? theme.dark : theme.light)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(2)
            }
            if dr == 7 {
                Text(fileLetter(pos.c))
                    .font(.system(size: sq * 0.2, weight: .bold))
                    .foregroundStyle(isLight ? theme.dark : theme.light)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(2)
            }
            if game.showHints, game.legalMoves.contains(where: { $0.to == pos }) {
                if game.state[pos] != nil {
                    Circle()
                        .stroke(Color.black.opacity(0.28), lineWidth: sq * 0.09)
                        .padding(sq * 0.04)
                } else {
                    Circle()
                        .fill(Color.black.opacity(0.22))
                        .frame(width: sq * 0.3, height: sq * 0.3)
                }
            }
        }
        .frame(width: sq, height: sq)
        .contentShape(Rectangle())
        .onTapGesture { game.tap(pos) }
    }
}

#Preview {
    ContentView()
}
