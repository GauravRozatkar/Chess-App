import Foundation

nonisolated enum LearningConcept: String, CaseIterable, Identifiable, Codable, Sendable {
    case hanging, forks, pins, safety, mate
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .hanging: "Spot free pieces"
        case .forks: "Find knight forks"
        case .pins: "Use a pin"
        case .safety: "Save a piece"
        case .mate: "Finish with mate"
        }
    }

    var symbol: String {
        switch self {
        case .hanging: "eye"
        case .forks: "arrow.triangle.branch"
        case .pins: "pin"
        case .safety: "shield"
        case .mate: "flag.checkered"
        }
    }

    var teaching: LocalizedStringResource {
        switch self {
        case .hanging:
            "Before making a plan, look for a free piece. A hanging piece can be captured without an immediate recapture. Trace your piece’s path and check that your own king stays safe."
        case .forks:
            "A knight can threaten two pieces at once. A fork that checks the king is especially useful: the opponent must answer the check, leaving the other target under attack."
        case .pins:
            "Put a bishop or rook on a line through an enemy piece to its king. The piece in between is pinned: it cannot leave that line and expose its king."
        case .safety:
            "Before you attack, ask what your opponent is threatening. If one of your pieces is attacked, move it to a square the opponent does not control."
        case .mate:
            "Checkmate means the king is in check with no legal escape. Your king helps by controlling nearby squares while your queen or rook delivers the check."
        }
    }

    var notice: LocalizedStringResource {
        switch self {
        case .hanging: "Notice: find the enemy piece named in the goal. Is anything defending its square?"
        case .forks: "Notice: find the enemy king and the other valuable piece. Look for a knight square that attacks both."
        case .pins: "Notice: look for an enemy piece with its king behind it on the same line."
        case .safety: "Notice: trace the enemy piece’s attacks. Which of your pieces is in danger?"
        case .mate: "Notice: look at every escape square around the enemy king."
        }
    }

    var understand: LocalizedStringResource {
        switch self {
        case .hanging: "Understand: the outlined piece can reach the target. Capturing it gains material without allowing a recapture."
        case .forks: "Understand: the outlined knight can give check and attack the other target with the same move."
        case .pins: "Understand: move the outlined sliding piece onto a line through the target to its king. Leave the target between them."
        case .safety: "Understand: move the outlined piece off the attack. Check its destination against every opposing piece."
        case .mate: "Understand: the outlined piece gives the final check. Your king covers the escape squares the checking piece cannot."
        }
    }

    var success: LocalizedStringResource {
        switch self {
        case .hanging: "You captured the undefended piece. Keep scanning for free material before committing to a longer plan."
        case .forks: "One knight move, two threats. The king is in check and the other target is attacked."
        case .pins: "The enemy piece is now pinned to its king. It cannot move off that line and leave its king in check."
        case .safety: "Your piece is safe on its new square. Checking your opponent’s threats can prevent a needless loss."
        case .mate: "Checkmate. The king is attacked, and every legal escape is covered."
        }
    }

    var retry: LocalizedStringResource {
        switch self {
        case .hanging: "That move is legal, but it does not capture the undefended target. The position is unchanged; try again."
        case .forks: "That move does not fork the king and the other target with your knight. Try a different knight square."
        case .pins: "That move does not put the target between your sliding piece and its king. Look for the full line."
        case .safety: "That does not move the threatened piece to safety. Check which squares the opponent controls."
        case .mate: "That move is not checkmate. The opponent still has an answer. Look again at the king’s escape squares."
        }
    }
}

