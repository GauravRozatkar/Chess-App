import SwiftUI

enum DashboardTab: Hashable {
    case home, learn, play, progress
}

struct LearningHomeView: View {
    let session: AppSession
    @State private var selectedTab: DashboardTab = .home
    @State private var showLesson = false
    @State private var previewLesson: BreakLesson?
    @State private var pendingLessonID: String?

    private func startLesson(_ id: String) {
        session.journey.start(id)
        showLesson = true
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                DashboardNavigation(title: AppIdentity.name, session: session) {
                    CompactHomeView(session: session, onStart: startLesson, onPreview: { previewLesson = $0 },
                                    onProgress: { selectedTab = .progress })
                }
            }
            Tab("Learn", systemImage: "book.closed.fill", value: .learn) {
                DashboardNavigation(title: "Learn", session: session) {
                    LessonLibraryView(store: session.journey) { id in
                        previewLesson = session.journey.lessons.first { $0.id == id }
                    }
                }
            }
            Tab("Play", systemImage: "checkerboard.rectangle", value: .play) {
                DashboardNavigation(title: "Play", session: session) {
                    HomeView(game: session.game,
                             onResume: { session.inGame = true },
                             onStart: { session.game.newGame(); session.inGame = true })
                }
            }
            Tab("Progress", systemImage: "chart.bar.fill", value: .progress) {
                DashboardNavigation(title: "Progress", session: session) {
                    JourneyProgressView(store: session.journey)
                }
            }
        }
        .sheet(item: $previewLesson, onDismiss: {
            if let id = pendingLessonID {
                pendingLessonID = nil
                startLesson(id)
            }
        }) { lesson in
            LessonPreviewSheet(lesson: lesson) {
                pendingLessonID = lesson.id
                previewLesson = nil
            }
        }
        .fullScreenCover(isPresented: $showLesson) {
            LessonPlayerView(store: session.journey, themeIndex: session.game.themeIndex)
        }
        .alert("Learning progress", isPresented: Binding(
            get: { !showLesson && session.journey.storageMessage != nil },
            set: { if !$0 { session.journey.storageMessage = nil } }
        )) {
            Button("Dismiss", role: .cancel) { session.journey.storageMessage = nil }
        } message: { Text(session.journey.storageMessage ?? "") }
    }
}

struct DashboardNavigation<Content: View>: View {
    let title: String
    let session: AppSession
    @ViewBuilder let content: Content
    @State private var showAppearance = false
    @State private var showHelp = false
    @State private var showHowItWorks = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Appearance", systemImage: "circle.lefthalf.filled") { showAppearance = true }
                            Button("How it works", systemImage: "sparkles") { showHowItWorks = true }
                            Button("Help & Privacy", systemImage: "questionmark.circle") { showHelp = true }
                        } label: {
                            Label("Settings & Help", systemImage: "gearshape")
                        }
                        .accessibilityIdentifier("dashboardSettings")
                    }
                }
        }
        .sheet(isPresented: $showAppearance) { AppearanceSettingsView() }
        .sheet(isPresented: $showHelp) { InformationView(game: session.game, journey: session.journey) }
        .sheet(isPresented: $showHowItWorks) { HowItWorksView() }
    }
}

