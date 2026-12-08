import SwiftUI
import IdleEngine

// PLACEHOLDER ART (see Docs/CHARACTER_SYSTEM.md, "Rendering").
//
// A full-body dog drawn in layers from data: the body archetype gives the
// shape (BodyRig), the appearance gives colors/coat/markings/ears/tail, and
// each worn item is drawn at its slot's attachment point in its own layer.
// Nothing here is per-breed or per-outfit, so new breeds and items need no
// new art. A future raster renderer reads the same ResolvedLook + BodyRig
// and swaps these shapes for sprite layers.
//
// Layer order (lower first): 10 tail, 20 far legs, 25 behind-body items
// (capes, wings), 30 body, 31 coat silhouette, 32 near legs, 34 markings,
// 35 feet, 40 body clothing, 45 back items, 50 neck, 55 HEAD (drawn face),
// 57 beard, 60 head items, 70 eyes, 80 held, 90 effects.

struct WornItem: Hashable {
    let item: WardrobeItem
    let hex: String
    let layer: Int
}

extension CharacterCatalog {
    func worn(_ equipped: [String: EquippedItem]) -> [WornItem] {
        equipped.values.compactMap { e -> WornItem? in
            guard let item = item(e.itemID) else { return nil }
            let hex = item.colors[min(max(0, e.colorIndex), item.colors.count - 1)]
            return WornItem(item: item, hex: hex, layer: item.layer ?? slot(item.slot)?.layer ?? 40)
        }
        .sorted { $0.layer < $1.layer }
    }
}

/// Equatable so SwiftUI can skip redrawing unchanged dogs: the store
/// publishes 10 times a second and the kennel shows many figures.
struct DogFigure: View, Equatable {
    static func == (a: DogFigure, b: DogFigure) -> Bool {
        a.look == b.look && a.worn == b.worn && a.size == b.size && a.relativeSize == b.relativeSize && a.happy == b.happy
    }

    let look: ResolvedLook
    var worn: [WornItem] = []
    var size: CGFloat = 160
    /// Scale the figure by the variety's real-life size (Toy vs Standard).
    var relativeSize = false
    var happy = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animated = worn.contains { $0.item.animated == true } && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animated)) { timeline in
            figure(phase: animated ? timeline.date.timeIntervalSinceReferenceDate : 0)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(look.breed.name)
    }

    private func figure(phase: Double) -> some View {
        let rig = BodyRig(look.archetype)
        let scale = relativeSize ? 0.55 + 0.45 * look.sizeScale : 1
        let s = size
        return ZStack {
            Canvas { ctx, canvas in
                FigurePainter(ctx: ctx, S: canvas.width, rig: rig, look: look, phase: phase).paint(worn, layers: 0..<55)
            }
            DrawnDogHead(portrait: look.portrait, size: rig.head.w * s, happy: happy)
                .position(x: rig.head.midX * s, y: rig.head.midY * s)
            Canvas { ctx, canvas in
                FigurePainter(ctx: ctx, S: canvas.width, rig: rig, look: look, phase: phase).paint(worn, layers: 55..<1000)
            }
        }
        .frame(width: s, height: s)
        .scaleEffect(scale, anchor: .bottom)
    }
}

/// Draws one range of layers. Coordinates are rig units (0...1) times S.
private struct FigurePainter {
    let ctx: GraphicsContext
    let S: CGFloat
    let rig: BodyRig
    let look: ResolvedLook
    let phase: Double

    var coat: Color { Color(hex: look.coatHex) }
    var shade: Color { Color(hex: look.shadeHex) }
    var mark: Color { Color(hex: look.markingHex) }
    let white = Color(hex: "#F6F2EA")
    let ink = Color(red: 0.15, green: 0.12, blue: 0.11)

