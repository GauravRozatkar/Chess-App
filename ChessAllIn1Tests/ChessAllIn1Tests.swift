import Foundation
import Testing
@testable import Chess___All_in_1

struct ChessRulesTests {
    private func position(_ pieces: [(PieceType, PieceColor, Int, Int)], turn: PieceColor = .white) -> ChessState {
        var state = ChessState()
        state.turn = turn
        for (type, color, row, column) in pieces {
            state[Pos(r: row, c: column)] = Piece(type: type, color: color)
        }
        return state
    }

    private func perft(_ state: ChessState, depth: Int) -> Int {
        if depth == 0 { return 1 }
        return state.allLegalMoves().reduce(0) { count, move in
            var next = state
            next.apply(move)
            return count + perft(next, depth: depth - 1)
        }
    }

    @Test func initialPositionMoveCounts() {
        let state = ChessState.initial()
        #expect(perft(state, depth: 1) == 20)
        #expect(perft(state, depth: 2) == 400)
        #expect(perft(state, depth: 3) == 8902)
        #expect(perft(state, depth: 4) == 197281)
    }

    @Test func castlingCannotCrossCheck() {
        var state = position([(.king, .white, 7, 4), (.rook, .white, 7, 7), (.king, .black, 0, 4)])
        let castle = Move(from: Pos(r: 7, c: 4), to: Pos(r: 7, c: 6))
        #expect(state.allLegalMoves().contains(castle))
        state[Pos(r: 0, c: 5)] = Piece(type: .rook, color: .black)
        #expect(!state.allLegalMoves().contains(castle))
        state[Pos(r: 0, c: 5)] = nil
        state[Pos(r: 7, c: 7)]?.hasMoved = true
        #expect(!state.allLegalMoves().contains(castle))
    }

    @Test func castlingMovesRook() {
        var state = position([(.king, .white, 7, 4), (.rook, .white, 7, 7), (.king, .black, 0, 4)])
        state.apply(Move(from: Pos(r: 7, c: 4), to: Pos(r: 7, c: 6)))
        #expect(state[Pos(r: 7, c: 5)]?.type == .rook)
        #expect(state[Pos(r: 7, c: 5)]?.hasMoved == true)
        #expect(state[Pos(r: 7, c: 7)] == nil)
    }

    @Test func enPassantCaptureAndExpiry() {
        var state = position([(.king, .white, 7, 4), (.king, .black, 0, 4), (.pawn, .white, 3, 4), (.pawn, .black, 1, 3)], turn: .black)
        state.apply(Move(from: Pos(r: 1, c: 3), to: Pos(r: 3, c: 3)))
        let capture = Move(from: Pos(r: 3, c: 4), to: Pos(r: 2, c: 3))
        #expect(state.allLegalMoves().contains(capture))
        var captured = state
        #expect(captured.apply(capture)?.type == .pawn)
        #expect(captured[Pos(r: 3, c: 3)] == nil)
        #expect(captured.halfmoveClock == 0)
        state.apply(Move(from: Pos(r: 7, c: 4), to: Pos(r: 7, c: 5)))
        #expect(state.enPassant == nil)
    }

    @Test func enPassantCannotExposeKing() {
        var state = position([(.king, .white, 3, 7), (.king, .black, 0, 4), (.rook, .black, 3, 0),
                              (.pawn, .white, 3, 6), (.pawn, .black, 3, 5)])
        state.enPassant = Pos(r: 2, c: 5)
        #expect(!state.allLegalMoves().contains(Move(from: Pos(r: 3, c: 6), to: Pos(r: 2, c: 5))))
    }

    @Test func promotionOffersAllFourPieces() {
        var state = position([(.king, .white, 7, 4), (.king, .black, 0, 7), (.pawn, .white, 1, 0)])
        let moves = state.legalMoves(from: Pos(r: 1, c: 0))
        #expect(Set(moves.compactMap(\.promotion)) == Set([.queen, .rook, .bishop, .knight]))
        state.apply(Move(from: Pos(r: 1, c: 0), to: Pos(r: 0, c: 0), promotion: .knight))
        #expect(state[Pos(r: 0, c: 0)]?.type == .knight)
    }

    @Test func foolsMate() {
        var state = ChessState.initial()
        for move in [
            Move(from: Pos(r: 6, c: 5), to: Pos(r: 5, c: 5)),
            Move(from: Pos(r: 1, c: 4), to: Pos(r: 3, c: 4)),
            Move(from: Pos(r: 6, c: 6), to: Pos(r: 4, c: 6)),
            Move(from: Pos(r: 0, c: 3), to: Pos(r: 4, c: 7))
        ] {
            #expect(state.allLegalMoves().contains(move))
            state.apply(move)
        }
        #expect(state.computeStatus() == .checkmate(winner: .black))
    }

