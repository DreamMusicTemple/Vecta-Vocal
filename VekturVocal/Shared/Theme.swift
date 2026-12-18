// Vektur Vocal - colour schemes, knob styles and hardware styling
// Dream Music Temple
import SwiftUI

/// The five looks offered in Settings. Midnight Neon is the original design.
public enum ThemeStyle: String, CaseIterable, Identifiable {
    case neon, metal, nature, mecha, snow, blueprint, alien, savanna
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .neon: return "Midnight Neon"
        case .metal: return "Metal Hardware"
        case .nature: return "Green Nature"
        case .mecha: return "Japanese Manga Robot"
        case .snow: return "Snow"
        case .blueprint: return "Blue Print"
        case .alien: return "Alien Invasion"
        case .savanna: return "Savanna Sunset"
        }
    }
    public var blurb: String {
        switch self {
        case .neon: return "Dark panels with cyan, magenta, lime and amber lights. The original look."
        case .metal: return "Brushed gunmetal, chrome knobs and orange indicator lamps, like rack hardware."
        case .nature: return "Moss and bark tones with a faint landscape engraving, wooden knobs and leaf-green lights."
        case .mecha: return "Navy armour plating, bold outlines, octagonal knobs with hazard rings, red and yellow signals."
        case .snow: return "A light theme: frosted white panels, porcelain knobs and ice-blue lights."
        case .blueprint: return "Architectural blueprint paper: blue sheets, a measuring grid and white line-drawn controls."
        case .alien: return "Deep purple night, martian green and fire orange, with a comic-book invasion blended into the panels."
        case .savanna: return "Golden dusk over the plains: warm amber panels, wooden knobs and a sunset landscape behind everything."
        }
    }
}

/// How knobs are drawn for each theme.
enum KnobStyle { case machined, chrome, wood, mecha, porcelain, blueprint }

/// Every colour and material the interface uses. Views read these through `Theme`.
struct ThemePalette {
    var background, bar, panel, panelTop, well, control, border, track: Color
    var text, dim, silk: Color
    var accents: [Color]            // cyan, magenta, lime, amber roles
    var onAccent: Color
    var knobRim, knobBody, knobCap, knobPointer: Color
    var buttonTop, buttonBottom, buttonPressedTop, buttonPressedBottom: Color
    var ledOff, edge, highlight, screwLight, screwDark: Color
    var keyWhite, keyWhiteOut, keyBlack, keyBlackOut: Color
    var knob: KnobStyle
    var radius: CGFloat
    var edgeWidth: CGFloat
    var screws: Bool
    var dark: Bool

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static let neon = ThemePalette(
        background: rgb(0x0A0B0F), bar: rgb(0x0E1016), panel: rgb(0x12141B), panelTop: rgb(0x181B23), well: rgb(0x08090C),
        control: rgb(0x1B1F2A), border: rgb(0x232733), track: rgb(0x2A2F3D),
        text: rgb(0xE8ECF4), dim: rgb(0x8A93A6), silk: rgb(0xB3BACA),
        accents: [rgb(0x22E4FF), rgb(0xFF3DA6), rgb(0xB6FF3C), rgb(0xFFB020)], onAccent: rgb(0x060F14),
        knobRim: rgb(0x333740), knobBody: rgb(0x1F2128), knobCap: rgb(0x2B2E36), knobPointer: rgb(0xE8ECF4),
        buttonTop: Color(white: 0.19), buttonBottom: Color(white: 0.11), buttonPressedTop: Color(white: 0.11), buttonPressedBottom: Color(white: 0.15),
        ledOff: Color(white: 0.16), edge: .black, highlight: .white, screwLight: Color(white: 0.32), screwDark: Color(white: 0.12),
        keyWhite: Color(white: 0.86), keyWhiteOut: Color(white: 0.55), keyBlack: Color(white: 0.07), keyBlackOut: Color(white: 0.04),
        knob: .machined, radius: 6, edgeWidth: 1, screws: true, dark: true)

