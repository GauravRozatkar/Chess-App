import SwiftUI

enum AppIdentity {
    static let name = "Chess Break"
    // Supply real public destinations before submitting. No placeholder links ship in the UI.
    static let privacyURL: URL? = nil
    static let supportURL: URL? = nil
    static let supportEmail: String? = nil
}

struct BoardTheme: Identifiable {
    let name: String
    let light: Color
    let dark: Color
    var id: String { name }

    static let all: [BoardTheme] = [
        BoardTheme(name: "Green", light: Color(red: 0.93, green: 0.93, blue: 0.82), dark: Color(red: 0.46, green: 0.59, blue: 0.34)),
        BoardTheme(name: "Wood", light: Color(red: 0.94, green: 0.85, blue: 0.71), dark: Color(red: 0.71, green: 0.53, blue: 0.39)),
        BoardTheme(name: "Ice", light: Color(red: 0.87, green: 0.89, blue: 0.90), dark: Color(red: 0.55, green: 0.64, blue: 0.68)),
        BoardTheme(name: "Violet", light: Color(red: 0.92, green: 0.90, blue: 0.96), dark: Color(red: 0.49, green: 0.39, blue: 0.67))
    ]
}

struct ContentView: View {
    let session: AppSession
    @State private var sceneID = UUID()
    private var game: GameModel { session.game }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LearningHomeView(session: session)
                .opacity(session.inGame ? 0 : 1)
                .allowsHitTesting(!session.inGame)
                .accessibilityHidden(session.inGame)
            if session.inGame {
                GameView(game: game) { session.inGame = false }
            }
        }
        .task {
            game.reduceMotion = reduceMotion
            session.setSceneActive(scenePhase == .active, id: sceneID)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { break }
                game.updateClock()
            }
        }
        .onChange(of: scenePhase) { _, phase in session.setSceneActive(phase == .active, id: sceneID) }
        .onDisappear { session.setSceneActive(false, id: sceneID) }
        .onChange(of: reduceMotion) { _, value in game.reduceMotion = value }
        .onChange(of: game.settings) { _, _ in game.save() }
        .alert("Saved progress", isPresented: Binding(
            get: { game.storageMessage != nil },
            set: { if !$0 { game.storageMessage = nil } }
        )) {
            Button("Retry saving") { game.save() }
            Button("Dismiss", role: .cancel) { game.storageMessage = nil }
        } message: {
            Text(game.storageMessage ?? "")
        }
        .modifier(AppAppearanceModifier())
    }
}

