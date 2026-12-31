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

/// A small tile showing one of your letters, or an empty place for it.
struct LetterTile: View {
    let character: Character
    let glyph: Glyph?
    let isCurrent: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if let glyph {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Paper.fill(scheme))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.18), radius: 3, y: 3)
                GlyphShape(glyph: glyph).fill(Paper.ink)
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.tertiarySystemFill).shadow(.inner(color: .black.opacity(0.2), radius: 3, y: 2)))
                Text(String(character)).font(.title3).foregroundStyle(.secondary)
            }
            if isCurrent { RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: 2) }
        }
        .frame(width: 48, height: 56)
        .contentShape(.rect)
    }
}

nonisolated struct GlyphShape: Shape {
    let glyph: Glyph

    func path(in rect: CGRect) -> Path {
        let points = glyph.strokes.joined()
        guard let left = points.map(\.x).min(), let right = points.map(\.x).max() else { return Path() }
        let unit = min(rect.height * 0.24, rect.width * 0.8 / max(right - left, 0.1))
        let x = rect.midX - (left + right) / 2 * unit, y = rect.minY + rect.height * 0.64
        var path = Path()
        for stroke in glyph.strokes {
            let placed = stroke.map { InkPoint(x: x + $0.x * unit, y: y + $0.y * unit, t: $0.t) }
            path.addPath(Path(Ink.outline(placed, width: 1.8)))
        }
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