    static let metal = ThemePalette(
        background: rgb(0x16181B), bar: rgb(0x1E2024), panel: rgb(0x34383E), panelTop: rgb(0x4A4F57), well: rgb(0x0F1012),
        control: rgb(0x2A2D32), border: rgb(0x555B63), track: rgb(0x5F656E),
        text: rgb(0xF2F3F5), dim: rgb(0xA7ADB6), silk: rgb(0xD4D8DE),
        accents: [rgb(0xFF7A1A), rgb(0x4FA3FF), rgb(0xE8E8E8), rgb(0xFFCC33)], onAccent: rgb(0x111214),
        knobRim: rgb(0xC9CDD3), knobBody: rgb(0x8E949C), knobCap: rgb(0xB5BAC1), knobPointer: rgb(0x111214),
        buttonTop: rgb(0x5B6068), buttonBottom: rgb(0x3A3E44), buttonPressedTop: rgb(0x2E3136), buttonPressedBottom: rgb(0x3A3E44),
        ledOff: rgb(0x2A1A10), edge: .black, highlight: .white, screwLight: rgb(0xD8DCE0), screwDark: rgb(0x6A7078),
        keyWhite: rgb(0xE6E8EB), keyWhiteOut: rgb(0x8E949C), keyBlack: rgb(0x1A1C1F), keyBlackOut: rgb(0x0D0E10),
        knob: .chrome, radius: 3, edgeWidth: 1, screws: true, dark: true)

    static let nature = ThemePalette(
        background: rgb(0x0C1610), bar: rgb(0x112017), panel: rgb(0x172A1D), panelTop: rgb(0x203826), well: rgb(0x08100A),
        control: rgb(0x1E3324), border: rgb(0x2D4A33), track: rgb(0x3A5A3F),
        text: rgb(0xEAF2E1), dim: rgb(0x9DB59A), silk: rgb(0xC9D9BE),
        accents: [rgb(0x8BD450), rgb(0xF28DB2), rgb(0x6EC3D4), rgb(0xF2C14E)], onAccent: rgb(0x0C1610),
        knobRim: rgb(0x8A5A34), knobBody: rgb(0x5C3A20), knobCap: rgb(0x7A4E2C), knobPointer: rgb(0xF4E8D0),
        buttonTop: rgb(0x2A4430), buttonBottom: rgb(0x1A2D1F), buttonPressedTop: rgb(0x16261A), buttonPressedBottom: rgb(0x1E3324),
        ledOff: rgb(0x1C2A1E), edge: rgb(0x040805), highlight: rgb(0xE8F5D0), screwLight: rgb(0xA27A50), screwDark: rgb(0x4A3018),
        keyWhite: rgb(0xEDE6D3), keyWhiteOut: rgb(0x9C9682), keyBlack: rgb(0x2B1C10), keyBlackOut: rgb(0x170F08),
        knob: .wood, radius: 10, edgeWidth: 1, screws: false, dark: true)

    static let mecha = ThemePalette(
        background: rgb(0x0A0F22), bar: rgb(0x0F1630), panel: rgb(0x18214A), panelTop: rgb(0x22306A), well: rgb(0x060A18),
        control: rgb(0x1C2858), border: rgb(0xF5F5F5), track: rgb(0x34437E),
        text: rgb(0xFFFFFF), dim: rgb(0xA9B4DC), silk: rgb(0xFFFFFF),
        accents: [rgb(0xFFD400), rgb(0xFF2A3D), rgb(0x29A8FF), rgb(0xF5F5F5)], onAccent: rgb(0x0A0F22),
        knobRim: rgb(0xF5F5F5), knobBody: rgb(0xD9DEEC), knobCap: rgb(0xFFFFFF), knobPointer: rgb(0xFF2A3D),
        buttonTop: rgb(0x2C3B7A), buttonBottom: rgb(0x1C2858), buttonPressedTop: rgb(0x121A40), buttonPressedBottom: rgb(0x1C2858),
        ledOff: rgb(0x2A2F48), edge: .black, highlight: .white, screwLight: rgb(0xFFD400), screwDark: rgb(0x8A7300),
        keyWhite: rgb(0xFFFFFF), keyWhiteOut: rgb(0x8C93B0), keyBlack: rgb(0x0A0F22), keyBlackOut: rgb(0x05070F),
        knob: .mecha, radius: 2, edgeWidth: 2, screws: true, dark: true)