struct HomeView: View {
    @Environment(\.chessPalette) private var palette
    @Bindable var game: GameModel
    let journey: JourneyStore
    let onResume: () -> Void
    let onStart: () -> Void
    @State private var showInformation = false
    @State private var confirmNewGame = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Play your way").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                NewGameSettingsView(settings: $game.settings)
                if game.canResume {
                    Button(action: onResume) {
                        Label("Resume Game", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    if game.canResume { confirmNewGame = true } else { onStart() }
                } label: {
                    Text("Start New Game")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(palette.buttonText)
                Text("Offline play. No account needed. Games pause when you leave play or switch apps.")
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
                Button("How to Play, Privacy & Support") { showInformation = true }
                    .foregroundStyle(.primary)
                    .frame(minHeight: 44)
            }
            .padding(20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(palette.bg.ignoresSafeArea())
        .sheet(isPresented: $showInformation) { InformationView(game: game, journey: journey) }
        .confirmationDialog("Replace your unfinished game?", isPresented: $confirmNewGame, titleVisibility: .visible) {
            Button("Replace Game", role: .destructive, action: onStart)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Starting a new game removes the saved position and move history.")
        }
    }
}

struct NewGameSettingsView: View {
    @Environment(\.chessPalette) private var palette
    @Binding var settings: GameSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("New Game Settings").font(.headline).accessibilityAddTraits(.isHeader)
            Menu {
                Picker("Mode", selection: $settings.mode) {
                    ForEach(GameSettings.Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                }
            } label: {
                SettingMenuLabel(title: "Mode", value: settings.mode.rawValue)
            }
            .accessibilityLabel("Mode")
            .accessibilityValue(settings.mode.rawValue)
            if settings.mode == .computer {
                Menu {
                    Picker("Level", selection: $settings.level) {
                        Text("Easy").tag(1)
                        Text("Medium").tag(2)
                        Text("Hard").tag(3)
                    }
                } label: {
                    SettingMenuLabel(title: "Level", value: ["Easy", "Medium", "Hard"][settings.level - 1])
                }
                .accessibilityLabel("Level")
                .accessibilityValue(["Easy", "Medium", "Hard"][settings.level - 1])
                Menu {
                    Picker("Play as", selection: $settings.colorChoice) {
                        Text("White").tag(0)
                        Text("Black").tag(1)
                        Text("Random").tag(2)
                    }
                } label: {
                    SettingMenuLabel(title: "Play as", value: ["White", "Black", "Random"][settings.colorChoice])
                }
                .accessibilityLabel("Play as")
                .accessibilityValue(["White", "Black", "Random"][settings.colorChoice])
            }
            Menu {
                Picker("Clock per player", selection: $settings.timeControl) {
                    Text("No clock").tag(0)
                    Text("3 minutes").tag(3)
                    Text("5 minutes").tag(5)
                    Text("10 minutes").tag(10)
                }
            } label: {
                SettingMenuLabel(title: "Clock per player", value: settings.timeControl == 0 ? "No clock" : "\(settings.timeControl) minutes")
            }
            .accessibilityLabel("Clock per player")
            .accessibilityValue(settings.timeControl == 0 ? "No clock" : "\(settings.timeControl) minutes")
            Text("Board Theme").font(.subheadline.bold())
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 180 : 110))], spacing: 12) {
                ForEach(Array(BoardTheme.all.enumerated()), id: \.element.id) { index, theme in
                    Button { settings.themeIndex = index } label: {
                        HStack(spacing: 8) {
                            Image(systemName: settings.themeIndex == index ? "checkmark.circle.fill" : "circle")
                            Text(theme.name)
                        }
                        .font(.body)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.primary)
                        .padding(6)
                        .background(palette.bg, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(settings.themeIndex == index ? palette.accent : Color.secondary.opacity(0.5), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(theme.name) board")
                    .accessibilityAddTraits(settings.themeIndex == index ? .isSelected : [])
                }
            }
            Toggle("Haptic feedback", isOn: $settings.hapticsOn)
            Toggle("Show legal moves", isOn: $settings.showHints)
        }
        .pickerStyle(.menu)
        .foregroundStyle(.primary)
        .padding(20)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct SettingMenuLabel: View {
    @Environment(\.chessPalette) private var palette
    let title: LocalizedStringResource
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(palette.secondaryText)
            HStack(alignment: .top, spacing: 12) {
                Text(value)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.body)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(palette.accent)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct GameView: View {
    @Environment(\.chessPalette) private var palette
    @Bindable var game: GameModel
    let onExit: () -> Void
    @State private var showMenu = false
    @State private var confirmNew = false
    @State private var confirmResign = false
    @State private var confirmDraw = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > 700 && geometry.size.width > geometry.size.height * 1.25
            let boardSize = wide
                ? max(352, min(geometry.size.height - 32, geometry.size.width * 0.56, 600))
                : max(352, min(geometry.size.width - 24, 600))
            ScrollView {
                if wide {
                    HStack(alignment: .top, spacing: 20) {
                        BoardView(game: game).frame(width: boardSize, height: boardSize)
                        GameDetailsView(game: game, onExit: onExit, onMenu: { showMenu = true },
                                        onNew: { confirmNew = true })
                            .frame(maxWidth: 500)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 12) {
                        GameHeaderView(status: game.statusText, onExit: onExit)
                        PlayerBar(game: game, color: game.flipped ? .white : .black)
                        ScrollView(.horizontal) {
                            BoardView(game: game).frame(width: boardSize, height: boardSize)
                        }
                        .frame(height: boardSize)
                        .scrollBounceBehavior(.basedOnSize)
                        PlayerBar(game: game, color: game.flipped ? .black : .white)
                        if game.status.isOver { GameResultView(status: game.status, onRematch: { game.newGame(useDraftSettings: false) }, onExit: onExit) }
                        if let hint = game.hintDescription { Text(hint).font(.body).accessibilityIdentifier("hintDescription") }
                        MoveStrip(log: game.log)
                        GameToolbar(game: game, onMenu: { showMenu = true }, onNew: { confirmNew = true })
                    }
                    .padding(12)
                    .frame(maxWidth: 624)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(palette.bg.ignoresSafeArea())
        .sheet(isPresented: Binding(get: { game.pendingPromotion != nil }, set: { if !$0 { game.cancelPromotion() } })) {
            PromotionView(game: game)
        }
        .confirmationDialog("Game Menu", isPresented: $showMenu, titleVisibility: .visible) {
            if !game.status.isOver {
                Button("Resign") { confirmResign = true }
                if game.drawClaim != nil { Button("Claim Draw") { confirmDraw = true } }
            }
            Button("Save & Return to Menu", action: onExit)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Start a new game?", isPresented: $confirmNew) {
            Button("Replace Game", role: .destructive) { game.newGame(useDraftSettings: false) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your current game will be replaced. The same game settings will be used.") }
        .alert("Resign this game?", isPresented: $confirmResign) {
            Button("Resign", role: .destructive) { game.resign() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your opponent will win this game.") }
        .alert("Claim a draw?", isPresented: $confirmDraw) {
            Button("Claim Draw") { game.claimDraw() }
            Button("Cancel", role: .cancel) {}
        } message: { Text(game.drawClaimMessage) }
    }
}

struct GameDetailsView: View {
    let game: GameModel
    let onExit: () -> Void
    let onMenu: () -> Void
    let onNew: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            GameHeaderView(status: game.statusText, onExit: onExit)
            PlayerBar(game: game, color: game.flipped ? .white : .black)
            PlayerBar(game: game, color: game.flipped ? .black : .white)
            if game.status.isOver { GameResultView(status: game.status, onRematch: { game.newGame(useDraftSettings: false) }, onExit: onExit) }
            if let hint = game.hintDescription { Text(hint).font(.body) }
            MoveStrip(log: game.log)
            GameToolbar(game: game, onMenu: onMenu, onNew: onNew)
        }
    }
}

struct GameHeaderView: View {
    let status: String
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: onExit) { Label("Save & Menu", systemImage: "chevron.left").frame(minHeight: 44) }
                .foregroundStyle(.primary)
            Text(status)
                .font(.headline)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("gameStatus")
        }
        .frame(maxWidth: .infinity)
    }
}

struct GameToolbar: View {
    let game: GameModel
    let onMenu: () -> Void
    let onNew: () -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 95))], spacing: 12) {
            Button(action: onMenu) { Label("Menu", systemImage: "line.3.horizontal") }
            Button(action: game.undo) { Label("Undo", systemImage: "arrow.uturn.backward") }
                .disabled(game.history.isEmpty)
            Button(action: game.requestHint) { Label("Hint", systemImage: "lightbulb") }
                .disabled(game.isThinking || game.status.isOver || !game.isHumanTurn || game.pendingPromotion != nil)
            Button {
                game.flipped.toggle()
                game.save()
            } label: { Label("Flip", systemImage: "arrow.triangle.2.circlepath") }
            Button(action: onNew) { Label("New", systemImage: "plus") }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .foregroundStyle(.primary)
        .labelStyle(.titleOnly)
    }
}