struct CompactHomeView: View {
    let session: AppSession
    let onStart: (String) -> Void
    let onPreview: (BreakLesson) -> Void
    let onProgress: () -> Void
    @Environment(\.chessPalette) private var palette
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Ready for a chess break?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if session.journey.contentUnavailable {
                    ContentUnavailableView("Lessons unavailable", systemImage: "book.closed",
                                           description: Text("You can still play a full game in Play."))
                } else if let lesson = session.journey.suggestedLesson {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("YOUR NEXT BREAK").font(.caption.bold()).foregroundStyle(palette.accent)
                                Text(lesson.title).font(.title2.bold())
                                Text(lesson.concept.title).font(.subheadline).foregroundStyle(.secondary)
                                Text("About 5 min · No timer").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !textSize.isAccessibilitySize {
                                Button { onPreview(lesson) } label: {
                                    PositionThumbnail(state: lesson.exercises[0].state)
                                        .frame(width: 112, height: 112)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Preview this lesson")
                            }
                        }
                        Button {
                            onStart(lesson.id)
                        } label: {
                            Label(session.journey.activeLesson?.id == lesson.id && session.journey.activeRun?.finished == false
                                  ? "Continue" : "Start Break", systemImage: "play.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glassProminent)
                        .foregroundStyle(palette.buttonText)
                        .accessibilityIdentifier("startBreak")
                        Button("Preview lesson") { onPreview(lesson) }
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .padding(20)
                    .background(palette.card, in: RoundedRectangle(cornerRadius: 24))
                    Button(action: { onProgress() }) {
                        JourneyOverview(completed: session.journey.completedCount, total: session.journey.lessons.count)
                            .padding(16)
                            .background(palette.card, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens your progress")
                }
                if session.game.canResume {
                    Button { session.inGame = true } label: {
                        Label("Resume Game", systemImage: "play.circle.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(palette.bg.ignoresSafeArea())
    }
}

struct PositionThumbnail: View {
    let state: ChessState
    @Environment(\.chessPalette) private var palette

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height) / 8
            let theme = palette.boardTheme(index: 0)
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { column in
                            ZStack {
                                Rectangle().fill((row + column).isMultiple(of: 2) ? theme.light : theme.dark)
                                if let piece = state[Pos(r: row, c: column)] {
                                    PieceGlyph(piece: piece, size: size)
                                }
                            }.frame(width: size, height: size)
                        }
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

struct LessonPreviewSheet: View {
    @Environment(\.chessPalette) private var palette
    let lesson: BreakLesson
    let onStart: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PositionThumbnail(state: lesson.exercises[0].state)
                        .frame(width: 200, height: 200)
                        .frame(maxWidth: .infinity)
                    Text(lesson.title).font(.title.bold())
                    Text(lesson.exercises[0].prompt).font(.headline)
                    Label("Learn · Practise · Challenge", systemImage: "square.stack.3d.up")
                    Text("About five minutes. Hints are available whenever you need them.")
                        .foregroundStyle(.secondary)
                    Button(action: { onStart() }) {
                        Text("Open Session").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .foregroundStyle(palette.buttonText)
                    .accessibilityIdentifier("openLesson")
                }
                .padding(24)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Lesson Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

struct HowItWorksView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Label("Learn one useful pattern.", systemImage: "lightbulb")
                Label("Practise in a different position.", systemImage: "checkerboard.rectangle")
                Label("Try the challenge on your own.", systemImage: "flag.checkered")
                Section {
                    Text("Tap a piece, then a marked legal destination. Use Notice, Understand, or Show the move for help.")
                    Text("Your place is saved. Take a break whenever you want.")
                }
            }
            .navigationTitle("How it works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct JourneyOverview: View {
    let completed: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Your progress").font(.subheadline)
                Spacer()
                Text("\(completed) / \(total)").font(.headline.monospacedDigit())
            }
            ProgressView(value: Double(completed), total: Double(max(1, total)))
                .accessibilityLabel("Sessions completed")
                .accessibilityValue("\(completed) of \(total)")
        }
    }
}

struct ConceptProgressRow: View {
    let concept: LearningConcept
    let completed: Int
    let independent: Int
    @Environment(\.chessPalette) private var palette

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: concept.symbol).font(.title2).foregroundStyle(palette.accent)
                .frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(concept.title).font(.headline)
                Text(independent == 1 ? "\(completed) of 6 · 1 independent challenge" : "\(completed) of 6 · \(independent) independent challenges")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

enum LessonFilter: String, CaseIterable, Identifiable {
    case all, inProgress, completed
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .inProgress: "In Progress"
        case .completed: "Completed"
        }
    }
}

struct LessonLibraryView: View {
    @Environment(\.chessPalette) private var palette
    let store: JourneyStore
    let onOpen: (String) -> Void
    @State private var filter = LessonFilter.all

    private var visibleChapters: [LessonChapter] {
        store.chapters.compactMap { chapter in
            let lessons = chapter.lessons.filter { lesson in
                switch filter {
                case .all: true
                case .inProgress: store.progress.runs[lesson.id]?.finished == false
                case .completed: store.progress.completed.contains(lesson.id)
                }
            }
            return lessons.isEmpty ? nil : LessonChapter(concept: chapter.concept, lessons: lessons)
        }
    }

    var body: some View {
        let chapters = visibleChapters
        List {
            Section {
                LessonFilterPicker(selection: $filter)
            }
            if chapters.isEmpty {
                ContentUnavailableView(filter == .completed ? "No completed sessions yet" : "No sessions in progress",
                                       systemImage: "book.closed",
                                       description: Text("Choose All to find your next break."))
            }
            ForEach(chapters) { chapter in
                Section {
                    ForEach(chapter.lessons) { lesson in
                        Button { onOpen(lesson.id) } label: {
                            LessonLibraryRow(lesson: lesson,
                                             completed: store.progress.completed.contains(lesson.id),
                                             independent: store.progress.independent.contains(lesson.id),
                                             hasRun: store.progress.runs[lesson.id]?.finished == false)
                        }
                        .foregroundStyle(.primary)
                    }
                } header: { Text(chapter.concept.title).textCase(nil) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.bg)
    }
}

struct LessonFilterPicker: View {
    @Binding var selection: LessonFilter
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
        .accessibilityIdentifier("lessonFilter")
    }

    private var picker: some View {
        Picker("Sessions", selection: $selection) {
            ForEach(LessonFilter.allCases) { item in Text(item.title).tag(item) }
        }
    }
}

struct LessonLibraryRow: View {
    @Environment(\.chessPalette) private var palette
    let lesson: BreakLesson
    let completed: Bool
    let independent: Bool
    let hasRun: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("SESSION \(lesson.number) · ABOUT 5 MIN").font(.caption).foregroundStyle(palette.secondaryText)
            Text(lesson.title).font(.headline)
            Label(independent ? "Independent challenge solved" : (completed ? "Completed · revisit anytime" : (hasRun ? "Continue session" : "Ready when you are")),
                  systemImage: independent ? "checkmark.seal" : (completed ? "checkmark.circle" : "play.circle"))
                .font(.caption)
                .foregroundStyle(palette.secondaryText)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct JourneyProgressView: View {
    @Environment(\.chessPalette) private var palette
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
                    .accessibilityIdentifier("deleteLearningProgress")
                    // Attached to the button (not the List) so the dialog is anchored to
                    // the row that was tapped instead of appearing at the top of the screen.
                    .confirmationDialog("Delete learning progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Delete Learning Progress", role: .destructive) { store.resetProgress() }
                        Button("Cancel", role: .cancel) {}
                    } message: { Text("Completed sessions, independent challenges, and unfinished lessons will be removed from this device.") }
            } footer: { Text("This resets your sessions and learning progress. Your regular chess game is kept.") }
        }
        .scrollContentBackground(.hidden)
        .background(palette.bg)
        .navigationTitle("Progress")
    }
}