    @Test func stalemateAndDeadMaterial() {
        let stalemate = position([(.king, .black, 0, 0), (.king, .white, 2, 2), (.queen, .white, 2, 1)], turn: .black)
        #expect(stalemate.computeStatus() == .stalemate)
        let bishops = position([(.king, .white, 7, 4), (.king, .black, 0, 4), (.bishop, .white, 5, 2), (.bishop, .black, 2, 5)])
        #expect(bishops.insufficientMaterial)
        let knights = position([(.king, .white, 7, 4), (.king, .black, 0, 4), (.knight, .white, 5, 2), (.knight, .white, 5, 5)])
        #expect(!knights.insufficientMaterial)
        #expect(knights.hasMatingMaterial(.white))
        #expect(!knights.hasMatingMaterial(.black))
    }

    @Test func fiftyMoveRuleIsClaimableNotAutomatic() {
        var state = ChessState.initial()
        state.halfmoveClock = 100
        #expect(state.computeStatus() == .ongoing)
        state.halfmoveClock = 150
        #expect(state.computeStatus() == .draw("Seventy-five-move rule"))
    }

    @Test func repetitionKeyExcludesIrrelevantEnPassantAndPieceIDs() {
        let first = ChessState.initial()
        #expect(first.positionKey == ChessState.initial().positionKey)
        var second = first
        second.enPassant = Pos(r: 2, c: 0)
        #expect(first.positionKey == second.positionKey)
        second[Pos(r: 7, c: 7)]?.hasMoved = true
        #expect(first.positionKey != second.positionKey)
    }

    @Test func timeoutMaterialAccountsForOpposingBlockers() {
        let bishopVsRook = position([(.king, .white, 7, 4), (.bishop, .white, 5, 2),
                                    (.king, .black, 0, 4), (.rook, .black, 0, 0)])
        #expect(!bishopVsRook.hasMatingMaterial(.white))
        #expect(bishopVsRook.hasMatingMaterial(.black))
        let bishopVsPawn = position([(.king, .white, 7, 4), (.bishop, .white, 5, 2),
                                    (.king, .black, 0, 4), (.pawn, .black, 1, 0)])
        #expect(bishopVsPawn.hasMatingMaterial(.white))
        let knightVsQueen = position([(.king, .white, 7, 4), (.knight, .white, 5, 2),
                                     (.king, .black, 0, 4), (.queen, .black, 0, 0)])
        #expect(!knightVsQueen.hasMatingMaterial(.white))
    }

    @Test func relevantEnPassantChangesRepetitionKey() {
        var state = position([(.king, .white, 7, 4), (.king, .black, 0, 4),
                              (.pawn, .white, 3, 4), (.pawn, .black, 3, 3)])
        let withoutCapture = state.positionKey
        state.enPassant = Pos(r: 2, c: 3)
        #expect(state.positionKey != withoutCapture)
    }

    @Test func corruptBoardIsRejected() {
        var state = ChessState.initial()
        state.board = []
        #expect(!state.isValidSavedPosition)
    }
}

@MainActor
struct GameModelTests {
    private func game(clock: Int = 0) -> GameModel {
        let game = GameModel(saveURL: nil)
        game.settings.mode = .twoPlayer
        game.settings.timeControl = clock
        game.newGame()
        game.setPlaying(true)
        return game
    }

