import AppKit
import SwiftUI
import XM5Core

private struct XM5PreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var xm5ImagePreview: Bool {
        get { self[XM5PreviewKey.self] }
        set { self[XM5PreviewKey.self] = newValue }
    }
}

enum XM5Style {
    static let panelSize = CGSize(width: 704, height: 524)
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.81, green: 0.94, blue: 0.58, alpha: 1)
            : NSColor(srgbRed: 0.22, green: 0.34, blue: 0.12, alpha: 1)
    })
    static let mark = AppResources.bundle.url(forResource: "Mark", withExtension: "png")
        .flatMap(NSImage.init(contentsOf:)) ?? NSImage()

    static func surface(_ content: NSView, frame: CGRect, radius: CGFloat) -> NSView {
        content.frame = CGRect(origin: .zero, size: frame.size)
        content.autoresizingMask = [.width, .height]
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.cornerRadius = radius
            glass.contentView = content
            return glass
        }
        #endif
        let material = NSVisualEffectView(frame: frame)
        material.material = .menu
        material.state = .active
        material.blendingMode = .behindWindow
        let edge = radius * 2 + 1
        let mask = NSImage(size: CGSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        material.maskImage = mask
        material.wantsLayer = true
        material.layer?.cornerRadius = radius
        material.layer?.masksToBounds = true
        material.addSubview(content)
        return material
    }

    static var statusIcon: NSImage {
        let image = NSImage(size: CGSize(width: 18, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let band = NSBezierPath()
            band.move(to: CGPoint(x: 2.8, y: 6))
            band.curve(to: CGPoint(x: 9, y: 14.2), controlPoint1: CGPoint(x: 2.1, y: 11), controlPoint2: CGPoint(x: 5.7, y: 14.2))
            band.curve(to: CGPoint(x: 15.2, y: 6), controlPoint1: CGPoint(x: 12.3, y: 14.2), controlPoint2: CGPoint(x: 15.9, y: 11))
            band.lineWidth = 1.4
            band.stroke()
            NSBezierPath(roundedRect: CGRect(x: 2.4, y: 2, width: 3.4, height: 6.5), xRadius: 1.7, yRadius: 1.7).fill()
            NSBezierPath(roundedRect: CGRect(x: 12.2, y: 2, width: 3.4, height: 6.5), xRadius: 1.7, yRadius: 1.7).fill()
            NSBezierPath(ovalIn: CGRect(x: 8.1, y: 5, width: 1.8, height: 1.8)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct NavRow: View {
    let page: Page
    let selected: Bool
    @State private var hovered = false

    var body: some View {
        row
            .background {
                if !selected {
                    RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(hovered ? 0.065 : 0))
                }
            }
            .modifier(SelectedGlass(selected: selected))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }

    private var row: some View {
        HStack(spacing: 7) {
            Image(systemName: page.symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 17)
                .foregroundStyle(selected ? XM5Style.accent : Color.secondary)
                .accessibilityHidden(true)
            Text(L10n.text(page.titleKey))
                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.74)
            Spacer(minLength: 2)
            Text(page.shortcut)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .frame(height: 35)
    }
}

private struct SelectedGlass: ViewModifier {
    @Environment(\.xm5ImagePreview) private var isImagePreview
    let selected: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if selected {
            #if compiler(>=6.2)
            if #available(macOS 26, *), !isImagePreview {
                content.glassEffect(.regular.tint(XM5Style.accent.opacity(0.14)).interactive(), in: .rect(cornerRadius: 10))
            } else {
                content.background(XM5Style.accent.opacity(0.15), in: .rect(cornerRadius: 10))
            }
            #else
            content.background(XM5Style.accent.opacity(0.15), in: .rect(cornerRadius: 10))
            #endif
        } else {
            content
        }
    }
}

struct GlassAction: View {
    @Environment(\.xm5ImagePreview) private var isImagePreview
    let title: String
    let symbol: String
    let shortcut: String
    let action: () -> Void

    var body: some View {
        button
            .accessibilityLabel(L10n.text(title))
            .help(L10n.text(title) + "   " + shortcut)
    }

    @ViewBuilder
    private var button: some View {
        #if compiler(>=6.2)
        if isImagePreview {
            symbolButton.buttonStyle(.plain)
                .frame(width: 30, height: 30)
                .background(.primary.opacity(0.075), in: Circle())
                .overlay { Circle().strokeBorder(.primary.opacity(0.105)).allowsHitTesting(false) }
        } else if #available(macOS 26, *) {
            symbolButton.buttonStyle(.glass)
        } else {
            symbolButton.buttonStyle(.bordered)
        }
        #else
        symbolButton.buttonStyle(.bordered)
        #endif
    }

    private var symbolButton: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 17, height: 19)
        }
        .buttonBorderShape(.circle)
        .controlSize(.regular)
    }
}

struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.primary.opacity(0.04), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08))
                    .allowsHitTesting(false)
            }
    }
}

struct TileButton: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? XM5Style.accent : .primary)
            .background(
                selected ? XM5Style.accent.opacity(0.17) : Color.primary.opacity(configuration.isPressed ? 0.12 : 0.045),
                in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? XM5Style.accent.opacity(0.36) : .primary.opacity(0.09))
                    .allowsHitTesting(false)
            }
            .contentShape(.rect(cornerRadius: 12))
    }
}

struct BatteryLabel: View {
    let title: String?
    let battery: Battery

    var body: some View {
        HStack(spacing: 5) {
            if let title { Text(L10n.text(title)).font(.caption2) }
            Image(systemName: symbol)
                .foregroundStyle(battery.charging ? .green : battery.level <= 20 ? .red : XM5Style.accent)
                .accessibilityHidden(true)
            Text(Double(battery.level) / 100, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
        .font(.system(size: title == nil ? 13 : 10, weight: .semibold))
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        if battery.charging { return "battery.100percent.bolt" }
        switch battery.level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

struct ActivityRow: View {
    let entry: ActivityEntry

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 17)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title.text).font(.system(size: 12, weight: .semibold))
                if let detail = entry.detail {
                    Text(detail.text).font(.caption).foregroundStyle(.secondary)
                }
                Text(entry.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(L10n.text(entry.status.key))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(tint.opacity(0.1), in: Capsule())
        }
        .padding(12)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch entry.status {
        case .pending: "hourglass"
        case .confirmed: "checkmark.circle"
        case .reported: "headphones"
        case .unconfirmed: "exclamationmark.circle"
        case .superseded: "arrow.triangle.2.circlepath"
        case .local: "laptopcomputer"
        }
    }

    private var tint: Color {
        switch entry.status {
        case .confirmed, .reported: XM5Style.accent
        case .unconfirmed: .orange
        default: .secondary
        }
    }
}
