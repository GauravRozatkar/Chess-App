import SwiftUI

@main
struct MyApp: App {
    @State private var session = AppSession()

    var body: some Scene {
        WindowGroup {
            ContentView(session: session)
        }
    }
}