nonisolated enum LessonGoal: Equatable, Sendable {
    case capture(Pos)
    case fork(Pos)
    case pin(Pos)
    case escape(Pos)
    case mate

    var focus: Pos? {
        switch self {
        case .capture(let square), .fork(let square), .pin(let square), .escape(let square): square
        case .mate: nil
        }
    }

    func transformed(_ transform: PositionTransform) -> LessonGoal {
        switch self {
        case .capture(let square): .capture(transform.position(square))
        case .fork(let square): .fork(transform.position(square))
        case .pin(let square): .pin(transform.position(square))
        case .escape(let square): .escape(transform.position(square))
        case .mate: .mate
        }
    }

    /// Accept every legal move meeting the stated goal, rather than one arbitrary answer.
    func accepts(_ move: Move, in state: ChessState) -> Bool {
        guard move.from.valid, move.to.valid,
              let piece = state[move.from], piece.color == state.turn,
              state.legalMoves(from: move.from).contains(move) else { return false }
        var after = state
        let captured = after.apply(move)
        switch self {
        case .capture(let target):
            return move.to == target && captured?.color == state.turn.opposite
                && captured?.type != .king && !after.isAttacked(target, by: state.turn.opposite)
        case .fork(let target):
            guard piece.type == .knight, let king = after.kingPos(state.turn.opposite),
                  after[target]?.color == state.turn.opposite else { return false }
            let attacked = Set(after.pseudoMoves(from: move.to).map(\.to))
            return attacked.contains(king) && attacked.contains(target)
        case .pin(let target):
            guard [.bishop, .rook, .queen].contains(piece.type),
                  after[target]?.color == state.turn.opposite,
                  after[target]?.type != .king,
                  let king = after.kingPos(state.turn.opposite) else { return false }
            let dr = target.r - move.to.r
            let dc = target.c - move.to.c
            guard (dr == 0 || dc == 0 || abs(dr) == abs(dc)), dr != 0 || dc != 0 else { return false }
            if piece.type == .bishop && (dr == 0 || dc == 0) { return false }
            if piece.type == .rook && dr != 0 && dc != 0 { return false }
            let stepR = dr.signum()
            let stepC = dc.signum()
            var square = Pos(r: move.to.r + stepR, c: move.to.c + stepC)
            var foundTarget = false
            while square.valid {
                if after[square] != nil {
                    if !foundTarget {
                        guard square == target else { return false }
                        foundTarget = true
                    } else {
                        return square == king
                    }
                }
                square = Pos(r: square.r + stepR, c: square.c + stepC)
            }
            return false
        case .escape(let threatened):
            return move.from == threatened && state.isAttacked(threatened, by: state.turn.opposite)
                && !after.isAttacked(move.to, by: state.turn.opposite)
        case .mate:
            return after.computeStatus() == .checkmate(winner: state.turn)
        }
    }
}

nonisolated enum PositionTransform: Sendable {
    case original, mirror, otherSide

    func position(_ position: Pos) -> Pos {
        switch self {
        case .original: position
        case .mirror: Pos(r: position.r, c: 7 - position.c)
        case .otherSide: Pos(r: 7 - position.r, c: 7 - position.c)
        }
    }

    func state(_ source: ChessState) -> ChessState {
        var result = ChessState()
        result.turn = self == .otherSide ? source.turn.opposite : source.turn
        for row in 0..<8 {
            for column in 0..<8 {
                let from = Pos(r: row, c: column)
                if var piece = source[from] {
                    if self == .otherSide { piece.color = piece.color.opposite }
                    result[position(from)] = piece
                }
            }
        }
        return result
    }

    func move(_ source: Move) -> Move {
        Move(from: position(source.from), to: position(source.to), promotion: source.promotion)
    }
}

nonisolated enum LessonContentError: Error {
    case invalidSquare, invalidPiece, invalidPosition, invalidSolution
}

extension Pos {
    nonisolated static func algebraic(_ text: String) throws -> Pos {
        let characters = Array(text)
        guard characters.count == 2,
              let column = Array("abcdefgh").firstIndex(of: characters[0]),
              let rank = characters[1].wholeNumberValue, (1...8).contains(rank) else {
            throw LessonContentError.invalidSquare
        }
        return Pos(r: 8 - rank, c: column)
    }
}

nonisolated struct LessonSeed: Identifiable, Sendable {
    let id: String
    let concept: LearningConcept
    let title: LocalizedStringResource
    let prompt: LocalizedStringResource
    let pieces: String
    let answer: String
    let target: String?

    func exercise(transform: PositionTransform) throws -> LessonExercise {
        var state = ChessState()
        let types: [Character: PieceType] = ["K": .king, "Q": .queen, "R": .rook, "B": .bishop, "N": .knight, "P": .pawn]
        for token in pieces.split(separator: " ") {
            let characters = Array(token)
            guard characters.count == 4, let type = types[characters[1]],
                  characters[0] == "w" || characters[0] == "b" else { throw LessonContentError.invalidPiece }
            let square = try Pos.algebraic(String(characters.suffix(2)))
            guard state[square] == nil else { throw LessonContentError.invalidPosition }
            state[square] = Piece(type: type, color: characters[0] == "w" ? .white : .black, hasMoved: true)
        }
        guard state.isValidSavedPosition, !state.inCheck(.black), !state.computeStatus().isOver else {
            throw LessonContentError.invalidPosition
        }
        let characters = Array(answer)
        guard characters.count == 4 else { throw LessonContentError.invalidSolution }
        let move = Move(from: try Pos.algebraic(String(characters.prefix(2))),
                        to: try Pos.algebraic(String(characters.suffix(2))))
        let focus = try target.map { try Pos.algebraic($0) }
        let goal: LessonGoal
        switch concept {
        case .hanging:
            guard let focus else { throw LessonContentError.invalidSquare }
            goal = .capture(focus)
        case .forks:
            guard let focus else { throw LessonContentError.invalidSquare }
            goal = .fork(focus)
        case .pins:
            guard let focus else { throw LessonContentError.invalidSquare }
            goal = .pin(focus)
        case .safety:
            guard let focus else { throw LessonContentError.invalidSquare }
            goal = .escape(focus)
        case .mate: goal = .mate
        }
        let result = LessonExercise(id: id + "-" + String(describing: transform), concept: concept,
                                    prompt: prompt, state: transform.state(state),
                                    answer: transform.move(move), goal: goal.transformed(transform))
        guard result.goal.accepts(result.answer, in: result.state) else { throw LessonContentError.invalidSolution }
        return result
    }
}

