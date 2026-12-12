import SwiftUI

struct LearningHomeView: View {
    let session: AppSession
    @State private var showLibrary = false
    @State private var showProgress = false
    @State private var showPlay = false
    @State private var showHelp = false
    @State private var showLesson = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    BreakHeroView()
                    if session.journey.contentUnavailable {
                        Text("Learning sessions could not be loaded. Regular chess is still available.")
                            .font(.body)
                    } else {
                        if let lesson = session.journey.suggestedLesson {
                            NextBreakCard(lesson: lesson,
                                          resuming: session.journey.activeLesson?.id == lesson.id && session.journey.activeRun?.finished == false) {
                                session.journey.start(lesson.id)
                                showLesson = true
                            }
                        }
                        JourneyOverview(completed: session.journey.completedCount, total: session.journey.lessons.count)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Your journey").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button("See all 30") { showLibrary = true }.frame(minHeight: 44)
                        }
                        ForEach(LearningConcept.allCases) { concept in
                            ConceptProgressRow(concept: concept,
                                               completed: session.journey.completedCount(for: concept),
                                               independent: session.journey.independentCount(for: concept))
                        }
                        Button("Explore Sessions") { showLibrary = true }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                        Button("View Your Progress") { showProgress = true }
                            .foregroundStyle(.white)
                            .frame(minHeight: 44)
                    }
                    FreePlayCard(canResume: session.game.canResume, onSetup: { showPlay = true },
                                 onResume: { session.inGame = true })
                    Text("No account. No ads. No streak to lose.\nYour next break is ready whenever you are.")
                        .font(.footnote)
                        .foregroundStyle(Palette.secondaryText)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.bg.ignoresSafeArea())
            .navigationTitle(AppIdentity.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showHelp = true } label: { Label("Help & Privacy", systemImage: "questionmark.circle") }
                        .foregroundStyle(.white)
                }
            }
            .navigationDestination(isPresented: $showLibrary) {
                LessonLibraryView(store: session.journey) { id in
                    session.journey.start(id)
                    showLesson = true
                }
            }
            .navigationDestination(isPresented: $showProgress) { JourneyProgressView(store: session.journey) }
            .navigationDestination(isPresented: $showPlay) {
                HomeView(game: session.game, journey: session.journey,
                         onResume: { session.inGame = true },
                         onStart: { session.game.newGame(); session.inGame = true })
                    .navigationTitle("Play Chess")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .fullScreenCover(isPresented: $showLesson) {
            LessonPlayerView(store: session.journey, themeIndex: session.game.themeIndex)
        }
        .sheet(isPresented: $showHelp) { InformationView(game: session.game, journey: session.journey) }
        .alert("Learning progress", isPresented: Binding(
            get: { !showLesson && session.journey.storageMessage != nil },
            set: { if !$0 { session.journey.storageMessage = nil } }
        )) {
            Button("Dismiss", role: .cancel) { session.journey.storageMessage = nil }
        } message: { Text(session.journey.storageMessage ?? "") }
    }
}

struct BreakHeroView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("A MOMENT FOR YOU", systemImage: "cup.and.saucer")
                .font(.caption.bold())
                .foregroundStyle(Palette.accent)
            Text("Five minutes.\nOne better move.")
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Learn a small idea. Try it on the board. Leave with a pattern you can use in your next game.")
                .font(.body)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}

struct NextBreakCard: View {
    let lesson: BreakLesson
    let resuming: Bool
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("YOUR NEXT BREAK · ABOUT 5 MIN", systemImage: "leaf")
                .font(.caption.bold())
                .foregroundStyle(Palette.accent)
            Text(lesson.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text(lesson.concept.title).font(.body).foregroundStyle(Palette.secondaryText)
            Text("Learn → Practise → Challenge")
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
            Button(action: { onStart() }) {
                Text(resuming ? "Continue Your Break" : "Take a Chess Break")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("startBreak")
            Text("No timer. Take the time you need.").font(.caption).foregroundStyle(Palette.secondaryText)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.accent.opacity(0.7), lineWidth: 1))
    }
}

struct JourneyOverview: View {
    let completed: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(completed) of \(total) sessions completed").font(.headline)
            ProgressView(value: Double(completed), total: Double(max(1, total)))
                .tint(Palette.accent)
                .accessibilityLabel("Journey progress")
                .accessibilityValue("\(completed) of \(total) sessions")
        }
    }
}

struct ConceptProgressRow: View {
    let concept: LearningConcept
    let completed: Int
    let independent: Int

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: concept.symbol)
                .font(.title2)
                .foregroundStyle(Palette.accent)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(concept.title).font(.headline)
                Text(independent == 1 ? "\(completed) of 6 sessions · 1 independent challenge" : "\(completed) of 6 sessions · \(independent) independent challenges")
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