struct PlayerBar: View {
    @Environment(\.chessPalette) private var palette
    let game: GameModel
    let color: PieceColor
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let name = game.mode == .computer ? (color == game.playerColor ? "You" : "Computer") : color.name
        let captured = color == .white ? game.capturedByWhite : game.capturedByBlack
        let remaining = max(0, Int(ceil(color == .white ? game.whiteTime : game.blackTime)))
        let active = game.state.turn == color && !game.status.isOver
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(name) · \(color.name)").font(.headline)
                if game.mode == .computer && color != game.playerColor {
                    Text(game.levelName).font(.caption).foregroundStyle(palette.secondaryText)
                }
                if !captured.isEmpty {
                    Text("Captured: \(captured.map { $0.type.name }.formatted())")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if game.timeControl > 0 {
                Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                    .font(.title2.monospacedDigit().bold())
                    .foregroundStyle(active ? palette.buttonText : Color.primary)
                    .padding(10)
                    .background(active ? palette.accent : palette.card, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("\(color.name) clock")
                    .accessibilityValue("\(remaining / 60) minutes, \(remaining % 60) seconds")
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(12)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct MoveStrip: View {
    @Environment(\.chessPalette) private var palette
    let log: [String]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(Array(log.enumerated()), id: \.offset) { index, move in
                        Text("\(index / 2 + 1)\(index.isMultiple(of: 2) ? "." : "…") \(move)")
                            .font(.body.monospaced())
                            .id(index)
                            .accessibilityLabel("Move \(index / 2 + 1), \(index.isMultiple(of: 2) ? "White" : "Black"), \(move)")
                    }
                    if log.isEmpty { Text("Select a piece, then a legal destination.").font(.body) }
                }
                .padding(12)
            }
            .background(palette.card, in: RoundedRectangle(cornerRadius: 10))
            .onChange(of: log.count) { _, count in
                if count > 0 { proxy.scrollTo(count - 1, anchor: .trailing) }
            }
        }
    }
}