    func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * S, y: y * S) }
    func R(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect { CGRect(x: x * S, y: y * S, width: w * S, height: h * S) }
    func ellipse(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double) -> Path { Path(ellipseIn: R(cx - w / 2, cy - h / 2, w, h)) }
    func fill(_ p: Path, _ c: Color) { ctx.fill(p, with: .color(c)) }
    func stroke(_ p: Path, _ c: Color, _ width: Double) {
        ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: width * S, lineCap: .round, lineJoin: .round))
    }

    var b: RigRect { rig.body }
    var lw: Double { rig.legWidth }
    var legTop: Double { b.maxY - b.h * 0.3 }
    var frontX: Double { rig.anchors["frontLegs"]!.x }
    var rearX: Double { rig.anchors["rearLegs"]!.x }

    func paint(_ worn: [WornItem], layers: Range<Int>) {
        var steps: [(Int, () -> Void)] = [
            (10, tail), (20, farLegs), (30, torso), (31, coatSilhouette), (32, nearLegs), (34, markings), (57, beard)
        ]
        for w in worn { steps.append((w.layer, { item(w) })) }
        for (layer, draw) in steps.sorted(by: { $0.0 < $1.0 }) where layers.contains(layer) { draw() }
    }

    // MARK: Body

    var bodyPath: Path {
        let x0 = b.x, y0 = b.y, w = b.w, h = b.h
        let r = h * 0.5
        let tuckY = y0 + h - look.archetype.tuck * h * 0.5
        var p = Path()
        p.move(to: P(x0 + r * 0.6, y0))
        p.addLine(to: P(x0 + w - r * 0.8, y0))
        p.addQuadCurve(to: P(x0 + w, y0 + h * 0.55), control: P(x0 + w + r * 0.15, y0))
        p.addQuadCurve(to: P(x0 + w - r * 0.6, y0 + h), control: P(x0 + w, y0 + h))
        p.addQuadCurve(to: P(x0 + w * 0.28, tuckY), control: P(x0 + w * 0.55, y0 + h))
        p.addQuadCurve(to: P(x0 + r * 0.2, y0 + h * 0.85), control: P(x0 + w * 0.12, tuckY + h * 0.05))
        p.addQuadCurve(to: P(x0 + r * 0.6, y0), control: P(x0 - r * 0.25, y0 + h * 0.3))
        p.closeSubpath()
        return p
    }

    var neckPath: Path {
        let hd = rig.head
        var p = Path()
        p.move(to: P(b.maxX - b.w * 0.24, b.y + b.h * 0.12))
        p.addLine(to: P(hd.midX - hd.w * 0.22, hd.midY))
        p.addLine(to: P(hd.midX + hd.w * 0.18, hd.midY + hd.h * 0.12))
        p.addLine(to: P(b.maxX + b.w * 0.01, b.y + b.h * 0.6))
        p.closeSubpath()
        return p
    }

    func torso() {
        fill(neckPath, coat)
        fill(bodyPath, coat)
        // Soft belly shade
        var c = ctx
        c.clip(to: bodyPath)
        c.fill(ellipse(b.midX, b.maxY, b.w * 1.1, b.h * 0.5), with: .color(shade.opacity(0.35)))
    }

    func leg(_ x: Double, color: Color, haunch: Bool) {
        if haunch { fill(ellipse(x + lw * 0.2, b.maxY - b.h * 0.35, lw * 2.5, b.h * 0.8), color) }
        let top = legTop, bottom = BodyRig.groundY
        fill(Path(roundedRect: R(x - lw / 2, top, lw, bottom - top), cornerRadius: lw * S * 0.45), color)
        fill(ellipse(x + lw * 0.15, bottom - lw * 0.22, lw * 1.35, lw * 0.6), color)
    }

    func farLegs() {
        leg(frontX - lw * 1.1, color: shade, haunch: false)
        leg(rearX + lw * 1.1, color: shade, haunch: false)
        legMarks(frontX - lw * 1.1, dim: true)
        legMarks(rearX + lw * 1.1, dim: true)
    }

    func nearLegs() {
        leg(rearX, color: coat, haunch: true)
        leg(frontX, color: coat, haunch: false)
    }

    // MARK: Tail

    func tail() {
        let t = rig.anchors["tail"]!
        let x = t.x, y = t.y
        var p = Path()
        switch look.tail {
        case "curled":
            p.addEllipse(in: R(x - 0.01, y - 0.12, 0.09, 0.09))
            stroke(p, coat, lw * 0.85)
        case "plume":
            fill(ellipse(x + 0.05, y - 0.07, 0.17, 0.11), shade)
            fill(ellipse(x + 0.05, y - 0.075, 0.15, 0.09), coat)
        case "sickle":
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.07, y - 0.15), control: P(x - 0.11, y - 0.01))
            stroke(p, coat, lw * 0.8)
        case "saber":
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.09, y + 0.17), control: P(x - 0.09, y + 0.02))
            stroke(p, shade, lw * 1.05); stroke(p, coat, lw * 0.8)
        case "otter":
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.13, y + 0.09), control: P(x - 0.1, y - 0.01))
            stroke(p, coat, lw * 1.15)
        case "feathered":
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.14, y + 0.08), control: P(x - 0.1, y - 0.03))
            stroke(p, shade.opacity(0.7), lw * 1.9); stroke(p, coat, lw * 1.0)
        case "whip":
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.13, y + 0.22), control: P(x - 0.05, y + 0.22))
            stroke(p, coat, lw * 0.45)
        case "bob":
            fill(ellipse(x - 0.005, y + 0.005, 0.045, 0.035), coat)
        default: // straight
            p.move(to: P(x, y)); p.addQuadCurve(to: P(x - 0.1, y - 0.09), control: P(x - 0.07, y - 0.01))
            stroke(p, coat, lw * 0.7)
        }
        if look.markingRender == "houndTricolor" && look.tail != "bob" {
            // White tail tip
            let tip: CGPoint
            switch look.tail {
            case "straight": tip = P(x - 0.1, y - 0.09)
            case "sickle": tip = P(x - 0.07, y - 0.15)
            default: tip = P(x - 0.12, y + 0.08)
            }
            fill(Path(ellipseIn: CGRect(x: tip.x - lw * S * 0.45, y: tip.y - lw * S * 0.45, width: lw * S * 0.9, height: lw * S * 0.9)), white)
        }
    }

    // MARK: Coat texture (silhouette changes)

    func coatSilhouette() {
        let x0 = b.x, y0 = b.y, w = b.w, h = b.h
        switch look.coatRender {
        case "fluffy":
            for i in 0..<7 {
                let x = x0 + w * (0.08 + 0.14 * Double(i))
                fill(ellipse(x, y0 + h * 0.05, h * 0.42, h * 0.38), coat)
                fill(ellipse(x, y0 + h * 0.95, h * 0.42, h * 0.38), coat)
            }
            fill(ellipse(b.maxX - w * 0.04, y0 + h * 0.42, h * 0.95, h * 1.0), coat)   // chest ruff
            fill(ellipse(x0 + w * 0.02, y0 + h * 0.5, h * 0.6, h * 0.9), coat)       // britches
        case "long":
            for i in 0..<6 {
                let x = x0 + w * (0.15 + 0.13 * Double(i))
                fill(ellipse(x, y0 + h * 1.02, h * 0.32, h * 0.45), shade.blended(with: coat, amount: 0.5))
            }
            fill(ellipse(b.maxX - w * 0.05, y0 + h * 0.6, h * 0.6, h * 0.75), coat)
        case "feathered":
            for i in 0..<5 {
                let x = x0 + w * (0.35 + 0.13 * Double(i))
                fill(ellipse(x, y0 + h * 1.0, h * 0.28, h * 0.32), coat.blended(with: shade, amount: 0.3))
            }
            fill(ellipse(b.maxX - w * 0.05, y0 + h * 0.65, h * 0.45, h * 0.6), coat)
        case "double":
            fill(ellipse(b.maxX - w * 0.06, y0 + h * 0.4, h * 0.6, h * 0.7), coat)
        case "curly":
            for row in 0..<3 {
                for i in 0..<6 {
                    let x = x0 + w * (0.08 + 0.17 * Double(i)) + (row % 2 == 0 ? 0 : w * 0.08)
                    fill(ellipse(x, y0 + h * (0.1 + 0.4 * Double(row)), h * 0.42, h * 0.42), coat)
                    stroke(Path(ellipseIn: R(x - h * 0.21, y0 + h * (0.1 + 0.4 * Double(row)) - h * 0.21, h * 0.42, h * 0.42)),
                           shade.opacity(0.25), 0.003)
                }
            }
        case "corded":
            for i in 0..<9 {
                let x = x0 + w * (0.06 + 0.11 * Double(i))
                fill(Path(roundedRect: R(x - h * 0.08, y0 - h * 0.05, h * 0.16, h * 1.25), cornerRadius: h * S * 0.08), coat)
                stroke(Path(roundedRect: R(x - h * 0.08, y0 - h * 0.05, h * 0.16, h * 1.25), cornerRadius: h * S * 0.08), shade.opacity(0.35), 0.003)
            }
        case "wire":
            for i in 0..<8 {
                let x = x0 + w * (0.1 + 0.11 * Double(i))
                var p = Path()
                p.move(to: P(x - 0.012, y0 + 0.01)); p.addLine(to: P(x, y0 - 0.018)); p.addLine(to: P(x + 0.012, y0 + 0.01))
                fill(p, coat)
            }
        default:
            break
        }
    }

    func beard() {
        guard look.coatRender == "wire" else { return }
        let hd = rig.head
        var p = Path()
        p.move(to: P(hd.midX - hd.w * 0.16, hd.midY + hd.h * 0.3))
        p.addLine(to: P(hd.midX, hd.midY + hd.h * 0.5))
        p.addLine(to: P(hd.midX + hd.w * 0.16, hd.midY + hd.h * 0.3))
        p.closeSubpath()
        fill(p, coat.blended(with: .white, amount: 0.35))
    }

    // MARK: Markings

    /// Lower-leg colors for tan points, tuxedo paws and so on.
    func legMarks(_ x: Double, dim: Bool = false) {
        let bottom = BodyRig.groundY
        let lower = legTop + (bottom - legTop) * 0.55
        func sock(_ c: Color, from top: Double) {
            let color = dim ? c.blended(with: .black, amount: 0.15) : c
            fill(Path(roundedRect: R(x - lw / 2, top, lw, bottom - top), cornerRadius: lw * S * 0.45), color)
            fill(ellipse(x + lw * 0.15, bottom - lw * 0.22, lw * 1.35, lw * 0.6), color)
        }
        switch look.markingRender {
        case "tanPoints": sock(mark, from: lower)
        case "tricolor": sock(mark, from: lower); sock(white, from: bottom - lw * 0.7)
        case "houndTricolor", "tuxedo", "piebald": sock(white, from: look.markingRender == "tuxedo" ? bottom - lw * 1.2 : lower)
        default: break
        }
    }

    func markings() {
        legMarks(rearX)
        legMarks(frontX)
        var c = ctx
        c.clip(to: bodyPath.union(neckPath))
        let x0 = b.x, y0 = b.y, w = b.w, h = b.h
        func f(_ p: Path, _ color: Color) { c.fill(p, with: .color(color)) }
        let chest = ellipse(b.maxX - w * 0.06, y0 + h * 0.62, w * 0.22, h * 0.8)
        let spots: [(Double, Double, Double)] = [(0.15, 0.3, 0.12), (0.32, 0.6, 0.08), (0.45, 0.25, 0.1), (0.6, 0.55, 0.07),
                                                 (0.75, 0.3, 0.09), (0.25, 0.8, 0.06), (0.55, 0.85, 0.05), (0.85, 0.65, 0.06)]
        switch look.markingRender {
        case "saddle":
            f(ellipse(x0 + w * 0.45, y0 + h * 0.05, w * 0.75, h * 0.8), mark)
        case "houndTricolor":
            f(ellipse(x0 + w * 0.42, y0 + h * 0.05, w * 0.7, h * 0.75), mark)
            f(chest, white)
        case "tricolor", "tuxedo", "blaze":
            f(look.markingRender == "blaze" ? ellipse(b.maxX - w * 0.04, y0 + h * 0.6, w * 0.14, h * 0.6) : chest,
              look.markingRender == "tricolor" ? white : mark)
            if look.markingRender == "tricolor" { f(ellipse(b.maxX - w * 0.16, y0 + h * 0.75, w * 0.08, h * 0.3), mark) }
        case "tanPoints":
            f(ellipse(b.maxX - w * 0.06, y0 + h * 0.55, w * 0.1, h * 0.35), mark)
        case "brindle":
            for i in 0..<12 {
                var p = Path()
                let x = x0 + w * Double(i) / 11
                p.move(to: P(x, y0 - 0.02)); p.addLine(to: P(x - w * 0.08, y0 + h + 0.02))
                c.stroke(p, with: .color(mark.opacity(0.5)), lineWidth: 0.008 * S)
            }
        case "merle":
            for (sx, sy, r) in spots { f(ellipse(x0 + w * sx, y0 + h * sy, w * r * 1.3, h * r * 2.2), mark.opacity(0.85)) }
        case "speckled", "ticked", "spots":
            let count = look.markingRender == "speckled" ? 3 : 1
            for k in 0..<count {
                for (sx, sy, _) in spots {
                    let jx = sx + Double(k) * 0.07, jy = sy + Double(k) * 0.11
                    f(ellipse(x0 + w * jx.truncatingRemainder(dividingBy: 1), y0 + h * jy.truncatingRemainder(dividingBy: 1), 0.012, 0.012), mark)
                }
            }
        case "piebald":
            f(ellipse(x0 + w * 0.3, y0 + h * 0.4, w * 0.35, h * 0.9), mark)
            f(ellipse(x0 + w * 0.75, y0 + h * 0.75, w * 0.3, h * 0.6), mark)
        case "patch":
            f(ellipse(x0 + w * 0.4, y0 + h * 0.4, w * 0.25, h * 0.6), mark)
        case "sable":
            f(Path(R(x0 - 0.02, y0 - 0.02, w + 0.04, h * 0.45)), mark.opacity(0.45))
        default:
            break
        }
    }

    // MARK: Wardrobe

    func item(_ w: WornItem) {
        let color = Color(hex: w.hex)
        let dark = color.blended(with: .black, amount: 0.3)
        let light = color.blended(with: .white, amount: 0.45)
        let x0 = b.x, y0 = b.y, bw = b.w, bh = b.h
        let hd = rig.head
        let headTop = rig.anchors["head"]!.y
        let eyes = rig.anchors["eyes"]!
        let mouth = rig.anchors["mouth"]!
        let neck = rig.anchors["neck"]!
        let back = rig.anchors["back"]!

        func coverBody(from fraction: Double, sleeves: Bool) {
            var c = ctx
            c.clip(to: bodyPath.union(neckPath))
            c.fill(Path(R(x0 + bw * fraction, y0 - 0.05, bw * (1 - fraction) + 0.1, bh + 0.1)), with: .color(color))
            if sleeves {
                fill(Path(roundedRect: R(frontX - lw * 0.62, legTop - 0.01, lw * 1.24, (BodyRig.groundY - legTop) * 0.35), cornerRadius: lw * S * 0.3), color)
            }
        }

        switch w.item.style {
        // Body
        case "tee": coverBody(from: 0.35, sleeves: true)
        case "sweater", "festive":
            coverBody(from: 0.2, sleeves: true)
            var c = ctx; c.clip(to: bodyPath)
            for i in 0..<6 {
                var p = Path(); let x = x0 + bw * (0.25 + 0.13 * Double(i))
                p.move(to: P(x, y0)); p.addLine(to: P(x, y0 + bh))
                c.stroke(p, with: .color(dark.opacity(0.35)), lineWidth: 0.004 * S)
            }
            if w.item.style == "festive" {
                var z = Path(); z.move(to: P(x0 + bw * 0.25, y0 + bh * 0.45))
                for i in 1...10 { z.addLine(to: P(x0 + bw * (0.25 + 0.075 * Double(i)), y0 + bh * (i % 2 == 0 ? 0.45 : 0.6))) }
                c.stroke(z, with: .color(white), lineWidth: 0.008 * S)
            }
        case "suit":
            coverBody(from: 0.1, sleeves: true)
            var shirt = Path()
            shirt.move(to: P(neck.x - 0.03, neck.y)); shirt.addLine(to: P(neck.x + 0.04, neck.y))
            shirt.addLine(to: P(neck.x + 0.03, y0 + bh * 0.75)); shirt.closeSubpath()
            fill(shirt, white)
            var tie = Path()
            tie.move(to: P(neck.x + 0.012, neck.y)); tie.addLine(to: P(neck.x + 0.03, y0 + bh * 0.6)); tie.addLine(to: P(neck.x + 0.005, y0 + bh * 0.6)); tie.closeSubpath()
            fill(tie, Color(hex: "#C0392B"))
        case "vest":
            var c = ctx; c.clip(to: bodyPath)
            c.fill(Path(R(x0 + bw * 0.3, y0 - 0.02, bw * 0.5, bh + 0.04)), with: .color(color))
            c.fill(Path(R(x0 + bw * 0.3, y0 + bh * 0.45, bw * 0.5, bh * 0.12)), with: .color(Color(hex: "#E0E0E0")))
        case "jacket":
            coverBody(from: 0.15, sleeves: true)
            var z = Path(); z.move(to: P(neck.x + 0.01, neck.y)); z.addLine(to: P(b.maxX - bw * 0.08, b.maxY))
            stroke(z, light, 0.004)
            fill(ellipse(neck.x, neck.y + 0.005, 0.07, 0.035), dark)
        case "spacesuit":
            coverBody(from: 0.0, sleeves: true)
            var c = ctx; c.clip(to: bodyPath)
            c.fill(Path(R(x0, y0 + bh * 0.4, bw, bh * 0.15)), with: .color(Color(hex: "#F28C28")))
            fill(Path(roundedRect: R(b.midX + bw * 0.05, y0 + bh * 0.12, bw * 0.16, bh * 0.22), cornerRadius: 0.01 * S), Color(hex: "#5B6CFF"))

        // Back
        case "cape":
            let sway = sin(phase * 2) * 0.01
            var p = Path()
            p.move(to: P(neck.x, neck.y - 0.01))
            p.addQuadCurve(to: P(x0 - 0.06 + sway, b.maxY + 0.02), control: P(back.x, y0 - 0.06))
            p.addLine(to: P(x0 + bw * 0.25, b.maxY - bh * 0.1))
            p.addQuadCurve(to: P(neck.x - 0.02, neck.y + 0.03), control: P(back.x, y0 + bh * 0.3))
            p.closeSubpath()
            fill(p, color)
            stroke(p, dark.opacity(0.5), 0.003)
        case "wings":
            let flap = 1 + sin(phase * 9) * 0.12
            for (dx, sc) in [(-0.02, 1.0), (0.04, 0.85)] {
                let h = 0.16 * sc * flap
                fill(ellipse(back.x + dx, back.y - h * 0.45, 0.11 * sc, h), color.opacity(0.75))
                fill(ellipse(back.x + dx - 0.03, back.y - h * 0.15, 0.08 * sc, h * 0.55), light.opacity(0.75))
            }
        case "backpack", "jetpack":
            let r = R(back.x - 0.07, back.y - 0.06, 0.14, 0.09)
            fill(Path(roundedRect: r, cornerRadius: 0.025 * S), color)
            if w.item.style == "jetpack" {
                for dx in [-0.04, 0.03] {
                    fill(Path(roundedRect: R(back.x + dx - 0.015, back.y - 0.09, 0.03, 0.08), cornerRadius: 0.012 * S), dark)
                    let flicker = 0.03 + abs(sin(phase * 14 + dx * 40)) * 0.02
                    var fl = Path()
                    fl.move(to: P(back.x + dx - 0.012, back.y - 0.09)); fl.addLine(to: P(back.x + dx, back.y - 0.09 - flicker))
                    fl.addLine(to: P(back.x + dx + 0.012, back.y - 0.09)); fl.closeSubpath()
                    fill(fl, Color(hex: "#FFB300"))
                }
            }

        // Neck
        case "collar", "studded":
            var p = Path(); p.move(to: P(neck.x - 0.035, neck.y - 0.03)); p.addLine(to: P(neck.x + 0.04, neck.y + 0.03))
            stroke(p, color, 0.022)
            if w.item.style == "studded" {
                for i in 0..<3 { fill(ellipse(neck.x - 0.02 + 0.025 * Double(i), neck.y - 0.015 + 0.02 * Double(i), 0.008, 0.008), white) }
            } else {
                fill(ellipse(neck.x + 0.01, neck.y + 0.025, 0.022, 0.022), Color(hex: "#E8B923"))
            }
        case "bandana", "scarf":
            var p = Path()
            p.move(to: P(neck.x - 0.04, neck.y - 0.03)); p.addLine(to: P(neck.x + 0.045, neck.y + 0.03))
            stroke(p, color, 0.024)
            var tri = Path()
            if w.item.style == "bandana" {
                tri.move(to: P(neck.x - 0.02, neck.y - 0.01)); tri.addLine(to: P(neck.x + 0.04, neck.y + 0.03)); tri.addLine(to: P(neck.x + 0.005, neck.y + 0.08))
            } else {
                tri.addRoundedRect(in: R(neck.x - 0.01, neck.y, 0.025, 0.09), cornerSize: CGSize(width: 0.008 * S, height: 0.008 * S))
            }
            fill(tri, color)
        case "bowtie":
            var p = Path()
            p.move(to: P(neck.x + 0.01, neck.y + 0.01))
            p.addLine(to: P(neck.x - 0.025, neck.y - 0.01)); p.addLine(to: P(neck.x - 0.02, neck.y + 0.035)); p.closeSubpath()
            p.move(to: P(neck.x + 0.01, neck.y + 0.01))
            p.addLine(to: P(neck.x + 0.045, neck.y - 0.005)); p.addLine(to: P(neck.x + 0.04, neck.y + 0.04)); p.closeSubpath()
            fill(p, color); fill(ellipse(neck.x + 0.01, neck.y + 0.012, 0.016, 0.016), dark)
        case "necktie":
            var p = Path()
            p.move(to: P(neck.x + 0.0, neck.y)); p.addLine(to: P(neck.x + 0.025, neck.y))
            p.addLine(to: P(neck.x + 0.035, neck.y + bh * 0.75)); p.addLine(to: P(neck.x + 0.012, neck.y + bh * 0.85))
            p.addLine(to: P(neck.x - 0.002, neck.y + bh * 0.7)); p.closeSubpath()
            fill(p, color)
        case "lanyard":
            var p = Path(); p.move(to: P(neck.x - 0.03, neck.y - 0.03)); p.addQuadCurve(to: P(neck.x + 0.04, neck.y - 0.02), control: P(neck.x, neck.y + 0.07))
            stroke(p, color, 0.006)
            fill(Path(roundedRect: R(neck.x - 0.005, neck.y + 0.03, 0.04, 0.05), cornerRadius: 0.006 * S), white)
            fill(Path(R(neck.x - 0.005, neck.y + 0.03, 0.04, 0.012)), color)
        case "pearls":
            for i in 0..<7 {
                let t = Double(i) / 6
                fill(ellipse(neck.x - 0.035 + 0.075 * t, neck.y - 0.02 + 0.045 * t + sin(t * .pi) * 0.02, 0.014, 0.014), color)
            }
        case "badge":
            fill(star(cx: neck.x + 0.01, cy: neck.y + 0.04, r: 0.025), color)
            stroke(star(cx: neck.x + 0.01, cy: neck.y + 0.04, r: 0.025), dark, 0.002)

        // Feet
        case "boots", "slippers":
            for x in [frontX, rearX, frontX - lw * 1.1, rearX + lw * 1.1] {
                let far = x != frontX && x != rearX
                let c = far ? dark : color
                if w.item.style == "boots" {
                    fill(Path(roundedRect: R(x - lw * 0.6, BodyRig.groundY - lw * 1.3, lw * 1.2, lw * 1.0), cornerRadius: lw * S * 0.3), c)
                    fill(ellipse(x + lw * 0.2, BodyRig.groundY - lw * 0.25, lw * 1.6, lw * 0.55), c)
                } else {
                    fill(ellipse(x + lw * 0.2, BodyRig.groundY - lw * 0.3, lw * 1.8, lw * 0.8), c)
                    if !far {
                        fill(ellipse(x + lw * 0.5, BodyRig.groundY - lw * 0.9, lw * 0.35, lw * 0.8), c)
                    }
                }
            }

        // Head
        case "cap", "policecap":
            let top = headTop + hd.h * 0.02
            fill(Path(ellipseIn: R(hd.midX - hd.w * 0.3, top - hd.h * 0.14, hd.w * 0.6, hd.h * 0.3)).intersection(Path(R(0, 0, 1, top + hd.h * 0.05))), color)
            fill(Path(roundedRect: R(hd.midX - hd.w * 0.05, top - hd.h * 0.02, hd.w * 0.42, hd.h * 0.07), cornerRadius: 0.01 * S), dark)
            if w.item.style == "policecap" {
                fill(Path(roundedRect: R(hd.midX - hd.w * 0.32, top - hd.h * 0.2, hd.w * 0.64, hd.h * 0.1), cornerRadius: 0.006 * S), color)
                fill(star(cx: hd.midX, cy: top - hd.h * 0.08, r: hd.w * 0.06), Color(hex: "#E8B923"))
            }
        case "hardhat":
            let top = headTop + hd.h * 0.03
            fill(Path(ellipseIn: R(hd.midX - hd.w * 0.3, top - hd.h * 0.2, hd.w * 0.6, hd.h * 0.4)).intersection(Path(R(0, 0, 1, top + hd.h * 0.02))), color)
            fill(Path(roundedRect: R(hd.midX - hd.w * 0.4, top - hd.h * 0.01, hd.w * 0.8, hd.h * 0.06), cornerRadius: 0.01 * S), dark)
        case "tophat":
            let top = headTop + hd.h * 0.02
            fill(Path(R(hd.midX - hd.w * 0.18, top - hd.h * 0.42, hd.w * 0.36, hd.h * 0.42)), color)
            fill(Path(R(hd.midX - hd.w * 0.18, top - hd.h * 0.12, hd.w * 0.36, hd.h * 0.06)), Color(hex: "#C0392B"))
            fill(Path(roundedRect: R(hd.midX - hd.w * 0.32, top - hd.h * 0.02, hd.w * 0.64, hd.h * 0.05), cornerRadius: 0.006 * S), color)
        case "crown":
            let top = headTop + hd.h * 0.02
            var p = Path()
            p.move(to: P(hd.midX - hd.w * 0.2, top)); p.addLine(to: P(hd.midX - hd.w * 0.22, top - hd.h * 0.2))
            p.addLine(to: P(hd.midX - hd.w * 0.1, top - hd.h * 0.1)); p.addLine(to: P(hd.midX, top - hd.h * 0.24))
            p.addLine(to: P(hd.midX + hd.w * 0.1, top - hd.h * 0.1)); p.addLine(to: P(hd.midX + hd.w * 0.22, top - hd.h * 0.2))
            p.addLine(to: P(hd.midX + hd.w * 0.2, top)); p.closeSubpath()
            fill(p, color); stroke(p, dark.opacity(0.5), 0.002)
            fill(ellipse(hd.midX, top - hd.h * 0.06, hd.w * 0.06, hd.w * 0.06), Color(hex: "#C0392B"))
        case "dome":
            let r = R(hd.midX - hd.w * 0.52, hd.midY - hd.h * 0.55, hd.w * 1.04, hd.h * 1.04)
            fill(Path(ellipseIn: r), color.opacity(0.28))
            stroke(Path(ellipseIn: r), color, 0.006)
            fill(ellipse(hd.midX - hd.w * 0.22, hd.midY - hd.h * 0.3, hd.w * 0.14, hd.h * 0.08), .white.opacity(0.7))
        case "beanie", "pompom":
            let top = headTop + hd.h * 0.06
            fill(Path(ellipseIn: R(hd.midX - hd.w * 0.31, top - hd.h * 0.24, hd.w * 0.62, hd.h * 0.44)).intersection(Path(R(0, 0, 1, top + hd.h * 0.02))), color)
            fill(Path(roundedRect: R(hd.midX - hd.w * 0.32, top - hd.h * 0.03, hd.w * 0.64, hd.h * 0.08), cornerRadius: 0.01 * S), dark)
            if w.item.style == "pompom" { fill(ellipse(hd.midX, top - hd.h * 0.25, hd.w * 0.14, hd.w * 0.14), white) }

        // Eyes
        case "glasses", "sunglasses":
            let dx = hd.w * 0.13, r = hd.w * 0.085
            for side in [-1.0, 1.0] {
                let e = R(eyes.x + side * dx - r, eyes.y - r, r * 2, r * 2)
                if w.item.style == "sunglasses" { fill(Path(ellipseIn: e), color.opacity(0.92)) }
                stroke(Path(ellipseIn: e), w.item.style == "sunglasses" ? ink : color, 0.004)
            }
            var bridge = Path(); bridge.move(to: P(eyes.x - dx + r, eyes.y)); bridge.addLine(to: P(eyes.x + dx - r, eyes.y))
            stroke(bridge, w.item.style == "sunglasses" ? ink : color, 0.004)
        case "monocle":
            let r = hd.w * 0.095, cx = eyes.x + hd.w * 0.13
            stroke(Path(ellipseIn: R(cx - r, eyes.y - r, r * 2, r * 2)), color, 0.004)
            var chain = Path(); chain.move(to: P(cx, eyes.y + r)); chain.addQuadCurve(to: P(cx + hd.w * 0.12, hd.midY + hd.h * 0.4), control: P(cx + hd.w * 0.12, eyes.y + r))
            stroke(chain, color, 0.002)

        // Held (in the mouth)
        case "briefcase":
            fill(Path(roundedRect: R(mouth.x - 0.01, mouth.y + 0.02, 0.1, 0.07), cornerRadius: 0.008 * S), color)
            stroke(Path(roundedRect: R(mouth.x + 0.015, mouth.y - 0.005, 0.04, 0.03), cornerRadius: 0.008 * S), dark, 0.005)
            fill(Path(R(mouth.x + 0.035, mouth.y + 0.045, 0.012, 0.012)), Color(hex: "#E8B923"))
        case "sword":
            var p = Path(); p.move(to: P(mouth.x - 0.04, mouth.y + 0.005)); p.addLine(to: P(mouth.x + 0.16, mouth.y - 0.05))
            stroke(p, color, 0.016)
            var hilt = Path(); hilt.move(to: P(mouth.x - 0.005, mouth.y - 0.02)); hilt.addLine(to: P(mouth.x + 0.008, mouth.y + 0.025))
            stroke(hilt, Color(hex: "#8B5A2B"), 0.012)
        case "remote":
            fill(Path(roundedRect: R(mouth.x - 0.02, mouth.y - 0.008, 0.08, 0.025), cornerRadius: 0.006 * S), color)
            fill(ellipse(mouth.x + 0.045, mouth.y + 0.004, 0.01, 0.01), Color(hex: "#D64545"))

        // Effects
        case "sparkles":
            for i in 0..<5 {
                let a = phase * 1.5 + Double(i) * 1.26
                let x = b.midX + cos(a) * b.w * 0.6, y = b.midY - 0.08 + sin(a) * 0.18
                fill(star(cx: x, cy: y, r: 0.018 + 0.006 * sin(phase * 4 + Double(i))), color)
            }
        default:
            break
        }
    }

    func star(cx: Double, cy: Double, r: Double) -> Path {
        var p = Path()
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2
            let rr = i % 2 == 0 ? r : r * 0.45
            let pt = P(cx + cos(a) * rr, cy + sin(a) * rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}