struct FreePlayCard: View {
    let canResume: Bool
    let onSetup: () -> Void
    let onResume: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Stay for a game").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("Put your new patterns to work against the computer, or pass the board to a friend.")
                .font(.body)
                .foregroundStyle(Palette.secondaryText)
            if canResume {
                Button(action: { onResume() }) { Label("Resume Your Game", systemImage: "play.fill") }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            Button("Set Up a Game", action: onSetup)
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct LessonLibraryView: View {
    let store: JourneyStore
    let onOpen: (String) -> Void

    var body: some View {
        List {
            Section {
                Text("Thirty small sessions, five useful ideas. All sessions are free and available offline. Start anywhere, and return as often as you like.")
                Text("Each session includes a teaching position, a mirrored practice position, and a challenge from the other side of the board.")
                    .foregroundStyle(Palette.secondaryText)
            }
            ForEach(store.chapters) { chapter in
                Section {
                    ForEach(chapter.lessons) { lesson in
                        Button { onOpen(lesson.id) } label: {
                            LessonLibraryRow(lesson: lesson,
                                             completed: store.progress.completed.contains(lesson.id),
                                             independent: store.progress.independent.contains(lesson.id),
                                             hasRun: store.progress.runs[lesson.id]?.finished == false)
                        }
                        .foregroundStyle(.white)
                    }
                } header: { Text(chapter.concept.title).textCase(nil) }
            }
        }
        .navigationTitle("Your Journey")
        .preferredColorScheme(.dark)
    }
}

struct LessonLibraryRow: View {
    let lesson: BreakLesson
    let completed: Bool
    let independent: Bool
    let hasRun: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("SESSION \(lesson.number) · ABOUT 5 MIN").font(.caption).foregroundStyle(Palette.secondaryText)
            Text(lesson.title).font(.headline)
            Label(independent ? "Independent challenge solved" : (completed ? "Completed · revisit anytime" : (hasRun ? "Continue session" : "Ready when you are")),
                  systemImage: independent ? "checkmark.seal" : (completed ? "checkmark.circle" : "play.circle"))
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct JourneyProgressView: View {
    let store: JourneyStore
    @State private var confirmReset = false

    var body: some View {
        List {
            Section {
                JourneyOverview(completed: store.completedCount, total: store.lessons.count)
                Text("Progress stays on this device. Days away never reset it.")
                Text("An independent challenge is solved without hints or retries. Revisit a session whenever you want to strengthen that pattern.")
            }
            Section("Concept confidence") {
                ForEach(LearningConcept.allCases) { concept in
                    ConceptProgressRow(concept: concept, completed: store.completedCount(for: concept),
                                       independent: store.independentCount(for: concept))
                }
            }
            Section {
                Button("Delete Learning Progress", role: .destructive) { confirmReset = true }
            } footer: { Text("This resets your sessions and learning progress. Your regular chess game is kept.") }
        }
        .navigationTitle("Your Progress")
        .confirmationDialog("Delete learning progress?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Delete Learning Progress", role: .destructive) { store.resetProgress() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Completed sessions, independent challenges, and unfinished lessons will be removed from this device.") }
        .preferredColorScheme(.dark)
    }
}

struct LessonPlayerView: View {
    let store: JourneyStore
    let themeIndex: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let lesson = store.activeLesson, let run = store.activeRun {
                    if run.finished {
                        LessonCompletionView(store: store, lesson: lesson, onDone: { dismiss() })
                    } else if let exercise = store.activeExercise, let board = store.board {
                        LessonWorkspace(store: store, lesson: lesson, exercise: exercise, board: board, themeIndex: themeIndex)
                            .id("\(lesson.id)-\(run.stage)")
                    } else {
                        Text("This session is unavailable. Return to your journey to choose another.")
                            .padding()
                    }
                } else {
                    Text("Choose a session from Your Journey to begin.").padding()
                }
            }
            .safeAreaInset(edge: .bottom) {
                if store.activeExercise != nil, store.activeRun?.finished == false {
                    LessonActionBar(store: store)
                }
            }
            .navigationTitle("Chess Break")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Save & Close") { dismiss() } } }
            .background(Palette.bg.ignoresSafeArea())
        }
        .foregroundStyle(.white)
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .alert("Learning progress", isPresented: Binding(
            get: { store.storageMessage != nil },
            set: { if !$0 { store.storageMessage = nil } }
        )) {
            Button("Retry Saving") { store.save() }
            Button("Dismiss", role: .cancel) { store.storageMessage = nil }
        } message: { Text(store.storageMessage ?? "") }
    }
}

struct LessonWorkspace: View {
    let store: JourneyStore
    let lesson: BreakLesson
    let exercise: LessonExercise
    let board: ChessState
    let themeIndex: Int

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > 760 && geometry.size.width > geometry.size.height * 1.15
            let boardSize = wide ? max(352, min(geometry.size.height - 32, geometry.size.width * 0.5, 560))
                : max(352, min(geometry.size.width - 24, 520))
            ScrollView {
                if wide {
                    HStack(alignment: .top, spacing: 24) {
                        TrainingBoard(store: store, board: board, exercise: exercise, themeIndex: themeIndex)
                            .frame(width: boardSize, height: boardSize)
                        LessonInstructionView(store: store, lesson: lesson, exercise: exercise)
                            .frame(maxWidth: 500)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        LessonStageHeader(lesson: lesson, stage: store.activeRun?.stage ?? 0, side: exercise.state.turn)
                        Text(exercise.prompt).font(.headline).accessibilityIdentifier("lessonGoal")
                        ScrollView(.horizontal) {
                            TrainingBoard(store: store, board: board, exercise: exercise, themeIndex: themeIndex)
                                .frame(width: boardSize, height: boardSize)
                        }
                        .frame(height: boardSize)
                        .scrollBounceBehavior(.basedOnSize)
                        LessonInstructionView(store: store, lesson: lesson, exercise: exercise, showHeader: false, showGoal: false)
                    }
                    .padding(12)
                    .frame(maxWidth: 544)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct LessonStageHeader: View {
    let lesson: BreakLesson
    let stage: Int
    let side: PieceColor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SESSION \(lesson.number) · STEP \(stage + 1) OF 3")
                .font(.caption.bold()).foregroundStyle(Palette.accent)
            Text(lesson.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(stage == 0 ? "Learn" : (stage == 1 ? "Practise" : "Challenge")).font(.headline)
            Text("\(side.name) to move").font(.subheadline).foregroundStyle(Palette.secondaryText)
            ProgressView(value: Double(stage + 1), total: 3)
                .tint(Palette.accent)
                .accessibilityLabel("Session step")
                .accessibilityValue("\(stage + 1) of 3")
        }
    }
}

struct LessonInstructionView: View {
    let store: JourneyStore
    let lesson: BreakLesson
    let exercise: LessonExercise
    var showHeader = true
    var showGoal = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var feedbackFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if showHeader { LessonStageHeader(lesson: lesson, stage: store.activeRun?.stage ?? 0, side: exercise.state.turn) }
            if showGoal { Text(exercise.prompt).font(.headline).accessibilityIdentifier("lessonGoal") }
            if dynamicTypeSize.isAccessibilitySize {
                if let feedback = store.feedback {
                    Text(feedback).font(.body).accessibilityFocused($feedbackFocused)
                        .accessibilityIdentifier("lessonFeedback")
                }
                if let hint = store.hintText, store.activeRun?.solved == false {
                    Text(hint).font(.body).foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("lessonHintText")
                }
            }
            if store.activeRun?.stage == 0 {
                Text(lesson.concept.teaching).font(.body)
            } else {
                Text(store.activeRun?.stage == 1 ? "A new position, the same idea. Look for the pattern." : "Try this one on your own. Hints are always available if you need them.")
                    .font(.body).foregroundStyle(Palette.secondaryText)
            }
            Text("Select a piece, then a marked legal destination. Other legal solutions that meet the goal are accepted.")
                .font(.footnote).foregroundStyle(Palette.secondaryText)
        }
        .onChange(of: store.activeRun?.solved) { _, solved in if solved == true { feedbackFocused = true } }
        .onChange(of: store.activeRun?.retries) { _, _ in if store.feedback != nil { feedbackFocused = true } }
    }
}

struct LessonActionBar: View {
    let store: JourneyStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var feedbackFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                if let feedback = store.feedback {
                    Text(feedback).font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityFocused($feedbackFocused)
                        .accessibilityIdentifier("lessonFeedback")
                } else if let hint = store.hintText {
                    Text(hint).font(.callout).foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("lessonHintText")
                }
            }
            if store.activeRun?.solved == true {
                Button(action: { store.advance() }) {
                    Text(store.activeRun?.stage == 2 ? "Finish This Break" : (store.activeRun?.stage == 0 ? "Try a Practice Position" : "Take the Challenge"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .padding(.vertical, 4)
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("lessonNext")
            } else {
                Button(action: { store.revealHint() }) {
                    Label(store.nextHintTitle, systemImage: "lightbulb")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled((store.activeRun?.hintLevel ?? 0) >= 3)
                .accessibilityIdentifier("lessonHint")
            }
        }
        .padding(16)
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .background(Palette.card)
        .onChange(of: store.activeRun?.solved) { _, solved in if solved == true { feedbackFocused = true } }
        .onChange(of: store.activeRun?.retries) { _, _ in if store.feedback != nil { feedbackFocused = true } }
    }
}

struct TrainingBoard: View {
    let store: JourneyStore
    let board: ChessState
    let exercise: LessonExercise
    let themeIndex: Int

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height) / 8
            let flipped = exercise.state.turn == .black
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { column in
                            let square = Pos(r: flipped ? 7 - row : row, c: flipped ? 7 - column : column)
                            TrainingSquare(piece: board[square], square: square, size: size,
                                           theme: BoardTheme.all[themeIndex],
                                           selected: store.selected == square,
                                           legal: store.legalMoves.contains { $0.to == square },
                                           hintSource: (store.activeRun?.hintLevel ?? 0) >= 2 && exercise.answer.from == square,
                                           hintDestination: (store.activeRun?.hintLevel ?? 0) >= 3 && exercise.answer.to == square,
                                           enabled: store.activeRun?.solved == false) { store.tap(square) }
                        }
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Training board")
    }
}

