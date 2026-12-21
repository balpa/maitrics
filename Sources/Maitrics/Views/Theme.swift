import SwiftUI

enum Theme {
    static let background = Color(white: 0.067)
    static let foreground = Color(white: 0.96)
    static let muted = Color(white: 0.64)
    static let border = Color.white.opacity(0.08)
    static let track = Color.white.opacity(0.08)
    static let hover = Color.white.opacity(0.04)
    static let claude = Color(red: 217/255, green: 119/255, blue: 87/255)
    static let danger = Color(red: 248/255, green: 113/255, blue: 113/255)
    static let warning = Color(red: 251/255, green: 191/255, blue: 36/255)

    /// Neutral steps for the token types.
    static let typeOutput = foreground
    static let typeCacheWrite = Color(white: 0.68)
    static let typeInput = Color(white: 0.55)
    static let typeCacheRead = Color(white: 0.31)

    static func family(_ name: String) -> Color {
        switch name {
        case "Opus": return claude
        case "Sonnet": return Color(red: 91/255, green: 155/255, blue: 189/255)
        case "Haiku": return Color(red: 140/255, green: 123/255, blue: 209/255)
        case "Fable", "Mythos": return Color(red: 77/255, green: 159/255, blue: 138/255)
        default: return Color(white: 0.55)
        }
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Separator: View {
    var body: some View {
        Theme.border.frame(height: 1)
    }
}

struct SegmentedControl<Option: Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button(action: { selection = option }) {
                    Text(label(option))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(selected ? Theme.foreground : Theme.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(RoundedRectangle(cornerRadius: 5).fill(selected ? Color.white.opacity(0.11) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.04)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

struct IconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(hovering ? Theme.foreground : Theme.muted)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Theme.hover : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}
