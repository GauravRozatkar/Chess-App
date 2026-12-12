import Foundation

// MARK: - Core Models

nonisolated enum PieceColor: String, Codable, Sendable {
    case white, black
    var opposite: PieceColor { self == .white ? .black : .white }
    var name: String { self == .white ? "White" : "Black" }
}

nonisolated enum PieceType: String, Codable, Sendable {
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
    var name: String { rawValue.capitalized }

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

nonisolated struct Piece: Identifiable, Equatable, Codable, Sendable {
    var id = UUID()
    var type: PieceType
    var color: PieceColor
    var hasMoved = false
}

nonisolated struct Pos: Hashable, Codable, Sendable {
    var r: Int
    var c: Int
    var valid: Bool { (0..<8).contains(r) && (0..<8).contains(c) }
}

nonisolated struct Move: Hashable, Codable, Sendable {
    let from: Pos
    let to: Pos
    var promotion: PieceType? = nil
}

nonisolated enum GameStatus: Equatable, Codable, Sendable {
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

nonisolated struct ChessState: Equatable, Codable, Sendable {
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
            if !piece.hasMoved && p.c == 4 && p.r == (piece.color == .white ? 7 : 0) && !isAttacked(p, by: opp) {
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

    /// A position key includes only state that changes the set of legal moves.
    /// En passant matters only when a legal en passant capture is available.
    var positionKey: String {
        let placement = board.flatMap { $0 }.map { piece in
            guard let piece else { return "." }
            let symbol = piece.type == .pawn ? "P" : piece.type.letter
            return piece.color == .white ? symbol : symbol.lowercased()
        }.joined()
        var rights = ""
        for color in [PieceColor.white, .black] {
            let row = color == .white ? 7 : 0
            let king = self[Pos(r: row, c: 4)]
            for column in [0, 7] {
                let rook = self[Pos(r: row, c: column)]
                let allowed = king?.type == .king && king?.color == color && king?.hasMoved == false
                    && rook?.type == .rook && rook?.color == color && rook?.hasMoved == false
                rights += allowed ? "1" : "0"
            }
        }
        let ep: String
        if let target = enPassant,
           allLegalMoves().contains(where: { self[$0.from]?.type == .pawn && $0.to == target && $0.from.c != target.c }) {
            ep = squareName(target)
        } else {
            ep = "-"
        }
        return placement + turn.rawValue + rights + ep
    }

    var insufficientMaterial: Bool {
        let pieces = board.flatMap { $0 }.compactMap { $0 }.filter { $0.type != .king }
        if pieces.isEmpty { return true }
        if pieces.count == 1 { return pieces[0].type == .bishop || pieces[0].type == .knight }
        // Any number of bishops confined to the same square color cannot mate.
        guard pieces.allSatisfy({ $0.type == .bishop }) else { return false }
        let colors = Set((0..<8).flatMap { row in
            (0..<8).compactMap { column -> Int? in
                board[row][column]?.type == .bishop ? (row + column) % 2 : nil
            }
        })
        return colors.count == 1
    }

    /// Material-based timeout adjudication, including opposing pieces that can block escape.
    /// This does not attempt to solve arbitrary fortress or forced-line dead positions.
    func hasMatingMaterial(_ color: PieceColor) -> Bool {
        let pieces = board.flatMap { $0 }.compactMap { $0 }
        let own = pieces.filter { $0.color == color && $0.type != .king }
        guard !own.isEmpty else { return false }
        if own.contains(where: { $0.type == .pawn || $0.type == .rook || $0.type == .queen }) { return true }
        if own.contains(where: { $0.type == .knight }) {
            if own.count > 1 { return true }
            return pieces.contains { $0.color != color && $0.type != .king && $0.type != .queen }
        }
        // Only bishops remain on this side. Same-colored bishops cannot mate
        // unless a pawn, knight, or opposite-colored bishop can supply a blocker.
        if pieces.contains(where: { $0.type == .pawn || $0.type == .knight }) { return true }
        var bishopColors: Set<Int> = []
        for row in 0..<8 {
            for column in 0..<8 where board[row][column]?.type == .bishop {
                bishopColors.insert((row + column) % 2)
            }
        }
        return bishopColors.count > 1
    }

    func computeStatus() -> GameStatus {
        let checked = inCheck(turn)
        if !hasAnyLegalMove() { return checked ? .checkmate(winner: turn.opposite) : .stalemate }
        if halfmoveClock >= 150 { return .draw("Seventy-five-move rule") }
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
        if Task.isCancelled { return evaluate(s) }
        if s.insufficientMaterial || s.halfmoveClock >= 150 { return 0 }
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
                if Task.isCancelled { break }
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
                if Task.isCancelled { break }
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
            if Task.isCancelled { return nil }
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