    static let snow = ThemePalette(
        background: rgb(0xE9EFF5), bar: rgb(0xF6F9FC), panel: rgb(0xE8EEF4), panelTop: rgb(0xFFFFFF), well: rgb(0xD6E0EA),
        control: rgb(0xF4F7FA), border: rgb(0xC3D0DC), track: rgb(0xB5C4D2),
        text: rgb(0x1B2531), dim: rgb(0x5B6D80), silk: rgb(0x34465A),
        accents: [rgb(0x1E8FD6), rgb(0xD6336C), rgb(0x2E9E6A), rgb(0xDB8400)], onAccent: rgb(0xFFFFFF),
        knobRim: rgb(0xFFFFFF), knobBody: rgb(0xE9EEF3), knobCap: rgb(0xFAFCFD), knobPointer: rgb(0x1B2531),
        buttonTop: rgb(0xFFFFFF), buttonBottom: rgb(0xE3EAF1), buttonPressedTop: rgb(0xD6E0EA), buttonPressedBottom: rgb(0xE3EAF1),
        ledOff: rgb(0xC9D4DF), edge: rgb(0x8A9BAC), highlight: .white, screwLight: rgb(0xFFFFFF), screwDark: rgb(0xA8B6C4),
        keyWhite: rgb(0xFFFFFF), keyWhiteOut: rgb(0xC5D0DB), keyBlack: rgb(0x2B3A4A), keyBlackOut: rgb(0x5B6D80),
        knob: .porcelain, radius: 10, edgeWidth: 1, screws: false, dark: false)

    static let blueprint = ThemePalette(
        background: rgb(0x123F7D), bar: rgb(0x0F3670), panel: rgb(0x1A4B8D), panelTop: rgb(0x1C5097), well: rgb(0x0E3367),
        control: rgb(0x174683), border: rgb(0x5C86C0), track: rgb(0x4A76B4),
        text: rgb(0xF4F8FF), dim: rgb(0xA9C3E6), silk: rgb(0xEAF2FF),
        accents: [rgb(0xFFFFFF), rgb(0xFFD866), rgb(0x8FE3FF), rgb(0xFFA08F)], onAccent: rgb(0x123F7D),
        knobRim: rgb(0xFFFFFF), knobBody: rgb(0x1A4B8D), knobCap: rgb(0x1C5097), knobPointer: rgb(0xFFFFFF),
        buttonTop: rgb(0x1A4B8D), buttonBottom: rgb(0x1A4B8D), buttonPressedTop: rgb(0x0E3367), buttonPressedBottom: rgb(0x0E3367),
        ledOff: Color.clear, edge: Color.white.opacity(0.8), highlight: .clear, screwLight: .clear, screwDark: .clear,
        keyWhite: rgb(0x1C5097), keyWhiteOut: rgb(0x133F78), keyBlack: rgb(0x0B2B58), keyBlackOut: rgb(0x0A2550),
        knob: .blueprint, radius: 0, edgeWidth: 1, screws: false, dark: true)

    static let alien = ThemePalette(
        background: rgb(0x120A22), bar: rgb(0x180D2C), panel: rgb(0x221338), panelTop: rgb(0x2E1A4A), well: rgb(0x0B0616),
        control: rgb(0x2A1844), border: rgb(0x4B2D6E), track: rgb(0x5A3A80),
        text: rgb(0xF3ECFF), dim: rgb(0xB6A3D6), silk: rgb(0xE0D2FF),
        accents: [rgb(0x7CFF4F), rgb(0xFF6A1F), rgb(0x3FD6FF), rgb(0xFFD23F)], onAccent: rgb(0x120A22),
        knobRim: rgb(0xC9D2E0), knobBody: rgb(0x6E7890), knobCap: rgb(0xA8B2C4), knobPointer: rgb(0x7CFF4F),
        buttonTop: rgb(0x3A2260), buttonBottom: rgb(0x24143E), buttonPressedTop: rgb(0x1A0E2E), buttonPressedBottom: rgb(0x2A1844),
        ledOff: rgb(0x2A1A3A), edge: rgb(0x05020A), highlight: rgb(0x7CFF4F), screwLight: rgb(0xC9D2E0), screwDark: rgb(0x4B2D6E),
        keyWhite: rgb(0xEDE8F7), keyWhiteOut: rgb(0x8E80A8), keyBlack: rgb(0x1B0F2C), keyBlackOut: rgb(0x0B0616),
        knob: .chrome, radius: 8, edgeWidth: 1, screws: true, dark: true)

