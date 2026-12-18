// Vektur Vocal - hardware-style controls
// Dream Music Temple
import SwiftUI

/// Rotary control drawn like a machined synth knob: printed scale with lit notches, knurled rim, domed cap,
/// pointer line and an LED at the tip. Drag up or down to turn; double tap returns to the default.
struct Knob: View {
    @ObservedObject var model: ParamModel
    let label: String
    var color: Color = Theme.cyan
    var size: CGFloat = 46
    var format: ((Float) -> String)? = nil

    @State private var dragStart: Float?
    @State private var lastTap = Date.distantPast
    @State private var learnTouch = false
    @State private var heldForMenu = false

    private var mod: ModulationStore? { model.store?.mod }

    private var bipolar: Bool { model.info.minValue < 0 && model.info.maxValue > 0 }

    var body: some View {
        VStack(spacing: 3) {
            Canvas { context, canvasSize in
                draw(&context, canvasSize)
            }
            .frame(width: size + 18, height: size + 18)
            .overlay { if let mod { KnobModOverlay(mod: mod, model: model, size: size) } }
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        // MIDI Learn / Unlearn: a touch picks the control instead of turning it
                        if dragStart == nil && !learnTouch, let mod, mod.learnMode != .off {
                            learnTouch = true
                            mod.touched(model.info.identifier)
                        }
                        if learnTouch || heldForMenu { return }
                        if dragStart == nil { dragStart = model.normalized }
                        model.normalized = (dragStart ?? 0) + Float(-gesture.translation.height / 170)
                    }
                    .onEnded { gesture in
                        defer { dragStart = nil; learnTouch = false; heldForMenu = false }
                        if learnTouch || heldForMenu { return }
                        let moved = abs(gesture.translation.height) + abs(gesture.translation.width)
                        if moved < 4 {
                            let now = Date()
                            if now.timeIntervalSince(lastTap) < 0.35 { model.resetToDefault() }
                            lastTap = now
                        }
                    }
            )
            // press and hold (without moving) to choose modulation sources
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.55, maximumDistance: 4).onEnded { _ in
                    guard let mod, mod.learnMode == .off, VVEngineBridge.isModulatable(model.info.address) else { return }
                    heldForMenu = true
                    if let start = dragStart { model.normalized = start }   // undo any tiny movement
                    mod.menuTarget = model.info.identifier
                }
            )
            Text(format?(model.value) ?? model.display)
                .font(Theme.mono(10))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 4)
                .frame(minWidth: size, minHeight: 15)
                .background(RoundedRectangle(cornerRadius: 3).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.edge.opacity(0.8), lineWidth: 1))
            Text(label.uppercased())
                .font(Theme.label(8.5))
                .tracking(0.6)
                .foregroundColor(Theme.silk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(width: size + 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(format?(model.value) ?? model.display)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.normalized += 0.05
            case .decrement: model.normalized -= 0.05
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Modulation sources") {
            if VVEngineBridge.isModulatable(model.info.address) { mod?.menuTarget = model.info.identifier }
        }
    }

    private func point(_ c: CGPoint, _ r: CGFloat, _ degrees: Double) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
    }

    private func draw(_ context: inout GraphicsContext, _ canvasSize: CGSize) {
        let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let r = size / 2
        let n = Double(max(0, min(1, model.normalized)))
        let start = 135.0, sweep = 270.0
        let valueAngle = start + sweep * n
        let style = Theme.knobStyle

        // printed scale: 31 notches, every fifth a long one; lit up to the value (from the centre on bipolar knobs)
        let ticks = 30
        for i in 0...ticks {
            let t = Double(i) / Double(ticks)
            let major = i % 5 == 0
            let lit = bipolar ? ((t >= 0.5 && t <= n + 0.0001) || (t <= 0.5 && t >= n - 0.0001)) : t <= n + 0.0001
            let a = start + sweep * t
            var p = Path()
            if style == .mecha {   // block segments, like a robot's power gauge
                let a0 = a - 3.2, a1 = a + 3.2
                p.move(to: point(c, r + 3, a0)); p.addLine(to: point(c, r + 8, a0))
                p.addLine(to: point(c, r + 8, a1)); p.addLine(to: point(c, r + 3, a1)); p.closeSubpath()
                context.fill(p, with: .color(lit ? color : Theme.track))
                continue
            }
            p.move(to: point(c, r + 3, a))
            p.addLine(to: point(c, r + (major ? 8.5 : 6), a))
            let shade: Color = lit ? color : (major ? Theme.silk.opacity(0.45) : Theme.track)
            context.stroke(p, with: .color(shade), style: StrokeStyle(lineWidth: major ? 1.8 : 1.1, lineCap: .round))
        }

        let body = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        let capR = r * 0.74
        let cap = Path(ellipseIn: CGRect(x: c.x - capR, y: c.y - capR, width: 2 * capR, height: 2 * capR))
        let shadowOpacity = Theme.colorScheme == .dark ? 0.7 : 0.25

        switch style {
        case .machined:
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(shadowOpacity), radius: 3, x: 0, y: 2))
                layer.fill(body, with: .color(Theme.knobRim))
            }
            context.fill(body, with: .radialGradient(Gradient(colors: [Theme.knobRim, Theme.knobBody]),
                                                     center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
            knurl(&context, c, r, count: 44, opacity: 0.55)
            context.fill(cap, with: .linearGradient(Gradient(colors: [Color(white: 0.30), Theme.knobCap, Color(white: 0.08)]),
                                                    startPoint: CGPoint(x: c.x, y: c.y - capR), endPoint: CGPoint(x: c.x, y: c.y + capR)))
            context.stroke(cap, with: .color(Theme.edge.opacity(0.8)), lineWidth: 1)
            let sheenR = capR * 0.55
            context.fill(Path(ellipseIn: CGRect(x: c.x - sheenR, y: c.y - capR * 0.85, width: 2 * sheenR, height: capR * 0.7)),
                         with: .color(Theme.highlight.opacity(0.06)))
            pointerLine(&context, c, capR, valueAngle)
            led(&context, point(c, r * 0.87, valueAngle))

        case .chrome:
            // polished skirt, knurled chrome body, concentric brushed cap and a black index line
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(shadowOpacity), radius: 3.5, x: 0, y: 2.5))
                layer.fill(body, with: .color(Theme.knobBody))
            }
            context.fill(body, with: .conicGradient(Gradient(colors: [Theme.knobRim, Theme.knobBody, Theme.knobRim, Theme.knobBody, Theme.knobRim]),
                                                    center: c, angle: .degrees(-30)))
            knurl(&context, c, r, count: 60, opacity: 0.35)
            context.fill(cap, with: .conicGradient(Gradient(colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.85), Color(white: 0.5), Color(white: 0.92)]),
                                                   center: c, angle: .degrees(20)))
            for k in 1...4 {
                let rr = capR * CGFloat(k) / 4.5
                context.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)),
                               with: .color(Color.black.opacity(0.06)), lineWidth: 0.6)
            }
            context.stroke(cap, with: .color(Color.black.opacity(0.5)), lineWidth: 1)
            var line = Path()
            line.move(to: point(c, capR * 0.15, valueAngle)); line.addLine(to: point(c, r - 1, valueAngle))
            context.stroke(line, with: .color(Theme.knobPointer), style: StrokeStyle(lineWidth: 2.4, lineCap: .butt))

        case .wood:
            // turned wood: grain rings, a brass inlay pointer and a soft leaf-green glow on the scale
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(shadowOpacity), radius: 3, x: 0, y: 2))
                layer.fill(body, with: .color(Theme.knobBody))
            }
            context.fill(body, with: .radialGradient(Gradient(colors: [Theme.knobRim, Theme.knobBody]),
                                                     center: CGPoint(x: c.x - r * 0.25, y: c.y - r * 0.35), startRadius: 0, endRadius: r * 1.4))
            for k in 0..<7 {
                let rr = r * (0.25 + 0.11 * CGFloat(k))
                let wobble = CGFloat(k % 2) * 1.2
                context.stroke(Path(ellipseIn: CGRect(x: c.x - rr + wobble, y: c.y - rr * 0.96, width: 2 * rr, height: 2 * rr * 0.96)),
                               with: .color(Color.black.opacity(0.13)), lineWidth: 1)
            }
            context.stroke(body, with: .color(Color.black.opacity(0.55)), lineWidth: 1)
            var inlay = Path()
            inlay.move(to: point(c, r * 0.2, valueAngle)); inlay.addLine(to: point(c, r * 0.9, valueAngle))
            context.stroke(inlay, with: .color(Theme.knobPointer), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            led(&context, point(c, r * 0.9, valueAngle), radius: 2)

        case .mecha:
            // octagonal armour nut with a hazard ring and a red arrow pointer
            func polygon(_ radius: CGFloat, sides: Int, rotate: Double) -> Path {
                var p = Path()
                for k in 0..<sides {
                    let pt = point(c, radius, rotate + Double(k) * 360 / Double(sides))
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                return p
            }
            let outer = polygon(r, sides: 8, rotate: 22.5)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.8), radius: 0, x: 2, y: 3))
                layer.fill(outer, with: .color(.black))
            }
            context.fill(outer, with: .color(Theme.knobBody))
            // hazard ring
            let ring = polygon(r * 0.86, sides: 8, rotate: 22.5)
            context.drawLayer { layer in
                layer.clip(to: ring)
                layer.fill(ring, with: .color(Theme.cyan))
                var a = -r * 2
                while a < r * 2 {
                    var stripe = Path()
                    stripe.move(to: CGPoint(x: c.x + a, y: c.y - r)); stripe.addLine(to: CGPoint(x: c.x + a + 5, y: c.y - r))
                    stripe.addLine(to: CGPoint(x: c.x + a + 5 - 2 * r, y: c.y + r)); stripe.addLine(to: CGPoint(x: c.x + a - 2 * r, y: c.y + r))
                    stripe.closeSubpath()
                    layer.fill(stripe, with: .color(.black))
                    a += 10
                }
            }
            let face = polygon(capR * 0.95, sides: 8, rotate: 22.5)
            context.fill(face, with: .linearGradient(Gradient(colors: [Theme.knobCap, Theme.knobBody]),
                                                     startPoint: CGPoint(x: c.x, y: c.y - capR), endPoint: CGPoint(x: c.x, y: c.y + capR)))
            context.stroke(outer, with: .color(.black), lineWidth: 2)
            context.stroke(face, with: .color(.black), lineWidth: 2)
            var arrow = Path()
            arrow.move(to: point(c, capR * 0.95, valueAngle))
            arrow.addLine(to: point(c, capR * 0.2, valueAngle - 14))
            arrow.addLine(to: point(c, capR * 0.2, valueAngle + 14))
            arrow.closeSubpath()
            context.fill(arrow, with: .color(Theme.knobPointer))
            context.stroke(arrow, with: .color(.black), lineWidth: 1.5)

        case .blueprint:
            // technical drawing: outline, dashed cap circle, centre lines and a pointer with a small circle
            context.stroke(body, with: .color(.white), lineWidth: 1.3)
            context.stroke(cap, with: .color(Color.white.opacity(0.7)), style: StrokeStyle(lineWidth: 0.8, dash: [2, 2]))
            var centre = Path()
            centre.move(to: CGPoint(x: c.x - r - 4, y: c.y)); centre.addLine(to: CGPoint(x: c.x - r * 0.3, y: c.y))
            centre.move(to: CGPoint(x: c.x + r * 0.3, y: c.y)); centre.addLine(to: CGPoint(x: c.x + r + 4, y: c.y))
            centre.move(to: CGPoint(x: c.x, y: c.y - r - 4)); centre.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.3))
            centre.move(to: CGPoint(x: c.x, y: c.y + r * 0.3)); centre.addLine(to: CGPoint(x: c.x, y: c.y + r + 4))
            context.stroke(centre, with: .color(Color.white.opacity(0.55)), style: StrokeStyle(lineWidth: 0.6, dash: [4, 1.5, 1, 1.5]))
            var pointer = Path()
            pointer.move(to: c); pointer.addLine(to: point(c, r - 1, valueAngle))
            context.stroke(pointer, with: .color(.white), lineWidth: 1.4)
            let mark = point(c, r * 0.62, valueAngle)
            context.stroke(Path(ellipseIn: CGRect(x: mark.x - 2.4, y: mark.y - 2.4, width: 4.8, height: 4.8)), with: .color(.white), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: mark.x - 1, y: mark.y - 1, width: 2, height: 2)), with: .color(color))

        case .porcelain:
            // matte white dome with a soft drop shadow and a coloured dot
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: Color(red: 0.2, green: 0.35, blue: 0.5).opacity(0.35), radius: 4, x: 0, y: 3))
                layer.fill(body, with: .color(Theme.knobBody))
            }
            context.fill(body, with: .radialGradient(Gradient(colors: [Theme.knobRim, Theme.knobBody]),
                                                     center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.4))
            context.stroke(body, with: .color(Theme.border), lineWidth: 1)
            context.fill(cap, with: .radialGradient(Gradient(colors: [Color.white, Theme.knobCap]),
                                                    center: CGPoint(x: c.x - capR * 0.3, y: c.y - capR * 0.4), startRadius: 0, endRadius: capR * 1.4))
            context.stroke(cap, with: .color(Theme.border.opacity(0.7)), lineWidth: 0.8)
            let dot = point(c, capR * 0.7, valueAngle)
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 3, y: dot.y - 3, width: 6, height: 6)), with: .color(color))
        }
    }

    private func knurl(_ context: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, count: Int, opacity: Double) {
        for i in 0..<count {
            let a = Double(i) / Double(count) * 360
            var g = Path()
            g.move(to: point(c, r * 0.8, a))
            g.addLine(to: point(c, r - 0.8, a))
            context.stroke(g, with: .color(Color.black.opacity(i % 2 == 0 ? opacity : opacity * 0.45)), lineWidth: 1)
        }
    }

    private func pointerLine(_ context: inout GraphicsContext, _ c: CGPoint, _ capR: CGFloat, _ angle: Double) {
        var pointer = Path()
        pointer.move(to: point(c, capR * 0.25, angle))
        pointer.addLine(to: point(c, capR * 0.92, angle))
        context.stroke(pointer, with: .color(Theme.knobPointer), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    }

    private func led(_ context: inout GraphicsContext, _ at: CGPoint, radius: CGFloat = 2.3) {
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: color.opacity(0.9), radius: 3))
            layer.fill(Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
        }
    }
}

