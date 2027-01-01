import SwiftData
import SwiftUI

/// Every page, newest first.
struct AllPagesView: View {
    let letters: [Letter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSearching = false
    @State private var deleting: Letter?

    private struct Period: Identifiable {
        let id: String
        var letters: [Letter]
    }

    /// The letters come in order, so each period is one run of them.
    private var periods: [Period] {
        letters.reduce(into: []) { periods, letter in
            let name = letter.lastWritten.period
            if periods.last?.id == name { periods[periods.count - 1].letters.append(letter) } else { periods.append(Period(id: name, letters: [letter])) }
        }
    }

    var body: some View {
        Group {
            if isSearching {
                SearchView(letters: letters, deleting: $deleting) { show(search: false) }
            } else {
                PageList {
                    ForEach(periods) { period in
                        Section { PageRows(letters: period.letters, deleting: $deleting) } header: { ListHeading(period.id) }
                    }
                }
                .overlay {
                    if letters.isEmpty { Text("No pages yet").brandType(.heading).foregroundStyle(Brand.Colors.onDesk) }
                }
            }
        }
        .deskBackground()
        .navigationTitle("All letters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isSearching ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Search", systemImage: "magnifyingglass") { show(search: true) }.disabled(letters.isEmpty)
            }
        }
        .asksBeforeDeleting($deleting)
    }

    private func show(search: Bool) {
        withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { isSearching = search }
    }
}

/// Finds pages by any word in them, on the screen it was opened from.
struct SearchView: View {
    let letters: [Letter]
    @Binding var deleting: Letter?
    let close: () -> Void
    @State private var search = ""
    @FocusState private var isTyping: Bool

    private var term: String { search.trimmingCharacters(in: .whitespaces) }
    private var found: [Letter] { term.isEmpty ? letters : letters.filter { $0.text.localizedStandardContains(term) } }

    var body: some View {
        let found = found
        VStack(spacing: 0) {
            HStack(spacing: Brand.Space.pair) {
                HStack(spacing: Brand.Space.pair) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Brand.Colors.text).accessibilityHidden(true)
                    TextField("Search", text: $search, prompt: Text("Any word on a page").foregroundStyle(Brand.Colors.textQuiet))
                        .focused($isTyping)
                        .submitLabel(.search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, Brand.Space.inset)
                .frame(minHeight: Brand.Size.touch)
                .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
                .contentShape(.capsule)
                .onTapGesture { isTyping = true }
                DeskButton(name: "Close search", symbol: "xmark", action: close)
            }
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.bind)
            if found.isEmpty {
                VStack(spacing: Brand.Space.pair) {
                    Text("No page has “\(term)”").brandType(.heading)
                    Text("Try another word.").foregroundStyle(Brand.Colors.onDeskQuiet)
                }
                .foregroundStyle(Brand.Colors.onDesk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Brand.Space.section)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PageList {
                    Section { PageRows(letters: found, term: term, deleting: $deleting) } header: {
                        ListHeading(found.count == 1 ? String(localized: "1 page") : String(localized: "\(found.count) pages"))
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .onAppear { isTyping = true }
        .accessibilityAction(.escape, close)
    }
}

/// Cards of pages lying on the desk.
private struct PageList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { content }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, Brand.Space.inset, for: .scrollContent)
            .contentMargins(.top, Brand.Space.pair, for: .scrollContent)
            .listSectionSpacing(Brand.Space.pair)
    }
}

private struct ListHeading: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        Text(name)
            .brandType(.name)
            .foregroundStyle(Brand.Colors.onDesk)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: Brand.Space.pair, leading: 0, bottom: Brand.Space.pair, trailing: 0))
    }
}

private struct PageRows: View {
    let letters: [Letter]
    var term = ""
    @Binding var deleting: Letter?