    static let savanna = ThemePalette(
        background: rgb(0x1C130B), bar: rgb(0x24180D), panel: rgb(0x2E1F12), panelTop: rgb(0x3D2A17), well: rgb(0x140D07),
        control: rgb(0x35241A), border: rgb(0x5A3E22), track: rgb(0x6E4E2C),
        text: rgb(0xFBEFDC), dim: rgb(0xCDB08A), silk: rgb(0xEED9B8),
        accents: [rgb(0xFFB347), rgb(0xE8644A), rgb(0xE9D27A), rgb(0x9FD0E8)], onAccent: rgb(0x1C130B),
        knobRim: rgb(0xB07A44), knobBody: rgb(0x6A4524), knobCap: rgb(0x8A5A32), knobPointer: rgb(0xFFE7BF),
        buttonTop: rgb(0x4A3320), buttonBottom: rgb(0x2E1F12), buttonPressedTop: rgb(0x24180D), buttonPressedBottom: rgb(0x35241A),
        ledOff: rgb(0x2F2214), edge: rgb(0x0A0603), highlight: rgb(0xFFC878), screwLight: rgb(0xB07A44), screwDark: rgb(0x4A3018),
        keyWhite: rgb(0xF4E6CC), keyWhiteOut: rgb(0xA08A68), keyBlack: rgb(0x2A1A0C), keyBlackOut: rgb(0x140D07),
        knob: .wood, radius: 10, edgeWidth: 1, screws: false, dark: true)

    static func of(_ style: ThemeStyle) -> ThemePalette {
        switch style {
        case .neon: return neon
        case .metal: return metal
        case .nature: return nature
        case .mecha: return mecha
        case .snow: return snow
        case .blueprint: return blueprint
        case .alien: return alien
        case .savanna: return savanna
        }
    }
}

/// Holds the chosen look. The root view observes it and rebuilds when it changes.
public final class ThemeModel: ObservableObject {
    public static let shared = ThemeModel()
    @Published public var style: ThemeStyle {
        didSet {
            palette = ThemePalette.of(style)
            UserDefaults.standard.set(style.rawValue, forKey: SettingsKey.theme)
        }
    }
    private(set) var palette: ThemePalette

    private init() {
        let saved = ThemeStyle(rawValue: UserDefaults.standard.string(forKey: SettingsKey.theme) ?? "") ?? .neon
        style = saved
        palette = ThemePalette.of(saved)
    }
}

enum Theme {
    private static var p: ThemePalette { ThemeModel.shared.palette }

    static var background: Color { p.background }
    static var bar: Color { p.bar }
    static var panel: Color { p.panel }
    static var panelTop: Color { p.panelTop }
    static var well: Color { p.well }
    static var control: Color { p.control }
    static var border: Color { p.border }
    static var track: Color { p.track }
    static var text: Color { p.text }
    static var dim: Color { p.dim }
    static var silk: Color { p.silk }
    /// Accent roles keep their original names; each theme fills them with its own colours.
    static var cyan: Color { p.accents[0] }
    static var magenta: Color { p.accents[1] }
    static var lime: Color { p.accents[2] }
    static var amber: Color { p.accents[3] }
    static var onAccent: Color { p.onAccent }

    static var knobRim: Color { p.knobRim }
    static var knobBody: Color { p.knobBody }
    static var knobCap: Color { p.knobCap }
    static var knobPointer: Color { p.knobPointer }
    static var knobStyle: KnobStyle { p.knob }

    static var buttonTop: Color { p.buttonTop }
    static var buttonBottom: Color { p.buttonBottom }
    static var buttonPressedTop: Color { p.buttonPressedTop }
    static var buttonPressedBottom: Color { p.buttonPressedBottom }
    static var ledOff: Color { p.ledOff }
    static var edge: Color { p.edge }
    static var highlight: Color { p.highlight }
    static var screwLight: Color { p.screwLight }
    static var screwDark: Color { p.screwDark }
    static var keyWhite: Color { p.keyWhite }
    static var keyWhiteOut: Color { p.keyWhiteOut }
    static var keyBlack: Color { p.keyBlack }
    static var keyBlackOut: Color { p.keyBlackOut }
    static var radius: CGFloat { p.radius }
    static var edgeWidth: CGFloat { p.edgeWidth }
    static var screws: Bool { p.screws }
    static var colorScheme: ColorScheme { p.dark ? .dark : .light }