nonisolated struct LessonExercise: Identifiable, Sendable {
    let id: String
    let concept: LearningConcept
    let prompt: LocalizedStringResource
    let state: ChessState
    let answer: Move
    let goal: LessonGoal
}

nonisolated struct BreakLesson: Identifiable, Sendable {
    let id: String
    let number: Int
    let seed: LessonSeed
    let exercises: [LessonExercise]
    var title: LocalizedStringResource { seed.title }
    var concept: LearningConcept { seed.concept }
}

nonisolated enum LessonCatalog {
    // Thirty authored teaching positions. Practice revisits the same motifs from
    // mirrored and opposite-side positions to build recognition beyond one layout.
    static let seeds: [LessonSeed] = [
        .init(id: "free-rook", concept: .hanging, title: "The free rook", prompt: "Capture the undefended rook.", pieces: "wKg1 wRa1 bKg8 bRa7", answer: "a1a7", target: "a7"),
        .init(id: "long-diagonal", concept: .hanging, title: "Follow the diagonal", prompt: "Use your bishop to capture the undefended rook.", pieces: "wKg1 wBb2 bKa8 bRh8", answer: "b2h8", target: "h8"),
        .init(id: "knight-pickup", concept: .hanging, title: "A knight’s reach", prompt: "Use your knight to capture the undefended rook.", pieces: "wKg1 wNf3 bKg8 bRe5", answer: "f3e5", target: "e5"),
        .init(id: "queen-file", concept: .hanging, title: "Scan the file", prompt: "Use your queen to capture the undefended rook.", pieces: "wKg1 wQd1 bKg8 bRd6", answer: "d1d6", target: "d6"),
        .init(id: "pawn-prize", concept: .hanging, title: "Small pawn, big prize", prompt: "Your pawn can capture a queen. Find the capture.", pieces: "wKg1 wPe4 bKg8 bQd5", answer: "e4d5", target: "d5"),
        .init(id: "king-capture", concept: .hanging, title: "Use your king", prompt: "Capture the rook safely with your king.", pieces: "wKe3 bKg8 bRd4", answer: "e3d4", target: "d4"),
        .init(id: "royal-fork", concept: .forks, title: "Check and a rook", prompt: "Check the king and attack the rook with one knight move.", pieces: "wKg1 wNf5 bKe8 bRf7", answer: "f5d6", target: "f7"),
        .init(id: "corner-fork", concept: .forks, title: "Corner targets", prompt: "Fork the king and queen with your knight.", pieces: "wKg1 wNh6 bKd8 bQh8", answer: "h6f7", target: "h8"),
        .init(id: "royal-targets", concept: .forks, title: "Two big targets", prompt: "Check the king while attacking its queen.", pieces: "wKg1 wNc5 bKd8 bQf8", answer: "c5e6", target: "f8"),
        .init(id: "edge-fork", concept: .forks, title: "Find the hidden fork", prompt: "Use your knight to fork the king and rook.", pieces: "wKg1 wNe6 bKa8 bRd5", answer: "e6c7", target: "d5"),
        .init(id: "check-threat", concept: .forks, title: "Check with a threat", prompt: "Find a knight check that also attacks the queen.", pieces: "wKg1 wNh5 bKh7 bQd7", answer: "h5f6", target: "d7"),
        .init(id: "double-threat", concept: .forks, title: "Keep both threats", prompt: "Fork the king and rook. A single attack is not enough.", pieces: "wKg1 wNf4 bKf6 bRc7", answer: "f4d5", target: "c7"),
        .init(id: "bishop-line", concept: .pins, title: "The bishop’s line", prompt: "Pin the knight to its king with your bishop.", pieces: "wKg1 wBf1 bKe8 bNc6", answer: "f1b5", target: "c6"),
        .init(id: "rook-file", concept: .pins, title: "The rook’s file", prompt: "Pin the bishop to its king with your rook.", pieces: "wKg2 wRa1 bKe8 bBe5", answer: "a1e1", target: "e5"),
        .init(id: "diagonal-pin", concept: .pins, title: "Diagonal restraint", prompt: "Put your bishop on a line through the knight to its king.", pieces: "wKg1 wBc1 bKd8 bNf6", answer: "c1g5", target: "f6"),
        .init(id: "see-through", concept: .pins, title: "Look through a piece", prompt: "Pin the knight. Notice the king behind it.", pieces: "wKg1 wBd1 bKe8 bNc6", answer: "d1a4", target: "c6"),
        .init(id: "king-behind", concept: .pins, title: "Find the king behind", prompt: "Use your rook to pin the bishop to its king.", pieces: "wKg3 wRh1 bKd8 bBd5", answer: "h1d1", target: "d5"),
        .init(id: "long-pin", concept: .pins, title: "The long pin", prompt: "Pin the knight along a long diagonal.", pieces: "wKe1 wBf1 bKc8 bNf5", answer: "f1h3", target: "f5"),
        .init(id: "off-file", concept: .safety, title: "Step off the file", prompt: "Move your attacked bishop to a safe square.", pieces: "wKg1 wBc4 bKh8 bRc8", answer: "c4b5", target: "c4"),
        .init(id: "jump-clear", concept: .safety, title: "Jump out of danger", prompt: "Move your attacked knight to a safe square.", pieces: "wKg1 wNf3 bKh8 bRe3", answer: "f3h4", target: "f3"),
        .init(id: "leave-diagonal", concept: .safety, title: "Leave the diagonal", prompt: "Move your rook away from the bishop’s attack.", pieces: "wKg1 wRd2 bKh8 bBb4", answer: "d2e2", target: "d2"),
        .init(id: "respect-knight", concept: .safety, title: "Respect the knight", prompt: "Move your queen off the knight’s attack to a safe square.", pieces: "wKh1 wQd4 bKg8 bNf5", answer: "d4d2", target: "d4"),
        .init(id: "save-bishop", concept: .safety, title: "Save your bishop", prompt: "Your bishop is attacked by a knight. Move it to safety.", pieces: "wKg1 wBc3 bKh7 bNe4", answer: "c3b4", target: "c3"),
        .init(id: "before-loss", concept: .safety, title: "Move before losing", prompt: "Move your rook away from the bishop to a safe square.", pieces: "wKh1 wRh4 bKg8 bBe7", answer: "h4a4", target: "h4"),
        .init(id: "queen-king", concept: .mate, title: "Queen and king", prompt: "Deliver checkmate in one move.", pieces: "wKf6 wQg6 bKh8", answer: "g6g7", target: nil),
        .init(id: "close-corner", concept: .mate, title: "Close the corner", prompt: "Use your queen and king to checkmate in one move.", pieces: "wKf6 wQe7 bKh8", answer: "e7g7", target: nil),
        .init(id: "rook-edge", concept: .mate, title: "Rook on the edge", prompt: "Your king covers the escape squares. Find the rook checkmate.", pieces: "wKf7 wRa1 bKh8", answer: "a1h1", target: nil),
        .init(id: "back-rank", concept: .mate, title: "The final rank", prompt: "Find the rook move that leaves the enemy king no escape.", pieces: "wKg6 wRa1 bKh8", answer: "a1a8", target: nil),
        .init(id: "mirror-mate", concept: .mate, title: "See the pattern again", prompt: "Deliver checkmate with your queen.", pieces: "wKc6 wQb6 bKa8", answer: "b6b7", target: nil),
        .init(id: "rook-teamwork", concept: .mate, title: "Rook teamwork", prompt: "Finish with a rook checkmate supported by your king.", pieces: "wKc7 wRh1 bKa8", answer: "h1a1", target: nil)
    ]

    /// Catalog failures are surfaced to the UI and tests; invalid lessons are never silently skipped.
    static func makeLessons() throws -> [BreakLesson] {
        try seeds.enumerated().map { index, seed in
            let chapter = seeds.filter { $0.concept == seed.concept }
            guard let localIndex = chapter.firstIndex(where: { $0.id == seed.id }) else {
                throw LessonContentError.invalidPosition
            }
            return BreakLesson(id: seed.id, number: index + 1, seed: seed, exercises: [
                try seed.exercise(transform: .original),
                try chapter[(localIndex + 1) % chapter.count].exercise(transform: .mirror),
                try chapter[(localIndex + 2) % chapter.count].exercise(transform: .otherSide)
            ])
        }
    }
}