/// A square hardware button with an LED, bound to an on/off parameter.
struct PillToggle: View {
    @ObservedObject var model: ParamModel
    let label: String
    var color: Color = Theme.cyan
    var minWidth: CGFloat = 64

    var body: some View {
        Button { model.isOn.toggle() } label: {
            LEDButtonFace(label: label, on: model.isOn, color: color, minWidth: minWidth)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(model.isOn ? "On" : "Off")
    }
}

/// The face shared by every LED button.
struct LEDButtonFace: View {
    let label: String
    let on: Bool
    var color: Color = Theme.cyan
    var minWidth: CGFloat = 64
    var height: CGFloat = 38

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(on ? color : Theme.ledOff)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(Theme.edge.opacity(0.7), lineWidth: 0.8))
                .shadow(color: on ? color.opacity(0.9) : .clear, radius: 4)
            Text(label.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(on ? Theme.text : Theme.silk.opacity(0.85))
        }
        .padding(.horizontal, 11)
        .frame(minWidth: minWidth, minHeight: height)
        .background(
            LinearGradient(colors: on ? [Theme.buttonPressedTop, Theme.buttonPressedBottom] : [Theme.buttonTop, Theme.buttonBottom],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .top) { Rectangle().fill(Theme.highlight.opacity(on ? 0.02 : 0.08)).frame(height: 1).padding(.horizontal, 2) }
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(on ? color.opacity(0.7) : Theme.edge.opacity(0.85), lineWidth: Theme.edgeWidth))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .shadow(color: .black.opacity((on ? 0.2 : 0.5) * (Theme.colorScheme == .dark ? 1 : 0.3)), radius: on ? 0.5 : 1.5, x: 0, y: on ? 0 : 1.5)
    }
}