struct TrainingSquare: View {
    let piece: Piece?
    let square: Pos
    let size: CGFloat
    let theme: BoardTheme
    let selected: Bool
    let legal: Bool
    let hintSource: Bool
    let hintDestination: Bool
    let enabled: Bool
    let onTap: () -> Void

    private var spokenLabel: String {
        if let piece { return "\(squareName(square)), \(piece.color.name) \(piece.type.name)" }
        return "\(squareName(square)), empty"
    }

    private var spokenValue: String {
        var values: [String] = []
        if selected { values.append("Selected") }
        if legal { values.append("Legal destination") }
        if hintSource { values.append("Hint: move this piece") }
        if hintDestination { values.append("Hint: destination") }
        return values.joined(separator: ", ")
    }

    var body: some View {
        Button(action: { onTap() }) {
            ZStack {
                Rectangle().fill((square.r + square.c).isMultiple(of: 2) ? theme.light : theme.dark)
                if let piece { PieceGlyph(piece: piece, size: size) }
                if selected { Rectangle().strokeBorder(.black, lineWidth: 4).padding(2) }
                if hintSource { Rectangle().strokeBorder(.black, style: StrokeStyle(lineWidth: 3, dash: [4, 3])).padding(3) }
                if legal {
                    Circle().fill(.black).frame(width: size * 0.2, height: size * 0.2)
                        .overlay(Circle().stroke(.white, lineWidth: 1))
                }
                if hintDestination {
                    Image(systemName: "arrow.down")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(.black, in: Circle())
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("training_\(squareName(square))")
        .disabled(!enabled)
    }
}

struct LessonCompletionView: View {
    let store: JourneyStore
    let lesson: BreakLesson
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "checkmark.seal")
                    .font(.largeTitle)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text("A little stronger.\nA break well spent.")
                    .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(lesson.title).font(.title2.bold())
                Text(lesson.concept.success).font(.body)
                if store.activeRun?.results.last.map({ $0.hintsUsed == 0 && $0.retries == 0 }) == true {
                    Label("Challenge solved independently", systemImage: "checkmark.circle")
                        .font(.headline).foregroundStyle(Palette.accent)
                } else {
                    Text("You worked through the pattern. Revisit this session whenever you want to try the challenge without help.")
                        .font(.body).foregroundStyle(Palette.secondaryText)
                }
                JourneyOverview(completed: store.completedCount, total: store.lessons.count)
                Button(action: { onDone() }) {
                    Text("Back to Your Day").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Practise This Session Again") {
                    store.start(lesson.id)
                }
                .frame(minHeight: 44)
                Text("There is no streak to protect. Your progress will be here when you return.")
                    .font(.footnote).foregroundStyle(Palette.secondaryText)
            }
            .padding(24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
    }
}

#Preview("Chess Break Session") {
    let store = JourneyStore(saveURL: nil)
    let _ = store.lessons.first.map { store.start($0.id) }
    LessonPlayerView(store: store, themeIndex: 0)
}

#Preview("Chess Break Home") {
    LearningHomeView(session: AppSession(game: GameModel(saveURL: nil), journey: JourneyStore(saveURL: nil)))
        .foregroundStyle(.white)
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
}