    private func withPosition(_ state: ChessState, clock: Int = 0, operation: (GameModel, URL) -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("save.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var settings = GameSettings()
        settings.mode = .twoPlayer
        settings.timeControl = clock
        let saved = GameModel.SavedGame(settings: settings, activeSettings: settings, playerColor: .white,
                                       state: state, status: state.computeStatus(), lastMove: nil,
                                       capturedByWhite: [], capturedByBlack: [], log: [], history: [],
                                       whiteTime: Double(clock * 60), blackTime: Double(clock * 60),
                                       positionKeys: [state.positionKey], pendingPromotion: nil,
                                       flipped: false, hasGame: true)
        try JSONEncoder().encode(saved).write(to: url)
        let game = GameModel(saveURL: url)
        #expect(game.storageMessage == nil)
        game.setPlaying(true)
        operation(game, url)
    }

    private func knightCycle(_ game: GameModel) {
        for move in [
            Move(from: Pos(r: 7, c: 6), to: Pos(r: 5, c: 5)),
            Move(from: Pos(r: 0, c: 6), to: Pos(r: 2, c: 5)),
            Move(from: Pos(r: 5, c: 5), to: Pos(r: 7, c: 6)),
            Move(from: Pos(r: 2, c: 5), to: Pos(r: 0, c: 6))
        ] { game.play(move) }
    }

    @Test func changingDraftDoesNotChangeActiveGame() {
        let game = game(clock: 3)
        game.settings.mode = .computer
        game.settings.timeControl = 10
        game.settings.level = 3
        #expect(game.mode == .twoPlayer)
        #expect(game.timeControl == 3)
        #expect(game.level == 2)
    }

    @Test func clockChargesElapsedTimeAndPauses() {
        let game = game(clock: 3)
        game.advanceClock(by: 2.5)
        #expect(game.whiteTime <= 177.5)
        #expect(game.whiteTime > 177.4)
        game.setPlaying(false)
        let paused = game.whiteTime
        game.advanceClock(by: 100)
        #expect(game.whiteTime == paused)
        game.setPlaying(true)
        game.advanceClock(by: 200)
        #expect(game.status == .timeout(winner: .black))
    }

    @Test func undoRestoresClocksAndPosition() {
        let game = game(clock: 3)
        game.advanceClock(by: 2)
        game.play(Move(from: Pos(r: 6, c: 4), to: Pos(r: 4, c: 4)))
        let savedWhite = game.whiteTime
        game.advanceClock(by: 3)
        game.undo()
        #expect(game.state.positionKey == ChessState.initial().positionKey)
        #expect(game.whiteTime <= savedWhite)
        #expect(abs(game.whiteTime - savedWhite) < 0.1)
        #expect(game.blackTime == 180)
        #expect(game.log.isEmpty)
    }

    @Test func repetitionClaimsAndAutomaticDraw() {
        let game = game()
        knightCycle(game)
        knightCycle(game)
        #expect(game.drawClaim?.reason == "Threefold repetition")
        #expect(!game.status.isOver)
        game.claimDraw()
        #expect(game.status == .draw("Threefold repetition"))

        let automatic = self.game()
        for _ in 0..<4 { knightCycle(automatic) }
        #expect(automatic.status == .draw("Fivefold repetition"))
    }

    @Test func invalidMoveDoesNotChangeBoard() {
        let game = game()
        let key = game.state.positionKey
        game.play(Move(from: Pos(r: 6, c: 4), to: Pos(r: 3, c: 4)))
        #expect(game.state.positionKey == key)
        #expect(game.history.isEmpty)
    }

    @Test(arguments: [10, 30, 60, 480])
    func longClocksStartFullAndSurviveRelaunch(minutes: Int) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("save.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let game = GameModel(saveURL: url)
        game.settings.mode = .twoPlayer
        game.settings.timeControl = minutes
        game.newGame()
        #expect(game.whiteTime == Double(minutes * 60))
        game.setPlaying(true)
        game.play(Move(from: Pos(r: 6, c: 4), to: Pos(r: 4, c: 4)))
        game.setPlaying(false)
        let restored = GameModel(saveURL: url)
        #expect(restored.timeControl == minutes)
        #expect(restored.log == ["e4"])
    }

    @Test func clockNamesReadNaturally() {
        #expect(GameSettings.clockName(0) == "No clock")
        #expect(GameSettings.clockName(10) == "10 minutes")
        #expect(GameSettings.clockName(60) == "1 hour")
        #expect(GameSettings.clockName(480) == "8 hours")
    }

    @Test func gameAndPreferencesSurviveRelaunch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("save.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let game = GameModel(saveURL: url)
        game.settings.mode = .twoPlayer
        game.settings.themeIndex = 2
        game.settings.timeControl = 5
        game.newGame()
        game.setPlaying(true)
        game.play(Move(from: Pos(r: 6, c: 4), to: Pos(r: 4, c: 4)))
        game.setPlaying(false)
        #expect(FileManager.default.fileExists(atPath: url.path))
        let restored = GameModel(saveURL: url)
        #expect(restored.state == game.state)
        #expect(restored.log == ["e4"])
        #expect(restored.settings.themeIndex == 2)
        #expect(restored.canResume)
        #expect(!restored.isPlaying)
        #expect(restored.whiteTime == game.whiteTime)
        restored.deleteLocalData()
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(!restored.canResume)
        #expect(restored.settings == GameSettings())
    }

    @Test func computerWorkCannotPlayAfterPause() async throws {
        let game = GameModel(saveURL: nil)
        game.settings.colorChoice = 1
        game.newGame()
        game.setPlaying(true)
        game.setPlaying(false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(game.state.positionKey == ChessState.initial().positionKey)
        #expect(game.log.isEmpty)
        #expect(!game.isThinking)
    }

    @Test func promotionClockRunsAndChoiceSurvivesRelaunch() throws {
        var state = ChessState()
        state[Pos(r: 7, c: 4)] = Piece(type: .king, color: .white)
        state[Pos(r: 0, c: 7)] = Piece(type: .king, color: .black)
        state[Pos(r: 1, c: 0)] = Piece(type: .pawn, color: .white)
        try withPosition(state, clock: 3) { game, url in
            game.tap(Pos(r: 1, c: 0))
            game.tap(Pos(r: 0, c: 0))
            #expect(game.pendingPromotion?.count == 4)
            let before = game.whiteTime
            game.advanceClock(by: 5)
            #expect(game.whiteTime <= before - 5)
            game.setPlaying(false)
            let restored = GameModel(saveURL: url)
            #expect(restored.pendingPromotion?.count == 4)
            #expect(restored.whiteTime == game.whiteTime)
            restored.setPlaying(true)
            restored.choosePromotion(.knight)
            #expect(restored.state[Pos(r: 0, c: 0)]?.type == .knight)
            #expect(restored.pendingPromotion == nil)
            #expect(restored.log == ["a8=N"])
        }
    }

    @Test func ambiguousMoveNotationUsesFileAndRank() throws {
        var state = ChessState()
        state[Pos(r: 7, c: 7)] = Piece(type: .king, color: .white)
        state[Pos(r: 0, c: 7)] = Piece(type: .king, color: .black)
        state[Pos(r: 7, c: 1)] = Piece(type: .knight, color: .white)
        state[Pos(r: 7, c: 5)] = Piece(type: .knight, color: .white)
        try withPosition(state) { game, _ in
            #expect(game.moveNotation(Move(from: Pos(r: 7, c: 1), to: Pos(r: 6, c: 3))) == "Nbd2")
        }
        state[Pos(r: 7, c: 1)] = nil
        state[Pos(r: 7, c: 5)] = nil
        state[Pos(r: 7, c: 0)] = Piece(type: .rook, color: .white)
        state[Pos(r: 5, c: 0)] = Piece(type: .rook, color: .white)
        try withPosition(state) { game, _ in
            #expect(game.moveNotation(Move(from: Pos(r: 7, c: 0), to: Pos(r: 6, c: 0))) == "R1a2")
        }
    }

    @Test func timeoutAgainstBareKingIsDraw() throws {
        var state = ChessState()
        state[Pos(r: 7, c: 4)] = Piece(type: .king, color: .white)
        state[Pos(r: 0, c: 4)] = Piece(type: .king, color: .black)
        state[Pos(r: 7, c: 0)] = Piece(type: .rook, color: .white)
        try withPosition(state, clock: 3) { game, url in
            game.advanceClock(by: 200)
            #expect(game.status == .draw("Time expired; opponent cannot checkmate"))
        }
    }

    @Test func intendedFiftyMoveClaimIsAvailable() throws {
        var state = ChessState.initial()
        state.halfmoveClock = 99
        try withPosition(state) { game, _ in
            #expect(game.drawClaim?.intendedMove != nil)
            #expect(game.drawClaim?.reason == "Fifty-move rule")
            game.claimDraw()
            #expect(game.status == .draw("Fifty-move rule"))
            #expect(game.log.isEmpty)
        }
    }

    @Test func multipleScenesSharePlaybackWithoutPausingActiveWindow() {
        let game = game(clock: 3)
        game.setPlaying(false)
        let session = AppSession(game: game)
        let first = UUID()
        let second = UUID()
        session.setSceneActive(true, id: first)
        session.setSceneActive(true, id: second)
        session.inGame = true
        #expect(game.isPlaying)
        session.setSceneActive(false, id: first)
        #expect(game.isPlaying)
        session.setSceneActive(false, id: second)
        #expect(!game.isPlaying)
        session.setSceneActive(true, id: second)
        #expect(game.isPlaying)
        session.inGame = false
        #expect(!game.isPlaying)
    }

    @Test func corruptSaveIsPreserved() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("save.json")
        let bytes = Data("invalid JSON".utf8)
        try bytes.write(to: url)
        let game = GameModel(saveURL: url)
        #expect(game.storageMessage != nil)
        game.settings.themeIndex = 2
        game.save()
        #expect(!game.hasGame)
        #expect(try Data(contentsOf: url) == bytes)
    }
}