/// Selector for an indexed parameter, styled as a small backlit display.
struct ChoiceMenu: View {
    @ObservedObject var model: ParamModel
    var color: Color = Theme.cyan
    var title: String? = nil

    var body: some View {
        Menu {
            ForEach(Array(model.info.labels.enumerated()), id: \.offset) { index, name in
                Button(name) { model.set(Float(index)) }
            }
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    if let title {
                        Text(title.uppercased()).font(Theme.label(8)).tracking(0.6).foregroundColor(Theme.silk.opacity(0.8))
                    }
                    Text(model.display.uppercased())
                        .font(Theme.mono(12, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(color)
                        .shadow(color: color.opacity(0.6), radius: 3)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)).foregroundColor(color.opacity(0.8))
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.edge, lineWidth: Theme.edgeWidth))
            .overlay(alignment: .top) { Rectangle().fill(color.opacity(0.08)).frame(height: 1).padding(.horizontal, 3).padding(.top, 2) }
        }
        .accessibilityLabel(title ?? model.info.name)
        .accessibilityValue(model.display)
    }
}

/// Reads a value from the engine a few times a second and publishes it only when it changes. Use it instead
/// of a TimelineView around controls: a TimelineView rebuilds everything inside it on every tick, which can
/// cancel a tap or a drag that is in progress. The timer stops when the view that owns this goes away.
final class EnginePoll<Value: Equatable>: ObservableObject {
    @Published private(set) var value: Value
    private let read: () -> Value
    private var timer: Timer?