    static var layerColors: [Color] { p.accents }
    static func layer(_ index: Int) -> Color { p.accents[max(0, min(3, index))] }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func label(_ size: CGFloat = 10) -> Font {
        switch ThemeModel.shared.style {
        case .mecha: return .system(size: size, weight: .heavy).italic()
        case .blueprint: return .system(size: size, weight: .semibold, design: .monospaced)
        default: return .system(size: size, weight: .semibold)
        }
    }
}

/// A screw head in a panel corner (a rivet on the robot theme).
struct Screw: View {
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.screwLight, Theme.screwDark], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().stroke(Theme.edge.opacity(0.6), lineWidth: 0.6)
            if ThemeModel.shared.style != .mecha {
                Rectangle().fill(Theme.edge.opacity(0.7)).frame(width: 4.5, height: 1).rotationEffect(.degrees(35))
            }
        }
        .frame(width: 7, height: 7)
        .accessibilityHidden(true)
    }
}

/// A titled hardware panel: brushed face, bevelled edge and corner screws, styled by the theme.
struct Panel<Content: View>: View {
    let title: String
    var accent: Color = Theme.dim
    var trailing: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1).fill(accent).frame(width: 3, height: 11)
                Text(title.uppercased())
                    .font(Theme.label())
                    .tracking(1.4)
                    .foregroundColor(Theme.silk)
                Spacer()
                if let trailing {
                    Text(trailing).font(Theme.mono(10)).foregroundColor(Theme.dim)
                }
            }
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PanelFace())
        .overlay(alignment: .top) { Rectangle().fill(Theme.highlight.opacity(0.06)).frame(height: 1) }
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.edge.opacity(0.7), lineWidth: Theme.edgeWidth))
        .overlay {   // drawing-sheet double border
            if ThemeModel.shared.style == .blueprint { Rectangle().stroke(Color.white.opacity(0.4), lineWidth: 1).padding(3).allowsHitTesting(false) }
        }
        .overlay(alignment: .topLeading) { if Theme.screws { Screw().padding(4) } }
        .overlay(alignment: .topTrailing) { if Theme.screws { Screw().padding(4) } }
        .overlay(alignment: .bottomLeading) { if Theme.screws { Screw().padding(4) } }
        .overlay(alignment: .bottomTrailing) { if Theme.screws { Screw().padding(4) } }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
        .shadow(color: .black.opacity(Theme.colorScheme == .dark ? 0.45 : 0.12), radius: 3, x: 0, y: 2)
    }
}

/// The panel surface: a gradient plus the theme's texture (brushed lines, wood grain, halftone dots or frost).
struct PanelFace: View {
    @Environment(\.themeArt) private var art

    var body: some View { face.allowsHitTesting(false) }   // decoration only: a stretched image must not take touches

