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
    let onResume: () -> Void
    let onStart: () -> Void
    @State private var confirmNewGame = false

    var body: some View {
        Form {
            NewGameSettingsView(settings: $game.settings)
            Section {} footer: {
                Text("Offline play. No account needed. Games pause when you leave play or switch apps.")
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.bg.ignoresSafeArea())
        .onAppear {
            // A clock from an earlier version that is no longer offered falls back to 10 minutes.
            if !GameSettings.clockOptions.contains(game.settings.timeControl) { game.settings.timeControl = 10 }
        }
        // Play actions stay pinned above the tab bar so they are always visible.
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if game.canResume {
                    Button(action: onResume) {
                        Label("Resume Game", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .foregroundStyle(palette.buttonText)
                    .accessibilityIdentifier("resumeGame")
                }
                Button {
                    if game.canResume { confirmNewGame = true } else { onStart() }
                } label: {
                    Label("Start New Game", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .modifier(StartButtonStyle(prominent: !game.canResume))
                .accessibilityIdentifier("startNewGame")
                // Anchored to the button so the dialog presents from where the user tapped.
                .confirmationDialog("Replace your unfinished game?", isPresented: $confirmNewGame, titleVisibility: .visible) {
                    Button("Replace Game", role: .destructive, action: onStart)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Starting a new game removes the saved position and move history.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: 600)
        }
    }
}

/// Start New Game is the primary action unless a game can be resumed.
private struct StartButtonStyle: ViewModifier {
    @Environment(\.chessPalette) private var palette
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(.glassProminent).foregroundStyle(palette.buttonText)
        } else {
            content.buttonStyle(.glass).foregroundStyle(.primary)
        }
    }
}

/// Native grouped settings for the next game. Short option sets use segmented
/// controls so a single tap changes them; longer sets use inline menu pickers.
struct NewGameSettingsView: View {
    @Binding var settings: GameSettings

    var body: some View {
        Section("Game") {
            OptionPicker("Mode", selection: $settings.mode) {
                ForEach(GameSettings.Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }
            .accessibilityIdentifier("modePicker")
            if settings.mode == .computer {
                OptionPicker("Level", selection: $settings.level) {
                    Text("Easy").tag(1)
                    Text("Medium").tag(2)
                    Text("Hard").tag(3)
                }
                .accessibilityIdentifier("levelPicker")
                OptionPicker("Play as", selection: $settings.colorChoice) {
                    Text("White").tag(0)
                    Text("Random").tag(2)
                    Text("Black").tag(1)
                }
                .accessibilityIdentifier("colorPicker")
            }
            MenuRowPicker("Clock", value: GameSettings.clockName(settings.timeControl),
                          selection: $settings.timeControl) {
                ForEach(GameSettings.clockOptions, id: \.self) { minutes in
                    Text(GameSettings.clockName(minutes)).tag(minutes)
                }
            }
            .accessibilityIdentifier("clockPicker")
        }
        Section("Board") {
            MenuRowPicker("Theme", value: BoardTheme.all[min(max(0, settings.themeIndex), BoardTheme.all.count - 1)].name,
                          selection: $settings.themeIndex) {
                ForEach(Array(BoardTheme.all.enumerated()), id: \.element.id) { index, theme in
                    Text(theme.name).tag(index)
                }
            }
            .accessibilityIdentifier("themePicker")
            Toggle("Show legal moves", isOn: $settings.showHints)
            Toggle("Show move list", isOn: $settings.showMoveList)
            Toggle("Haptic feedback", isOn: $settings.hapticsOn)
        }
        .animation(.default, value: settings.mode)
    }
}

/// A full-width form row that opens its options directly in one menu (no submenu).
/// Unlike a plain `.menu` picker, the entire row is tappable.
struct MenuRowPicker<Value: Hashable, Content: View>: View {
    let title: LocalizedStringKey
    let value: String
    @Binding var selection: Value
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, value: String, selection: Binding<Value>, @ViewBuilder content: () -> Content) {
        self.title = title
        self.value = value
        self._selection = selection
        self.content = content()
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) { content }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            HStack {
                // Explicit colors: hierarchical styles would resolve against the menu's tint.
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                Text(value).foregroundStyle(Color.secondary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .accessibilityValue(value)
    }
}

/// A labelled segmented picker that falls back to a menu at accessibility text sizes,
/// where segments would truncate.
struct OptionPicker<Value: Hashable, Content: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder content: () -> Content) {
        self.title = title
        self._selection = selection
        self.content = content()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Picker(title, selection: $selection) { content }
                .pickerStyle(.menu)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Picker(title, selection: $selection) { content }
                    .pickerStyle(.segmented)
                    .labelsHidden()
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .contain)
        }
    }
}

