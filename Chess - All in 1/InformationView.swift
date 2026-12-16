import SwiftUI

struct InformationView: View {
    @Environment(\.chessPalette) private var palette
    let game: GameModel
    let journey: JourneyStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                Section("Chess Break Sessions") {
                    Text("Open the Learn tab and tap Start Break, or choose any session there, for a short Learn → Practise → Challenge session. All 30 sessions are free and available offline; there is no countdown.")
                    Text("Hints reveal one step at a time: Notice, Understand, then Show the Move. A dashed outline identifies the suggested piece, and an arrow marks its destination. You still make the move yourself.")
                    Text("Any legal move that meets the stated goal is accepted. A different legal move keeps the position unchanged so you can try again.")
                    Text("Sessions remember where you stopped. Independent challenges are solved without hints or retries. Completed sessions stay completed when you revisit them, and days away never reset progress.")
                }
                Section("How to Play") {
                    Text("Choose Vs Computer or Pass and Play. Select one of your pieces, then select a legal destination. White moves first.")
                    Text("A dot marks a legal empty destination; a ring marks a capture. A solid square outline marks your selection. Dashed outlines show a hint. An exclamation mark identifies a checked king.")
                    Text("Use Hint for a suggested move, Undo to take back a turn, and Flip to rotate the board. Against the computer, Undo takes back your move and its reply.")
                    Text("The clock starts when you enter a new game. It runs while choosing a promotion or a hint. The back button (Save & Menu), switching apps, and device interruptions pause play and the computer. Saved games reopen paused.")
                    Text("Your new-game settings apply only when starting a new game. Changing board theme, haptics, and move markers also updates the current game.")
                }
                Section("Draws") {
                    Text("Stalemate and recognized insufficient-material positions end automatically. Fivefold repetition and 75 moves by each side without a pawn move or capture also end automatically; checkmate takes precedence.")
                    Text("The options menu (•••) at the top right of a game offers Claim Draw when threefold repetition or the 50-move rule permits it, including an indicated intended move. Confirming ends the game. The computer claims available draws on its turn.")
                    Text("If a clock expires, the result is a draw when the opponent lacks mating material. This is a casual offline game with undo and pausing, not a tournament clock.")
                }
                Section("Privacy Policy") {
                    PrivacyPolicyContent()
                    if let url = AppIdentity.privacyURL {
                        Link("View Published Privacy Policy", destination: url)
                    }
                }
                Section("Support") {
                    Text("If something goes wrong, include your device model, system version, and the moves leading to the issue. Avoid sending personal or sensitive information.")
                    if let url = AppIdentity.supportURL {
                        Link("Visit Support", destination: url)
                    }
                    if let email = AppIdentity.supportEmail,
                       let url = URL(string: "mailto:" + email) {
                        Link("Email Support", destination: url)
                    }
                }
                Section("Local Data") {
                    Text("Delete the saved game, move history, preferences, and learning progress stored by this app on this device. This cannot be undone.")
                    Button("Delete Saved Data", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Delete all saved data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button("Delete Saved Data", role: .destructive) {
                                game.deleteLocalData()
                                journey.resetProgress()
                                UserDefaults.standard.removeObject(forKey: "appAppearance")
                                UserDefaults.standard.removeObject(forKey: "learningHaptics")
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: { Text("Your saved game, preferences, and learning progress will be removed from this device.") }
                }
                Section("About") {
                    Text(AppIdentity.name).font(.headline)
                    Text("Short offline chess lessons, a computer opponent, and local pass-and-play. No account or internet connection is needed.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.bg)
            .navigationTitle("Help & Privacy")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct PrivacyPolicyContent: View {
    var body: some View {
        Group {
            Text("This app does not collect, transmit, sell, or share personal data. It has no accounts, advertising, tracking, analytics, or third-party SDKs.")
            Text("Your game position, move history, clocks, preferences, and learning progress are stored locally on your device so you can resume. Game data remains until replaced by another game or removed with Delete Saved Data. Learning progress remains until removed with Delete Learning Progress or Delete Saved Data. The operating system may include app data in device backups according to your backup settings.")
            Text("No camera, microphone, contacts, location, or photo-library access is requested. Links to external support or privacy pages open outside the game and are governed by those websites’ policies.")
            Text("If you choose to contact support, the information you send is used to respond to your request. Do not include sensitive information.")
        }
        .font(.body)
    }
}

#Preview {
    InformationView(game: GameModel(saveURL: nil), journey: JourneyStore(saveURL: nil))
}