    init(every interval: TimeInterval, _ read: @escaping () -> Value) {
        self.read = read
        self.value = read()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let v = self.read()
            if v != self.value { self.value = v }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit { timer?.invalidate() }
}

/// Hardware push button used for actions.
struct ActionButton: View {
    let title: String
    var color: Color = Theme.text
    var filled = false
    /// Half size, for secondary actions such as the chain's Default order.
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.system(size: compact ? 7 : 11, weight: .bold))
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(filled ? Theme.onAccent : color)
                .padding(.horizontal, compact ? 6 : 12)
                .frame(minHeight: compact ? 20 : 40)
                .background(
                    filled ? AnyShapeStyle(LinearGradient(colors: [color, color.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(LinearGradient(colors: [Theme.buttonTop, Theme.buttonBottom], startPoint: .top, endPoint: .bottom))
                )
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.edge.opacity(0.85), lineWidth: Theme.edgeWidth))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .shadow(color: .black.opacity(Theme.colorScheme == .dark ? 0.45 : 0.12), radius: 1.5, x: 0, y: 1.5)
        }
        .buttonStyle(.plain)
    }
}

/// Vowel pad: left to right moves the tongue from front to back, top to bottom opens the mouth.
struct VowelPad: View {
    @ObservedObject var x: ParamModel
    @ObservedObject var y: ParamModel
    var color: Color = Theme.cyan