struct GameView: View {
    @Environment(\.chessPalette) private var palette
    @Bindable var game: GameModel
    let onExit: () -> Void
    @State private var confirmNew = false
    @State private var confirmResign = false
    @State private var confirmDraw = false
    @State private var barHeight: CGFloat = 48
    @State private var stripHeight: CGFloat = 36
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let wide = geometry.size.width > 700 && geometry.size.width > geometry.size.height * 1.25
                if wide {
                    wideLayout(size: geometry.size)
                } else if dynamicTypeSize.isAccessibilitySize {
                    accessibleLayout(width: geometry.size.width)
                } else {
                    compactLayout
                }
            }
            .background(palette.bg.ignoresSafeArea())
            .navigationTitle(game.statusText)
            .navigationSubtitle(game.hintDescription ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Save & Menu", systemImage: "chevron.left", action: onExit)
                        .accessibilityIdentifier("saveAndMenu")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    GameMenu(game: game, actions: menuActions)
                }
            }
        }
        .sheet(isPresented: Binding(get: { game.pendingPromotion != nil }, set: { if !$0 { game.cancelPromotion() } })) {
            PromotionView(game: game)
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

    /// Standard text sizes on iPhone: everything fits on one screen and the board
    /// takes all space left over by the player bars and controls.
    private var compactLayout: some View {
        VStack(spacing: 8) {
            GeometryReader { area in
                // The board gets whatever height the player bars and move list leave over,
                // and the bars stay attached to it rather than drifting to the edges.
                let reserved = barHeight * 2 + 16 + (game.showMoveList ? stripHeight + 8 : 0)
                let side = max(0, min(area.size.width, area.size.height - reserved))
                VStack(spacing: 8) {
                    PlayerBar(game: game, color: game.flipped ? .white : .black)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                    board(size: side)
                    PlayerBar(game: game, color: game.flipped ? .black : .white)
                    if game.showMoveList {
                        MoveStrip(log: game.log)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripHeight = $0 }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            GameToolbar(game: game, onNew: { confirmNew = true })
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    /// Accessibility text sizes: content is taller than the screen, so it scrolls.
    private func accessibleLayout(width: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                PlayerBar(game: game, color: game.flipped ? .white : .black)
                board(size: min(width - 16, 600))
                PlayerBar(game: game, color: game.flipped ? .black : .white)
                if game.showMoveList { MoveStrip(log: game.log) }
                GameToolbar(game: game, onNew: { confirmNew = true })
            }
            .padding(8)
            .frame(maxWidth: .infinity)
        }
    }

    /// iPad landscape: board on the left, details on the right.
    private func wideLayout(size: CGSize) -> some View {
        let side = min(size.height - 32, size.width * 0.56, 720)
        return HStack(alignment: .top, spacing: 20) {
            board(size: side)
            ScrollView {
                VStack(spacing: 12) {
                    PlayerBar(game: game, color: game.flipped ? .white : .black)
                    PlayerBar(game: game, color: game.flipped ? .black : .white)
                    if game.showMoveList { MoveStrip(log: game.log) }
                    GameToolbar(game: game, onNew: { confirmNew = true })
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: 420)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func board(size: CGFloat) -> some View {
        BoardView(game: game)
            .frame(width: size, height: size)
            .overlay {
                if game.status.isOver {
                    GameResultView(status: game.status, onRematch: { game.newGame(useDraftSettings: false) }, onExit: onExit)
                        .padding(24)
                }
            }
    }

    private var menuActions: GameMenuActions {
        GameMenuActions(onExit: onExit, onResign: { confirmResign = true }, onClaimDraw: { confirmDraw = true })
    }
}

struct GameMenuActions {
    let onExit: () -> Void
    let onResign: () -> Void
    let onClaimDraw: () -> Void
}

/// Native pull-down menu in the navigation bar for less frequent game actions.
struct GameMenu: View {
    @Bindable var game: GameModel
    let actions: GameMenuActions

    var body: some View {
        Menu {
            Toggle(isOn: $game.settings.showMoveList) {
                Label("Show Move List", systemImage: "list.number")
            }
            Toggle(isOn: $game.settings.showHints) {
                Label("Show Legal Moves", systemImage: "circle.grid.3x3")
            }
            if !game.status.isOver {
                Divider()
                if game.drawClaim != nil {
                    Button("Claim Draw", systemImage: "equal.circle", action: actions.onClaimDraw)
                }
                Button("Resign", systemImage: "flag", role: .destructive, action: actions.onResign)
            }
        } label: {
            Label("Game Options", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("gameMenu")
    }
}

struct GameToolbar: View {
    let game: GameModel
    let onNew: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // One row of compact controls at standard text sizes; wraps at accessibility sizes.
        LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize
                  ? [GridItem(.adaptive(minimum: 140), spacing: 8)]
                  : Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            Button(action: game.undo) { Label("Undo", systemImage: "arrow.uturn.backward") }
                .disabled(game.history.isEmpty || game.isThinking)
            Button(action: game.requestHint) { Label("Hint", systemImage: "lightbulb") }
                .disabled(game.isThinking || game.status.isOver || !game.isHumanTurn || game.pendingPromotion != nil)
            Button {
                game.flipped.toggle()
                game.save()
            } label: { Label("Flip", systemImage: "arrow.triangle.2.circlepath") }
            Button(action: onNew) { Label("New", systemImage: "plus") }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .foregroundStyle(.primary)
        .labelStyle(GameControlLabelStyle())
    }
}

/// Icon above a small caption, filling its grid cell so all controls share one width.
struct GameControlLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 4) {
            configuration.icon.font(.title3)
            configuration.title.font(.caption).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

/// Pieces this player has taken, drawn in their own colour and grouped by type
/// (most valuable first), followed by the material lead, e.g. "+3".
struct CapturedPiecesView: View {
    let pieces: [Piece]
    let lead: Int
    @ScaledMetric(relativeTo: .footnote) private var glyphSize: CGFloat = 24

    private static let order: [PieceType] = [.queen, .rook, .bishop, .knight, .pawn]

    var body: some View {
        let types = Self.order.filter { type in pieces.contains { $0.type == type } }
        HStack(spacing: 0) {
            ForEach(types, id: \.self) { type in
                let group = pieces.filter { $0.type == type }
                // Pieces of the same type overlap slightly, as in most chess apps.
                HStack(spacing: -glyphSize * 0.5) {
                    ForEach(group.indices, id: \.self) { index in
                        PieceGlyph(piece: group[index], size: glyphSize)
                    }
                }
            }
            if lead > 0 {
                Text("+\(lead)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let names = Self.order.compactMap { type -> String? in
            let count = pieces.filter { $0.type == type }.count
            guard count > 0 else { return nil }
            return count == 1 ? type.name : "\(count) \(type.name)s"
        }
        let leadText = lead > 0 ? ", ahead by \(lead)" : ""
        return "Captured: \(names.formatted())\(leadText)"
    }
}

/// Compact player strip: name, captured pieces as glyphs, and the clock.
struct PlayerBar: View {
    @Environment(\.chessPalette) private var palette
    let game: GameModel
    let color: PieceColor
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let name = game.mode == .computer ? (color == game.playerColor ? "You" : "Computer (\(game.levelName))") : color.name
        let captured = color == .white ? game.capturedByWhite : game.capturedByBlack
        let remaining = max(0, Int(ceil(color == .white ? game.whiteTime : game.blackTime)))
        let active = game.state.turn == color && !game.status.isOver
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Circle()
                .fill(color == .white ? Color.white : Color.black)
                .overlay(Circle().stroke(.secondary, lineWidth: 1))
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline.weight(active ? .bold : .semibold))
                    .accessibilityLabel("\(name), \(color.name)\(active ? ", to move" : "")")
                if !captured.isEmpty {
                    let opponentCaptured = color == .white ? game.capturedByBlack : game.capturedByWhite
                    CapturedPiecesView(pieces: captured,
                                       lead: captured.map(\.type.points).reduce(0, +)
                                           - opponentCaptured.map(\.type.points).reduce(0, +))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if game.timeControl > 0 {
                Text(remaining >= 3600
                     ? String(format: "%d:%02d:%02d", remaining / 3600, remaining % 3600 / 60, remaining % 60)
                     : String(format: "%d:%02d", remaining / 60, remaining % 60))
                    .font(.title3.monospacedDigit().bold())
                    .foregroundStyle(active ? palette.buttonText : Color.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(active ? palette.accent : palette.bg, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("\(color.name) clock")
                    .accessibilityValue(remaining >= 3600
                        ? "\(remaining / 3600) hours, \(remaining % 3600 / 60) minutes, \(remaining % 60) seconds"
                        : "\(remaining / 60) minutes, \(remaining % 60) seconds")
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct MoveStrip: View {
    @Environment(\.chessPalette) private var palette
    let log: [String]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Array(log.enumerated()), id: \.offset) { index, move in
                        Text(index.isMultiple(of: 2) ? "\(index / 2 + 1). \(move)" : move)
                            .font(.subheadline.monospaced())
                            .id(index)
                            .accessibilityLabel("Move \(index / 2 + 1), \(index.isMultiple(of: 2) ? "White" : "Black"), \(move)")
                    }
                    if log.isEmpty { Text("No moves yet").font(.subheadline).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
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
            Text(status.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(status.detail).font(.subheadline).multilineTextAlignment(.center)
            Button("Rematch", action: onRematch).buttonStyle(.glassProminent)
            .foregroundStyle(palette.buttonText)
            Button("Return to Menu", action: onExit).foregroundStyle(.primary).frame(minHeight: 44)
        }
        .padding(20)
        .frame(maxWidth: 320)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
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
        if let last = game.lastMove, last.from == position || last.to == position { values.append("Last move") }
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
                // Tinted squares (as in most chess apps) make the opponent's move easy to spot.
                if last { Rectangle().fill(Color(red: 1, green: 0.83, blue: 0.2).opacity(0.5)) }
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
        .buttonStyle(BoardSquareButtonStyle())
        .accessibilityLabel(squareLabel)
        .accessibilityValue(squareValue)
        .accessibilityHint(legal ? "Move the selected piece here." : "Select this square.")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("square_\(squareName(position))")
        .disabled(!game.isPlaying || game.status.isOver || game.isThinking || !game.isHumanTurn || game.pendingPromotion != nil)
    }
}

/// Board squares keep full colour while input is paused (e.g. computer thinking);
/// the built-in styles would dim the whole board.
struct BoardSquareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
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

#Preview("Captured Pieces") {
    VStack(alignment: .leading, spacing: 12) {
        CapturedPiecesView(pieces: [Piece(type: .pawn, color: .black), Piece(type: .knight, color: .black),
                                    Piece(type: .pawn, color: .black), Piece(type: .rook, color: .black)], lead: 7)
        CapturedPiecesView(pieces: [Piece(type: .pawn, color: .white), Piece(type: .bishop, color: .white)], lead: 0)
    }
    .padding()
}