    var body: some View {
        ForEach(letters) { letter in
            NavigationLink(value: letter) { PageRow(letter: letter, term: term) }
                .navigationLinkIndicatorVisibility(.hidden)
                .listRowInsets(EdgeInsets(top: Brand.Space.pair, leading: Brand.Space.inset, bottom: Brand.Space.pair, trailing: Brand.Space.inset))
                .listRowBackground(Brand.Colors.surface)
                .swipeActions(edge: .trailing) {
                    // Without the destructive role: the row must stay until the question is answered.
                    Button("Delete page", systemImage: "trash") { deleting = letter }.labelStyle(.iconOnly).tint(.red)
                }
                .contextMenu { DeleteButton { deleting = letter } }
        }
    }
}

private struct PageRow: View {
    let letter: Letter
    let term: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Brand.Space.item) {
            PaperSheet(paper: letter.paper, radius: Brand.Radius.paper)
                .overlay { LetterPreview(letter: letter).fadesOut(above: letter.paper).clipShape(.rect(cornerRadius: Brand.Radius.paper)) }
                .frame(width: 42, height: 54)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Brand.Size.ring) {
                SideBySide {
                    Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.text).lineLimit(1)
                    Text(letter.lastWritten.shortTime).brandType(.note).foregroundStyle(Brand.Colors.textQuiet).fixedSize()
                }
                Text(term.isEmpty ? AttributedString(letter.beginning) : letter.excerpt(of: term))
                    .brandType(.note)
                    .foregroundStyle(Brand.Colors.textQuiet)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct DeleteButton: View {
    let action: () -> Void
    var body: some View { Button("Delete page", systemImage: "trash", role: .destructive, action: action) }
}

extension View {
    func asksBeforeDeleting(_ letter: Binding<Letter?>) -> some View { modifier(DeleteQuestion(letter: letter)) }
}

private struct DeleteQuestion: ViewModifier {
    @Binding var letter: Letter?
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.alert("Delete this page?", isPresented: Binding { letter != nil } set: { if !$0 { letter = nil } }, presenting: letter) { letter in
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

extension Letter {
    private var lines: [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// What the page says after its title.
    var beginning: String { lines.dropFirst().first ?? occasion.name }

    /// The words around what was searched for, with it highlighted.
    func excerpt(of term: String) -> AttributedString {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        guard let line = lines.first(where: { $0.range(of: term, options: options, locale: .current) != nil }),
              let match = line.range(of: term, options: options, locale: .current) else { return AttributedString(beginning) }
        // Starts with the sentence, or close to the word when that is far away.
        var start = line[..<match.lowerBound].lastIndex { ".!?".contains($0) }.map(line.index(after:)) ?? line.startIndex
        var isCut = false
        if line.distance(from: start, to: match.lowerBound) > 22 {
            let near = line.index(match.lowerBound, offsetBy: -16)
            start = line[near..<match.lowerBound].firstIndex(of: " ") ?? near
            isCut = true
        }
        let before = line[start..<match.lowerBound].drop { $0 == " " }
        var found = AttributedString(line[match])
        found.backgroundColor = Color(light: 0xFFE066, dark: 0x6B5A12)
        found.foregroundColor = Color.primary
        return AttributedString((isCut ? "…" : "") + before) + found + AttributedString(line[match.upperBound...])
    }
}

extension Date {
    /// Full days between this one and today.
    private var age: Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: self), to: calendar.startOfDay(for: .now)).day ?? 0
    }

    /// "today", a weekday in the last week, or a short date.
    var shortDay: String { age <= 0 ? String(localized: "today") : shortTime }

    /// The time today, a weekday in the last week, or a short date.
    var shortTime: String {
        if age <= 0 { return formatted(date: .omitted, time: .shortened) }
        return age < 7 ? formatted(.dateTime.weekday(.abbreviated)) : formatted(.dateTime.day().month(.abbreviated))
    }

    /// The heading this day comes under in the list of all pages.
    var period: String {
        if age <= 0 { return String(localized: "Today") }
        if age < 7 { return String(localized: "This week") }
        let calendar = Calendar.current
        if calendar.isDate(self, equalTo: .now, toGranularity: .month) {
            return String(localized: "Earlier in \(formatted(.dateTime.month(.wide)))")
        }
        return calendar.isDate(self, equalTo: .now, toGranularity: .year) ? formatted(.dateTime.month(.wide)) : formatted(.dateTime.month(.wide).year())
    }
}