    private var face: some View {
        ZStack {
            LinearGradient(colors: [Theme.panelTop, Theme.panel], startPoint: .top, endPoint: .bottom)
            if ThemeModel.shared.style == .mecha {
                // the manga pages, pre-blended in vivid light over the panel colour (see Shared/ThemeArt.xcassets)
                Image(art == 0 ? "MechaArt1" : "MechaArt2").resizable().scaledToFill().allowsHitTesting(false)
            }
            if ThemeModel.shared.style == .blueprint {
                BlueprintGrid().allowsHitTesting(false)
            }
            ThemeArtLayer()
            Canvas { context, size in
                switch ThemeModel.shared.style {
                case .metal:      // brushed metal
                    var y: CGFloat = 0
                    var k = 0
                    while y < size.height {
                        var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(p, with: .color(Color.white.opacity(k % 3 == 0 ? 0.035 : 0.015)), lineWidth: 1)
                        y += 2; k += 1
                    }
                case .nature:     // faint grain
                    var y: CGFloat = 6
                    while y < size.height {
                        var p = Path(); p.move(to: CGPoint(x: 0, y: y))
                        p.addCurve(to: CGPoint(x: size.width, y: y + 4), control1: CGPoint(x: size.width * 0.3, y: y - 5),
                                   control2: CGPoint(x: size.width * 0.7, y: y + 9))
                        context.stroke(p, with: .color(Color.black.opacity(0.08)), lineWidth: 1)
                        y += 11
                    }
                case .mecha:      // halftone dots in the top corner and a hazard stripe along the bottom
                    let step: CGFloat = 7
                    var y: CGFloat = 0
                    while y < min(size.height, 60) {
                        var x = size.width - 90
                        while x < size.width {
                            let r = max(0, 1.6 - (size.width - x) / 70 - y / 50)
                            if r > 0.1 { context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(0.18))) }
                            x += step
                        }
                        y += step
                    }
                    var x: CGFloat = -10
                    while x < size.width {
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + 6, y: size.height - 4))
                        p.addLine(to: CGPoint(x: x + 12, y: size.height - 4)); p.addLine(to: CGPoint(x: x + 6, y: size.height))
                        context.fill(p, with: .color(Theme.cyan.opacity(0.85)))
                        x += 14
                    }
                case .snow:       // soft frost at the top
                    context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 18)),
                                 with: .linearGradient(Gradient(colors: [Color.white.opacity(0.8), Color.white.opacity(0)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: 18)))
                case .alien:      // comic halftone dots
                    var y: CGFloat = 0
                    while y < size.height {
                        var x: CGFloat = (Int(y / 8) % 2 == 0) ? 0 : 4
                        while x < size.width {
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(Color(red: 1, green: 0.82, blue: 0.25).opacity(0.06)))
                            x += 8
                        }
                        y += 8
                    }
                case .neon, .blueprint, .savanna:
                    break
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// Which manga page the robot theme shows behind panels: Layers, Voice and Vectors use the first, Studio and FX the second.
private struct ThemeArtKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    var themeArt: Int {
        get { self[ThemeArtKey.self] }
        set { self[ThemeArtKey.self] = newValue }
    }
}

/// Blueprint paper: a fine and a coarse measuring grid in white, with paper grain.
struct BlueprintGrid: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                for (step, opacity) in [(CGFloat(12), 0.07), (CGFloat(60), 0.12)] {
                    var p = Path()
                    var x: CGFloat = 0
                    while x < size.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                    var y: CGFloat = 0
                    while y < size.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                    context.stroke(p, with: .color(Color.white.opacity(opacity)), lineWidth: 1)
                }
            }
            Image("BlueprintGrain").resizable(resizingMode: .tile)
        }
    }
}

/// The page behind the panels: the blueprint sheet, or the manga art for the robot theme, otherwise the plain background.
struct ThemeBackdrop: View {
    @Environment(\.themeArt) private var art
    var body: some View { backdrop.allowsHitTesting(false) }   // decoration only

    @ViewBuilder private var backdrop: some View {
        switch ThemeModel.shared.style {
        case .blueprint:
            ZStack {
                Theme.background
                BlueprintGrid()
                RadialGradient(colors: [.clear, Color(red: 0.02, green: 0.08, blue: 0.18).opacity(0.45)], center: .center, startRadius: 200, endRadius: 900)
            }
        case .mecha:
            ZStack {
                Image(art == 0 ? "MechaArt2" : "MechaArt1").resizable().scaledToFill()
                Theme.background.opacity(0.55)
            }
        case .nature, .alien, .savanna:
            ZStack {
                Theme.background
                ThemeArtLayer(page: true)
            }
        default:
            Theme.background
        }
    }
}

/// Picture designs: Green Nature's landscape at 10%, and the Alien Invasion and Savanna Sunset pictures, blended behind
/// every surface that is not a control (stronger on the page behind the panels).
struct ThemeArtLayer: View {
    var page = false
    var body: some View {
        switch ThemeModel.shared.style {
        case .nature:
            Image("NatureArt").resizable().scaledToFill().opacity(0.1).allowsHitTesting(false).accessibilityHidden(true)
        case .alien:
            Image("AlienArt").resizable().scaledToFill().opacity(page ? 0.28 : 0.16).allowsHitTesting(false).accessibilityHidden(true)
        case .savanna:
            Image("SavannaArt").resizable().scaledToFill().opacity(page ? 0.24 : 0.14).allowsHitTesting(false).accessibilityHidden(true)
        default:
            EmptyView()
        }
    }
}
