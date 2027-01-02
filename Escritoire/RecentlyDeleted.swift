import SwiftData
import SwiftUI

extension Letter {
    /// How long a deleted letter can be put back.
    static let daysKept = 30

    func daysLeft(now: Date = .now) -> Int {
        guard let deletedOn else { return Self.daysKept }
        let left = Double(Self.daysKept) - now.timeIntervalSince(deletedOn) / 86_400
        return min(Self.daysKept, max(1, Int(left.rounded(.up))))
    }

    /// Letters that were deleted too long ago are gone for good.
    static func removeOld(in context: ModelContext, now: Date = .now) {
        let limit = now.addingTimeInterval(-Double(daysKept) * 86_400), never = Date.distantFuture
        let old = FetchDescriptor<Letter>(predicate: #Predicate { ($0.deletedOn ?? never) < limit })
        guard let letters = try? context.fetch(old), !letters.isEmpty else { return }
        letters.forEach(context.delete)
        // If this fails, they go the next time.
        try? context.save()
    }
}

struct DeleteButton: View {
    let action: () -> Void
    var body: some View { Button("Delete", systemImage: "trash", role: .destructive, action: action) }
}

extension View {
    /// Deletes what is put into `letter`, and offers a way back for a moment.
    func deletes(_ letter: Binding<Letter?>, undoAt edge: VerticalAlignment = .bottom, inset: CGFloat = Brand.Space.inset) -> some View {
        modifier(Deleting(letter: letter, edge: edge, inset: inset))
    }
}

private struct Deleting: ViewModifier {
    @Binding var letter: Letter?
    let edge: VerticalAlignment
    let inset: CGFloat
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var last: Letter?

    private var motion: Animation { reduceMotion ? Brand.Motion.reduced : Brand.Motion.change }

    func body(content: Content) -> some View {
        content
            .onChange(of: letter) {
                guard let letter else { return }
                self.letter = nil
                withAnimation(motion) {
                    letter.deletedOn = .now
                    last = letter
                }
                context.keep()
                AccessibilityNotification.Announcement(String(localized: "Letter deleted")).post()
            }
            .overlay(alignment: Alignment(horizontal: .center, vertical: edge)) {
                if let last {
                    bar(last)
                        .padding(edge == .top ? .top : .bottom, inset)
                        .transition(.opacity)
                }
            }
            .task(id: last?.deletedOn) {
                guard last != nil else { return }
                // With VoiceOver it takes longer to get there.
                try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 20 : 5))
                if !Task.isCancelled { withAnimation(motion) { last = nil } }
            }
    }

    private func bar(_ letter: Letter) -> some View {
        HStack(spacing: 0) {
            Text("Letter deleted").padding(.leading, Brand.Space.group)
            Button {
                withAnimation(motion) {
                    letter.deletedOn = nil
                    last = nil
                }
                context.keep()
            } label: {
                Text("Undo").fontWeight(.semibold).foregroundStyle(Color(hex: 0x8FB4FF))
                    .padding(.horizontal, Brand.Space.group)
                    .frame(minHeight: Brand.Size.touch)
                    .contentShape(.capsule)
            }
            .buttonStyle(ToolStyle())
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .background(Color(light: 0x1D1D1F, dark: 0x3A3B43), in: .capsule)
        .brandDepth(.lifted)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Deleted letters wait here for a month.
struct RecentlyDeletedView: View {
    static let filter = #Predicate<Letter> { $0.deletedOn != nil }

    @Query(filter: filter, sort: \Letter.deletedOn, order: .reverse) private var letters: [Letter]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var leaving: [Letter] = []

    var body: some View {
        PageList {
            Section {
                ForEach(letters) { letter in
                    row(letter)
                        .listRowInsets(EdgeInsets(top: Brand.Space.pair, leading: Brand.Space.inset, bottom: Brand.Space.pair, trailing: Brand.Space.inset))
                        .listRowBackground(Brand.Colors.surface)
                        .swipeActions(edge: .trailing) {
                            // Without the destructive role: the row must stay until the question is answered.
                            Button("Delete for good", systemImage: "trash") { leaving = [letter] }.labelStyle(.iconOnly).tint(.red)
                        }
                        .contextMenu {
                            Button("Put back", systemImage: "arrow.uturn.backward") { putBack(letter) }
                            Button("Delete for good", systemImage: "trash", role: .destructive) { leaving = [letter] }
                        }
                }
            } header: {
                if !letters.isEmpty {
                    Text("Letters stay here for \(Letter.daysKept) days, then they’re gone for good.")
                        .brandType(.note)
                        .foregroundStyle(Brand.Colors.onDeskQuiet)
                        .textCase(nil)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .listRowInsets(EdgeInsets(top: Brand.Space.pair, leading: Brand.Space.inset, bottom: Brand.Space.inset, trailing: Brand.Space.inset))
                }
            }
        }
        .overlay { if letters.isEmpty { Text("Nothing here").brandType(.heading).foregroundStyle(Brand.Colors.onDesk) } }
        .deskBackground()
        .navigationTitle("Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !letters.isEmpty { ToolbarItem(placement: .topBarTrailing) { Button("Empty") { leaving = letters } } }
        }
        .alert(leaving.count == 1 ? "Delete this letter for good?" : "Delete \(leaving.count) letters for good?",
               isPresented: Binding { !leaving.isEmpty } set: { if !$0 { leaving = [] } }, presenting: leaving) { letters in
            Button("Delete", role: .destructive) {
                withAnimation { letters.forEach(context.delete) }
                context.keep()
            }
            Button("Cancel", role: .cancel) {}
        } message: { letters in
            if letters.count == 1, let letter = letters.first { Text("“\(letter.title)” can’t be brought back.") } else { Text("They can’t be brought back.") }
        }
    }

    private func putBack(_ letter: Letter) {
        let isLast = letters.count == 1
        withAnimation { letter.deletedOn = nil }
        context.keep()
        if isLast { dismiss() }
    }

    @ViewBuilder private func row(_ letter: Letter) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Brand.Space.pair)) : AnyLayout(HStackLayout(spacing: Brand.Space.item))
        layout {
            HStack(spacing: Brand.Space.item) {
                PageThumb(letter: letter)
                VStack(alignment: .leading, spacing: Brand.Size.ring) {
                    Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.text).lineLimit(1)
                    Text(letter.daysLeft() == 1 ? String(localized: "1 day left") : String(localized: "\(letter.daysLeft()) days left"))
                        .brandType(.note).foregroundStyle(Brand.Colors.textQuiet)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Button { putBack(letter) } label: {
                Text("Put back")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.Colors.action)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, Brand.Space.inset)
                    .frame(minHeight: Brand.Size.touch)
                    .background(Brand.Colors.action.opacity(0.12), in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(ToolStyle())
            .accessibilityLabel("Put back \(letter.title)")
        }
    }
}