    private struct VowelPoint: Identifiable {
        let id: String
        let x: CGFloat
        let y: CGFloat
    }
    private let vowels: [VowelPoint] = [
        VowelPoint(id: "I", x: 0.05, y: 0.08), VowelPoint(id: "E", x: 0.12, y: 0.55), VowelPoint(id: "A", x: 0.50, y: 0.95),
        VowelPoint(id: "O", x: 0.88, y: 0.55), VowelPoint(id: "U", x: 0.95, y: 0.08),
    ]

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 16
            let w = max(1, geo.size.width - inset * 2), h = max(1, geo.size.height - inset * 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 5).fill(Theme.well)
                Path { p in
                    for i in 1..<4 {
                        let gx = inset + w * CGFloat(i) / 4, gy = inset + h * CGFloat(i) / 4
                        p.move(to: CGPoint(x: gx, y: inset)); p.addLine(to: CGPoint(x: gx, y: inset + h))
                        p.move(to: CGPoint(x: inset, y: gy)); p.addLine(to: CGPoint(x: inset + w, y: gy))
                    }
                }
                .stroke(Theme.border, lineWidth: 1)
                Path { p in
                    for (i, v) in vowels.enumerated() {
                        let pt = CGPoint(x: inset + v.x * w, y: inset + v.y * h)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    p.closeSubpath()
                }
                .stroke(color.opacity(0.35), lineWidth: 1)
                ForEach(vowels) { v in
                    Text(v.id)
                        .font(Theme.mono(13, weight: .semibold))
                        .foregroundColor(Theme.text.opacity(0.85))
                        .position(x: inset + v.x * w, y: inset + v.y * h)
                }
                Circle()
                    .fill(color)
                    .frame(width: 20, height: 20)
                    .shadow(color: color.opacity(0.8), radius: 6)
                    .position(x: inset + CGFloat(x.normalized) * w, y: inset + CGFloat(y.normalized) * h)
            }
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.edge, lineWidth: Theme.edgeWidth))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    x.normalized = Float((g.location.x - inset) / w)
                    y.normalized = Float((g.location.y - inset) / h)
                }
            )
        }
        .accessibilityLabel("Vowel pad")
        .accessibilityValue("X \(x.display), Y \(y.display)")
    }
}

