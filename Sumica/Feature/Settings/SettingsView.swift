import SwiftUI

struct SettingsView: View {
    @State var model: SettingsViewModel
    let open: (AppViewModel.Sheet) -> Void
    @State private var isConfirmingReset = false
    private static let website = URL(string: "https://omomi-moti.github.io/Sumica/")!
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 26

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                SheetTitle(title: Copy.settings)
                schedules
                pace
                music
                VStack(spacing: 0) {
                    row(Copy.timeTravel, symbol: "clock.arrow.circlepath") { model.openTimeTravel() }
                    Divider()
                    reset
                }
                links
            }
            .padding(24)
            .padding(.top, 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .confirmationDialog(Copy.resetTitle, isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button(Copy.resetConfirm, role: .destructive) { model.reset() }
            Button(Copy.cancel, role: .cancel) {}
        } message: {
            Text(Copy.resetNote)
        }
    }

    private var schedules: some View {
        VStack(spacing: 0) {
            row(Copy.cleaningDaysRow, symbol: "calendar") { open(.cleaningDays) }
            Divider()
            row(Copy.pickupDaysRow, symbol: "trash") { open(.pickupDays) }
            Divider()
            row(Copy.away, symbol: "suitcase", note: model.awayNote) { open(.away) }
        }
    }

    private func row(_ title: String, symbol: String, note: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, symbol: symbol, note: note, mark: "chevron.right") }
            .buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, symbol: String, note: String? = nil, mark: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(minWidth: iconWidth)
            EdgeRow {
                Text(title).font(.ui(18)).multilineTextAlignment(.leading)
            } trailing: {
                if let note { Text(note).font(.ui(14)).foregroundStyle(Color.note) }
            }
            Image(systemName: mark).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.note)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }

    /// ホームページのページを Safari で開く。アプリの中では読み込まない
    private var links: some View {
        VStack(spacing: 0) {
            link(Copy.privacyPolicy, symbol: "hand.raised", page: "privacy.html")
            Divider()
            link(Copy.support, symbol: "questionmark.circle", page: "support.html")
        }
    }

    private func link(_ title: String, symbol: String, page: String) -> some View {
        Link(destination: Self.website.appending(path: page)) { rowLabel(title, symbol: symbol, mark: "arrow.up.right") }
            .buttonStyle(.plain)
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.paceTitle).font(.ui(18))
            ButtonRow(spacing: 8) {
                ForEach(Copy.paces, id: \.value) { option in
                    choice(option.label, isSelected: model.pace == option.value) { model.pace = option.value }
                }
            }
            .sensoryFeedback(.selection, trigger: model.pace)
            Text(model.paceNote).font(.ui(13)).foregroundStyle(Color.note).contentTransition(.numericText())
        }
        .animation(.snappy, value: model.pace)
    }

    private var music: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.musicTitle).font(.ui(18))
            VStack(spacing: 8) {
                choice(Copy.musicByTime, isSelected: model.music == nil) { model.music = nil }
                ButtonRow(spacing: 8) {
                    ForEach(MusicMood.allCases, id: \.self) { mood in
                        choice(Copy.mood(mood), isSelected: model.music == mood) { model.music = mood }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: model.music)
            Text(model.musicNote).font(.ui(13)).foregroundStyle(Color.note)
        }
        .animation(.snappy, value: model.music)
    }

    private func choice(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.ui(15))
                .foregroundStyle(isSelected ? Palette.ink.color : .primary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(isSelected ? AnyShapeStyle(Palette.warmth.color) : AnyShapeStyle(Color.softFill), in: .rect(cornerRadius: 18))
                .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var reset: some View {
        Button { isConfirmingReset = true } label: {
            HStack {
                Text(Copy.reset).font(.ui(16))
                Spacer()
                Image(systemName: "arrow.counterclockwise")
            }
            .foregroundStyle(Palette.alert)
            .padding(.vertical, 6)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
