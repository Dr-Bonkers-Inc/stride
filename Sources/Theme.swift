import SwiftUI

extension Color {
    init(hex: String) {
        let n = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x12816b
        self.init(
            .sRGB, red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255,
            blue: Double(n & 255) / 255)
    }
    static func dynamic(_ light: String, _ dark: String) -> Color {
        Color(
            nsColor: NSColor(name: nil) { mode in
                NSColor(Color(hex: mode.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light))
            })
    }
    static let paper = dynamic("FDFDFC", "171C20")
    static let rail = dynamic("F1F3F1", "111619")
    static let field = dynamic("F1F5F6", "222B31")
    static let accentInk = dynamic("12634F", "79DFC1")
    static let highlight = dynamic("DAEDE5", "1C4038")
    static let textInk = dynamic("1C2D30", "F0F4F5")
    static let subtle = dynamic("57696F", "ABBDC3")
    static let faint = dynamic("788689", "90A1A6")
    static let rule = dynamic("DFE5E3", "354046")
    static let evergreen = Color(hex: "145E4E")
}

struct ActionStyle: ButtonStyle {
    var primary = false
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        Styled(label: configuration.label, primary: primary, danger: danger, down: configuration.isPressed)
    }
    private struct Styled<Content: View>: View {
        @Environment(\.isEnabled) private var enabled
        @State private var over = false
        let label: Content
        let primary: Bool
        let danger: Bool
        let down: Bool
        var body: some View {
            label.font(.system(size: 13, weight: .semibold))
                .foregroundStyle(primary ? Color.white : danger ? .red : .textInk)
                .padding(.horizontal, 13).frame(minHeight: 33)
                .background(
                    primary ? (danger ? Color.red : .evergreen) : (over ? Color.rail : Color.paper),
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8).strokeBorder(
                        primary ? Color.clear : Color.rule, lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8).fill(
                        .black.opacity(down ? 0.12 : primary && over ? 0.06 : 0))
                )
                .contentShape(Rectangle())
                .onHover { over = $0 }
                .opacity(enabled ? 1 : 0.4)
        }
    }
}
struct SmallIcon: View {
    let symbol: String
    let hint: String
    let action: () -> Void
    @State private var over = false
    init(_ symbol: String, _ hint: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.hint = hint
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: 28, height: 28)
                .foregroundStyle(Color.subtle)
                .background(
                    over ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6)
                )
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint).onHover { over = $0 }
    }
}
struct BrandMark: View {
    var body: some View {
        Canvas { ctx, size in
            let u = min(size.width, size.height) / 100
            ctx.scaleBy(x: u, y: u)
            ctx.fill(
                Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 25),
                with: .color(Color(hex: "135C4A")))
            var p = Path()
            p.move(to: CGPoint(x: 21, y: 70))
            p.addLine(to: CGPoint(x: 55, y: 70))
            p.addCurve(
                to: CGPoint(x: 55, y: 50), control1: CGPoint(x: 69, y: 70), control2: CGPoint(x: 69, y: 50))
            p.addLine(to: CGPoint(x: 40, y: 50))
            p.addCurve(
                to: CGPoint(x: 40, y: 30), control1: CGPoint(x: 26, y: 50), control2: CGPoint(x: 26, y: 30))
            p.addLine(to: CGPoint(x: 57, y: 30))
            ctx.stroke(
                p, with: .color(.white), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            var a = Path()
            a.move(to: CGPoint(x: 65, y: 16))
            a.addLine(to: CGPoint(x: 85, y: 30))
            a.addLine(to: CGPoint(x: 65, y: 44))
            a.closeSubpath()
            ctx.fill(a, with: .color(Color(hex: "FFAA68")))
        }
    }
}

struct PageHeader<Controls: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let controls: Controls
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 27, weight: .bold, design: .rounded)).lineLimit(1)
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Color.subtle).lineLimit(1)
            }
            Spacer(minLength: 4)
            controls
        }.padding(.horizontal, 28).padding(.vertical, 21)
    }
}
struct LineRule: View {
    var body: some View { Rectangle().fill(Color.rule).frame(height: 1) }
}
struct RowIcon: View {
    var id: Int
    var primary = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(primary ? Color.textInk : Color.subtle)
            Text("\(id)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(
                Color.paper)
        }.frame(width: 25, height: 19)
    }
}
