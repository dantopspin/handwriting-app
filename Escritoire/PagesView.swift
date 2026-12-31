import SwiftData
import SwiftUI

/// The first screen: the latest page on top, what to write for, and everything written before.
struct PagesView: View {
    @Query(sort: \Letter.lastWritten, order: .reverse) private var letters: [Letter]
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @AppStorage("defaultHand") private var defaultHand = ""
    @State private var path = NavigationPath()
    @State private var isSearching = false
    @State private var isShowingSettings = false
    @State private var deleting: Letter?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    latest
                    occasions
                    if letters.count > 1 { rows(Array(letters.dropFirst())) }
                }
                .padding(.vertical, 12)
            }
            .screenBackground()
            .navigationTitle("Pages")
            .navigationDestination(for: Letter.self) { LetterView(letter: $0) }
            .navigationDestination(for: Occasion.self) { occasion in
                ReadyTextGrid(occasion: occasion, hand: hand(for: occasion), blank: { start(occasion) }) { start(occasion, with: $0.text) }
                    .screenBackground()
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !letters.isEmpty {
                        Button("Search", systemImage: "magnifyingglass") { isSearching = true }
                    }
                    Button("Settings", systemImage: "slider.horizontal.3") { isShowingSettings = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("New page") { start(.everyday) }
                    .buttonStyle(MainButtonStyle())
                    .padding(.horizontal)
                    .padding(.vertical, 8)
            }
            .sheet(isPresented: $isSearching) { SearchView(letters: letters) { path.append($0) } }
            .sheet(isPresented: $isShowingSettings) { SettingsView() }
            .alert("Delete this page?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting) { letter in
                Button("Delete page", role: .destructive) {
                    withAnimation { context.delete(letter) }
                    try? context.save()
                }
                Button("Cancel", role: .cancel) {}
            } message: { letter in
                Text("“\(letter.title)” can’t be brought back.")
            }
        }
    }

    private func start(_ occasion: Occasion, with text: String = "") {
        path.append(Letter(occasion: occasion, hand: hand(for: occasion), text: text))
    }

    private func hand(for occasion: Occasion) -> HandChoice { HandChoice(rawValue: defaultHand) ?? occasion.hand }

    @ViewBuilder private var latest: some View {
        if let letter = letters.first {
            NavigationLink(value: letter) {
                VStack(spacing: 18) {
                    PaperStack(paper: letter.paper)
                        .overlay {
                            LetterPreview(letter: letter).padding(1).fadesOut(above: letter.paper)
                        }
                        .frame(height: 206)
                        .padding(.horizontal, 20)
                    SideBySide {
                        Text(letter.title).font(.headline).lineLimit(1)
                        Text("\(letter.occasion.name), \(letter.lastWritten.shortDay)").foregroundStyle(.secondary).font(.callout)
                    }
                }
                .padding(.horizontal)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu { deleteButton(letter) }
        } else {
            VStack(spacing: 18) {
                PaperStack()
                    .overlay { HandLine(text: "Dear you,", hand: .easy, ink: .blueBlack).frame(width: 190, height: 60) }
                    .frame(height: 206)
                    .padding(.horizontal, 20)
                Text("Your pages will be kept here. Choose what the first one is for.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal)
        }
    }

    private var occasions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Write for").font(.title3.bold()).padding(.horizontal).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Occasion.allCases) { occasion in
                        NavigationLink(value: occasion) { OccasionTile(occasion: occasion) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 6)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func rows(_ letters: [Letter]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(letters) { letter in
                NavigationLink(value: letter) { LetterRow(letter: letter) }
                    .buttonStyle(.plain)
                    .contextMenu { deleteButton(letter) }
                if letter.id != letters.last?.id { Divider().padding(.leading, 67) }
            }
        }
        .background(scheme == .dark ? Color(red: 0.165, green: 0.169, blue: 0.188) : .white, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.06), radius: 8, y: 4)
        .padding(.horizontal)
    }

    private func deleteButton(_ letter: Letter) -> some View {
        Button("Delete page", systemImage: "trash", role: .destructive) { deleting = letter }
    }
}

/// Finds pages by any word in them.
private struct SearchView: View {
    let letters: [Letter]
    let open: (Letter) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var isActive = true

    private var found: [Letter] {
        let term = search.trimmingCharacters(in: .whitespaces)
        return term.isEmpty ? letters : letters.filter { $0.text.localizedStandardContains(term) }
    }

    var body: some View {
        NavigationStack {
            List(found) { letter in
                Button {
                    dismiss()
                    open(letter)
                } label: { LetterRow(letter: letter) }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
            }
            .overlay { if found.isEmpty { ContentUnavailableView.search(text: search) } }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, isPresented: $isActive, placement: .navigationBarDrawer(displayMode: .always), prompt: "Any word on a page")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct OccasionTile: View {
    let occasion: Occasion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                PaperSheet(paper: occasion.paper.plain).padding(.horizontal, 8).offset(y: 8)
                PaperSheet(paper: occasion.paper.plain).padding(.horizontal, 4).offset(y: 4)
                PaperSheet(paper: occasion.paper)
                HandLine(text: occasion.sample, hand: occasion.hand, pen: occasion.pen, ink: occasion.ink)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 24)
            }
            .frame(width: 112, height: 82)
            .padding(.bottom, 8)
            Text(occasion.name).font(.callout.weight(.medium)).lineLimit(1).fixedSize()
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct LetterRow: View {
    let letter: Letter
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            PaperSheet(paper: letter.paper, radius: 2)
                .overlay { LetterPreview(letter: letter) }
                .frame(width: 37, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(letter.title).fontWeight(.medium).lineLimit(1)
                Text(letter.occasion.name).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !typeSize.isAccessibilitySize {
                Text(letter.lastWritten.shortDay).font(.callout).foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal)
        .padding(.vertical, 13)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension Date {
    /// "today", a weekday in the last week, or a short date.
    var shortDay: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return String(localized: "today") }
        let days = calendar.dateComponents([.day], from: self, to: .now).day ?? 0
        return days < 6 ? formatted(.dateTime.weekday(.abbreviated)) : formatted(.dateTime.day().month(.abbreviated))
    }
}
