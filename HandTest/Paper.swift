import HandwritingEngine
import SwiftUI

/// The look of the paper. Ink stays the same in Dark Mode; the paper is only dimmed.
enum Paper {
    static let ink = Color(red: 0.08, green: 0.13, blue: 0.24)

    static func fill(_ scheme: ColorScheme) -> LinearGradient {
        let colors = scheme == .dark
            ? [Color(red: 0.945, green: 0.925, blue: 0.875), Color(red: 0.89, green: 0.863, blue: 0.792)]
            : [Color(red: 1, green: 0.996, blue: 0.98), Color(red: 0.976, green: 0.961, blue: 0.918)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

struct PaperSheet: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Paper.fill(scheme))
            .shadow(color: .black.opacity(scheme == .dark ? 0.6 : 0.16), radius: 1, y: 1)
            .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.12), radius: 12, y: 8)
    }
}

/// A small tile showing words you wrote, or an empty place for them.
struct PhraseTile: View {
    let phrase: String
    let strokes: [[InkPoint]]?
    let isCurrent: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if let strokes {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Paper.fill(scheme))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.18), radius: 3, y: 3)
                RowShape(row: WritingRow(phrase), strokes: strokes).fill(Paper.ink)
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.tertiarySystemFill).shadow(.inner(color: .black.opacity(0.2), radius: 3, y: 2)))
                Text(phrase).font(.system(size: 17)).foregroundStyle(.secondary)
            }
            if isCurrent { RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: 2) }
        }
        .frame(width: 104, height: 56)
        .contentShape(.rect)
    }
}

nonisolated struct RowShape: Shape {
    let row: WritingRow
    let strokes: [[InkPoint]]

    func path(in rect: CGRect) -> Path {
        let placement = RowPlacement(row, in: rect.size)
        var path = Path()
        for stroke in strokes { path.addPath(Path(Ink.outline(stroke.map(placement.toPad), width: 1.5))) }
        return path
    }
}

/// The label of the one main button. The tint is light in Dark Mode, so its text turns dark.
struct MainButtonLabel: View {
    let title: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .foregroundStyle(!isEnabled ? AnyShapeStyle(.secondary) : AnyShapeStyle(scheme == .dark ? Paper.ink : .white))
    }
}
