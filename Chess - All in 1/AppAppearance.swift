import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark, night
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        case .night: "Night"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark, .night: .dark
        }
    }
}

struct Palette {
    let bg: Color
    let card: Color
    let accent: Color
    let secondaryText: Color
    let isNight: Bool
    let buttonText: Color

    init(appearance: AppAppearance = .system, systemScheme: ColorScheme = .light) {
        isNight = appearance == .night
        let dark = (appearance.scheme ?? systemScheme) == .dark
        buttonText = dark ? .black : .white
        if isNight {
            bg = Color(red: 0.035, green: 0.04, blue: 0.035)
            card = Color(red: 0.075, green: 0.085, blue: 0.075)
            accent = Color(red: 0.66, green: 0.75, blue: 0.53)
        } else if dark {
            bg = Color(red: 0.10, green: 0.115, blue: 0.105)
            card = Color(red: 0.15, green: 0.17, blue: 0.15)
            accent = Color(red: 0.64, green: 0.80, blue: 0.43)
        } else {
            bg = Color(red: 0.96, green: 0.97, blue: 0.94)
            card = .white
            accent = Color(red: 0.22, green: 0.39, blue: 0.12)
        }
        secondaryText = .secondary
    }

    func boardTheme(index: Int) -> BoardTheme {
        if isNight {
            return BoardTheme(name: "Night", light: Color(red: 0.64, green: 0.66, blue: 0.57),
                              dark: Color(red: 0.35, green: 0.41, blue: 0.30))
        }
        return BoardTheme.all[min(max(0, index), BoardTheme.all.count - 1)]
    }
}

extension EnvironmentValues {
    @Entry var chessPalette = Palette()
}

struct AppAppearanceModifier: ViewModifier {
    @AppStorage("appAppearance") private var storedAppearance = AppAppearance.system.rawValue
    @Environment(\.colorScheme) private var systemScheme

    private var appearance: AppAppearance { AppAppearance(rawValue: storedAppearance) ?? .system }

    func body(content: Content) -> some View {
        let palette = Palette(appearance: appearance, systemScheme: systemScheme)
        content
            .environment(\.chessPalette, palette)
            .tint(palette.accent)
            .preferredColorScheme(appearance.scheme)
    }
}

struct AppearanceSettingsView: View {
    @Environment(\.chessPalette) private var palette
    @AppStorage("appAppearance") private var storedAppearance = AppAppearance.system.rawValue
    @AppStorage("learningHaptics") private var haptics = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    ForEach(AppAppearance.allCases) { appearance in
                        Button {
                            storedAppearance = appearance.rawValue
                        } label: {
                            AppearanceOptionRow(appearance: appearance, selected: storedAppearance == appearance.rawValue)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(storedAppearance == appearance.rawValue ? .isSelected : [])
                        .accessibilityIdentifier("appearance_\(appearance.rawValue)")
                    }
                }
                Section {
                    Toggle("Lesson haptics", isOn: $haptics)
                } footer: {
                    Text("A gentle confirmation when you solve a position. Feedback always appears on screen too.")
                }
                Section {
                    Text("System follows your iPhone’s appearance. Night uses extra-dark surfaces and a softer board.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.bg)
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .modifier(AppAppearanceModifier())
    }
}

struct AppearanceOptionRow: View {
    let appearance: AppAppearance
    let selected: Bool
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let preview = Palette(appearance: appearance, systemScheme: systemScheme)
        HStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 12)
                .fill(preview.bg)
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(preview.accent)
                        .padding(10)
                }
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.secondary.opacity(0.35)))
                .frame(width: 56, height: 44)
                .accessibilityHidden(true)
            Text(appearance.title).frame(maxWidth: .infinity, alignment: .leading)
            if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