/// Segmented LED level meter, value 0...1.
struct MeterBar: View {
    let value: CGFloat
    var color: Color = Theme.lime
    var reversed = false

    var body: some View {
        Canvas { context, size in
            let segments = 24
            let gap: CGFloat = 1.5
            let w = (size.width - gap * CGFloat(segments - 1)) / CGFloat(segments)
            let lit = Int((max(0, min(1, value)) * CGFloat(segments)).rounded())
            for i in 0..<segments {
                let index = reversed ? segments - 1 - i : i
                let on = i < lit
                let hot = !reversed && i >= segments - 3
                let rect = CGRect(x: CGFloat(index) * (w + gap), y: 0, width: w, height: size.height)
                let c: Color = on ? (hot ? Theme.magenta : color) : Theme.ledOff
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(c))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Lays children out left to right and wraps onto new rows, so panels adapt from iPhone to Mac and narrow host windows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Masonry packing: panels fill columns of at least `minColumnWidth`, each placed in the shortest column so it sits
/// directly under the panel above, with no row gaps. Mark a view `.masonryFullWidth()` to span every column.
struct MasonryLayout: Layout {
    var minColumnWidth: CGFloat = 320
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minColumnWidth
        return CGSize(width: width, height: arrange(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, result.frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let count = max(1, Int((width + spacing) / (minColumnWidth + spacing)))
        let columnWidth = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
        var heights = [CGFloat](repeating: 0, count: count)
        var frames: [CGRect] = []
        for view in subviews {
            if view[MasonryFullWidthKey.self] {
                let top = heights.max() ?? 0
                let h = view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
                frames.append(CGRect(x: 0, y: top, width: width, height: h))
                heights = [CGFloat](repeating: top + h + spacing, count: count)
            } else {
                let column = heights.indices.min(by: { heights[$0] < heights[$1] }) ?? 0
                let h = view.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
                frames.append(CGRect(x: CGFloat(column) * (columnWidth + spacing), y: heights[column], width: columnWidth, height: h))
                heights[column] += h + spacing
            }
        }
        return (frames, max(0, (heights.max() ?? 0) - spacing))
    }
}

private struct MasonryFullWidthKey: LayoutValueKey { static let defaultValue = false }

extension View {
    /// Spans every column of a MasonryLayout.
    func masonryFullWidth() -> some View { layoutValue(key: MasonryFullWidthKey.self, value: true) }
}