struct LessonPlayerView: View {
    @Environment(\.chessPalette) private var palette
    let store: JourneyStore
    let themeIndex: Int
    @Environment(\.dismiss) private var dismiss
    @AppStorage("learningHaptics") private var haptics = true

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
            .background(palette.bg.ignoresSafeArea())
        }
        .tint(palette.accent)
        .sensoryFeedback(.success, trigger: store.activeRun?.solved == true) { _, solved in solved && haptics }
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
    @Environment(\.chessPalette) private var palette
    let lesson: BreakLesson
    let stage: Int
    let side: PieceColor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SESSION \(lesson.number) · STEP \(stage + 1) OF 3")
                .font(.caption.bold()).foregroundStyle(palette.accent)
            Text(lesson.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(stage == 0 ? "Learn" : (stage == 1 ? "Practise" : "Challenge")).font(.headline)
            Text("\(side.name) to move").font(.subheadline).foregroundStyle(palette.secondaryText)
            ProgressView(value: Double(stage + 1), total: 3)
                .tint(palette.accent)
                .accessibilityLabel("Session step")
                .accessibilityValue("\(stage + 1) of 3")
        }
    }
}

struct LessonInstructionView: View {
    @Environment(\.chessPalette) private var palette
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
                    Text(hint).font(.body).foregroundStyle(palette.secondaryText)
                        .accessibilityIdentifier("lessonHintText")
                }
            }
            if store.activeRun?.stage == 0 {
                Text(lesson.concept.teaching).font(.body)
            } else {
                Text(store.activeRun?.stage == 1 ? "A new position, the same idea. Look for the pattern." : "Try this one on your own. Hints are always available if you need them.")
                    .font(.body).foregroundStyle(palette.secondaryText)
            }
            Text("Select a piece, then a marked legal destination. Other legal solutions that meet the goal are accepted.")
                .font(.footnote).foregroundStyle(palette.secondaryText)
        }
        .onChange(of: store.activeRun?.solved) { _, solved in if solved == true { feedbackFocused = true } }
        .onChange(of: store.activeRun?.retries) { _, _ in if store.feedback != nil { feedbackFocused = true } }
    }
}

struct LessonActionBar: View {
    @Environment(\.chessPalette) private var palette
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
                    Text(hint).font(.callout).foregroundStyle(palette.secondaryText)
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
                .buttonStyle(.glassProminent)
                .foregroundStyle(palette.buttonText)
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
        .background(palette.card)
        .onChange(of: store.activeRun?.solved) { _, solved in if solved == true { feedbackFocused = true } }
        .onChange(of: store.activeRun?.retries) { _, _ in if store.feedback != nil { feedbackFocused = true } }
    }
}

struct TrainingBoard: View {
    @Environment(\.chessPalette) private var palette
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
                                           theme: palette.boardTheme(index: themeIndex),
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
                        .font(.system(size: min(20, size * 0.35), weight: .bold))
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
    @Environment(\.chessPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let store: JourneyStore
    let lesson: BreakLesson
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "checkmark.seal")
                    .font(.largeTitle)
                    .scaleEffect(appeared ? 1 : 0.85)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: appeared)
                    .onAppear { appeared = true }
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("A little stronger.\nA break well spent.")
                    .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(lesson.title).font(.title2.bold())
                Text(lesson.concept.success).font(.body)
                if store.activeRun?.results.last.map({ $0.hintsUsed == 0 && $0.retries == 0 }) == true {
                    Label("Challenge solved independently", systemImage: "checkmark.circle")
                        .font(.headline).foregroundStyle(palette.accent)
                } else {
                    Text("You worked through the pattern. Revisit this session whenever you want to try the challenge without help.")
                        .font(.body).foregroundStyle(palette.secondaryText)
                }
                JourneyOverview(completed: store.completedCount, total: store.lessons.count)
                Button(action: { onDone() }) {
                    Text("Back to Your Day").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(palette.buttonText)
                Button("Practise This Session Again") {
                    store.start(lesson.id)
                }
                .frame(minHeight: 44)
                Text("There is no streak to protect. Your progress will be here when you return.")
                    .font(.footnote).foregroundStyle(palette.secondaryText)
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
        .modifier(AppAppearanceModifier())
}