struct GameResultView: View {
    @Environment(\.chessPalette) private var palette
    let status: GameStatus
    let onRematch: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(status.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text(status.detail).font(.headline).multilineTextAlignment(.center)
            Button("Rematch", action: onRematch).buttonStyle(.glassProminent)
            .foregroundStyle(palette.buttonText)
            Button("Return to Menu", action: onExit).foregroundStyle(.primary).frame(minHeight: 44)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct PromotionView: View {
    let game: GameModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("Choose the piece your pawn becomes. Your clock keeps running while you choose.")
                        .font(.body)
                    ForEach([PieceType.queen, .rook, .bishop, .knight], id: \.self) { type in
                        Button { game.choosePromotion(type) } label: {
                            Text(type.name).font(.title2).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Promote to \(type.name)")
                    }
                    Button("Cancel Move") { game.cancelPromotion() }.frame(minHeight: 44)
                }
                .padding(20)
            }
            .navigationTitle("Promote Pawn")
        }
        .interactiveDismissDisabled()
    }
}

struct BoardView: View {
    let game: GameModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let squareSize = min(geometry.size.width, geometry.size.height) / 8
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { displayRow in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { displayColumn in
                            let position = Pos(r: game.flipped ? 7 - displayRow : displayRow, c: game.flipped ? 7 - displayColumn : displayColumn)
                            BoardSquare(game: game, position: position, size: squareSize)
                        }
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chess board")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: game.flipped)
    }
}

struct BoardSquare: View {
    @Environment(\.chessPalette) private var palette
    let game: GameModel
    let position: Pos
    let size: CGFloat

    private var squareLabel: String {
        let contents: String
        if let piece = game.state[position] {
            contents = "\(piece.color.name) \(piece.type.name)"
        } else {
            contents = "empty"
        }
        return "\(squareName(position)), \(contents)"
    }

    private var squareValue: String {
        var values: [String] = []
        if game.selected == position { values.append("Selected") }
        if game.legalMoves.contains(where: { $0.to == position }) { values.append("Legal destination") }
        if let hint = game.hint, hint.from == position || hint.to == position { values.append("Hint") }
        if game.isKingHighlighted(position) { values.append("In check") }
        return values.joined(separator: ", ")
    }

    var body: some View {
        let theme = palette.boardTheme(index: game.themeIndex)
        let piece = game.state[position]
        let selected = game.selected == position
        let legal = game.legalMoves.contains { $0.to == position }
        let hinted = game.hint.map { $0.from == position || $0.to == position } ?? false
        let last = game.lastMove.map { $0.from == position || $0.to == position } ?? false
        Button { game.tap(position) } label: {
            ZStack {
                Rectangle().fill((position.r + position.c).isMultiple(of: 2) ? theme.light : theme.dark)
                if last { Rectangle().strokeBorder(.black, lineWidth: 2).padding(2) }
                if hinted { Rectangle().strokeBorder(.black, style: StrokeStyle(lineWidth: 3, dash: [4, 3])).padding(3) }
                if selected { Rectangle().strokeBorder(.black, lineWidth: 4).padding(2) }
                if let piece {
                    PieceGlyph(piece: piece, size: size)
                }
                if game.showHints && legal {
                    if piece == nil {
                        Circle().fill(.black).frame(width: size * 0.22, height: size * 0.22)
                            .overlay(Circle().stroke(.white, lineWidth: 1))
                    } else {
                        Circle().strokeBorder(.black, lineWidth: 3).padding(2)
                    }
                }
                if game.isKingHighlighted(position) {
                    Image(systemName: "exclamationmark")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(2)
                        .background(.black, in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(squareLabel)
        .accessibilityValue(squareValue)
        .accessibilityHint(legal ? "Move the selected piece here." : "Select this square.")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("square_\(squareName(position))")
        .disabled(!game.isPlaying || game.status.isOver || game.isThinking || !game.isHumanTurn || game.pendingPromotion != nil)
    }
}

struct PieceGlyph: View {
    let piece: Piece
    let size: CGFloat

    var body: some View {
        Text(piece.type.glyph)
            .font(.system(size: size * 0.82))
            .foregroundStyle(piece.color == .white ? Color.white : Color.black)
            .shadow(color: piece.color == .white ? .black : .white, radius: 0, x: 1, y: 1)
            .shadow(color: piece.color == .white ? .black : .white, radius: 0, x: -1, y: -1)
            .shadow(color: piece.color == .white ? .black : .white, radius: 0, x: -1, y: 1)
            .shadow(color: piece.color == .white ? .black : .white, radius: 0, x: 1, y: -1)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#Preview("Home") {
    ContentView(session: AppSession())
}

#Preview("Game") {
    let game = GameModel(saveURL: nil)
    game.newGame()
    game.setPlaying(true)
    return GameView(game: game, onExit: {})
        .foregroundStyle(.primary)
}

#Preview("Large Text") {
    ContentView(session: AppSession()).environment(\.dynamicTypeSize, .accessibility5)
}
