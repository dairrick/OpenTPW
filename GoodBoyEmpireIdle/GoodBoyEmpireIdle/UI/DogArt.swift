import SwiftUI
import UIKit
import IdleEngine

// PLACEHOLDER ART: dogs without approved sprites (the player's first dog, every
// breed and Astro/Mildred) are drawn in code from the colors and shapes in
// economy.json. When real art is added as "<dogid>_<pose>" in the asset
// catalog, `PackDogView` switches to it automatically.

/// A friendly cartoon dog face built from simple shapes.
struct DrawnDogHead: View {
    let portrait: ManagerPortrait
    var size: CGFloat = 80
    var happy = true

    var body: some View {
        let coat = Color(hex: portrait.coatHex)
        let accent = Color(hex: portrait.accentHex)
        let muzzle = portrait.muzzleHex.map { Color(hex: $0) } ?? coat.blended(with: .white, amount: 0.45)
        let s = size
        let curly = portrait.curly == true

        ZStack {
            ears(accent: accent, behind: true)
            // Head
            Ellipse().fill(coat)
                .frame(width: s * 0.70, height: s * 0.64)
                .offset(y: s * 0.06)
            if curly {
                // Fluffy outline and top pouf
                ForEach(0..<9, id: \.self) { i in
                    let angle = Double(i) / 9 * 2 * .pi - .pi / 2
                    Circle().fill(coat)
                        .frame(width: s * 0.24, height: s * 0.24)
                        .offset(x: cos(angle) * s * 0.31, y: sin(angle) * s * 0.27 + s * 0.04)
                }
                Circle().fill(coat).frame(width: s * 0.34, height: s * 0.30).offset(y: -s * 0.25)
            }
            pattern(accent: accent, muzzle: muzzle)
            // Muzzle
            Ellipse().fill(muzzle)
                .frame(width: s * 0.38, height: s * 0.26)
                .offset(y: s * 0.22)
            // Eyes
            HStack(spacing: s * 0.17) { eye; eye }
                .offset(y: s * 0.02)
            // Nose
            Ellipse().fill(Color(red: 0.15, green: 0.12, blue: 0.11))
                .frame(width: s * 0.14, height: s * 0.10)
                .offset(y: s * 0.15)
            // Mouth + tongue
            if happy {
                SmileShape()
                    .stroke(Color(red: 0.15, green: 0.12, blue: 0.11), style: StrokeStyle(lineWidth: max(1, s * 0.022), lineCap: .round))
                    .frame(width: s * 0.18, height: s * 0.07)
                    .offset(y: s * 0.25)
                Capsule().fill(Color(red: 0.93, green: 0.45, blue: 0.52))
                    .frame(width: s * 0.08, height: s * 0.09)
                    .offset(y: s * 0.31)
            }
            ears(accent: accent, behind: false)
        }
        .frame(width: s, height: s)
        .accessibilityHidden(true)
    }

    private var eye: some View {
        Circle().fill(Color(red: 0.15, green: 0.12, blue: 0.11))
            .frame(width: size * 0.09, height: size * 0.09)
            .overlay(alignment: .topTrailing) {
                Circle().fill(.white).frame(width: size * 0.03, height: size * 0.03).offset(x: -size * 0.008, y: size * 0.01)
            }
    }

    /// Floppy and semi-drop ears hang in front of the head; upright and folded
    /// ears sit behind its top edge.
    @ViewBuilder private func ears(accent: Color, behind: Bool) -> some View {
        let s = size
        switch portrait.earStyle {
        case "upright":
            if behind {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    EarTriangle().fill(accent)
                        .frame(width: s * 0.26, height: s * 0.34)
                        .overlay(EarTriangle().fill(Color(red: 0.95, green: 0.70, blue: 0.70)).padding(s * 0.06).offset(y: s * 0.03))
                        .rotationEffect(.degrees(side * 14))
                        .offset(x: side * s * 0.24, y: -s * 0.24)
                }
            }
        case "folded":
            if !behind {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    EarTriangle().fill(accent)
                        .frame(width: s * 0.22, height: s * 0.18)
                        .rotationEffect(.degrees(180 + side * 25))
                        .offset(x: side * s * 0.25, y: -s * 0.17)
                }
            }
        case "semiDrop":
            if !behind {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    Ellipse().fill(accent)
                        .frame(width: s * 0.20, height: s * 0.32)
                        .rotationEffect(.degrees(side * 35))
                        .offset(x: side * s * 0.32, y: -s * 0.12)
                }
            }
        default: // floppy
            if !behind {
                ForEach([-1.0, 1.0], id: \.self) { side in
                    Ellipse().fill(accent)
                        .frame(width: s * 0.20, height: s * 0.44)
                        .rotationEffect(.degrees(side * 12))
                        .offset(x: side * s * 0.36, y: s * 0.04)
                }
            }
        }
    }

    @ViewBuilder private func pattern(accent: Color, muzzle: Color) -> some View {
        let s = size
        switch portrait.pattern ?? "none" {
        case "mask":
            Ellipse().fill(muzzle)
                .frame(width: s * 0.56, height: s * 0.36)
                .offset(y: s * 0.17)
            HStack(spacing: s * 0.20) {
                Circle().fill(muzzle).frame(width: s * 0.07, height: s * 0.07)
                Circle().fill(muzzle).frame(width: s * 0.07, height: s * 0.07)
            }
            .offset(y: -s * 0.07)
        case "blaze":
            Capsule().fill(muzzle)
                .frame(width: s * 0.10, height: s * 0.42)
                .offset(y: -s * 0.02)
        case "patch":
            Ellipse().fill(accent)
                .frame(width: s * 0.20, height: s * 0.18)
                .offset(x: -s * 0.13, y: s * 0.02)
        case "spots":
            ForEach(Array([(-0.18, -0.12), (0.2, -0.05), (0.05, -0.2)].enumerated()), id: \.offset) { _, p in
                Circle().fill(accent).frame(width: s * 0.08, height: s * 0.08).offset(x: s * p.0, y: s * p.1)
            }
        default:
            EmptyView()
        }
    }
}

private struct EarTriangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }
}

private struct SmileShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX + r.width * 0.25, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - r.width * 0.25, y: r.maxY))
        return p
    }
}

extension Color {
    /// Simple sRGB blend (used to lighten a coat color for the default muzzle).
    func blended(with other: Color, amount: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(amount)
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t))
    }
}

/// Any dog in the pack, full size: the real sprite when art exists (Diesel,
/// Yeti), otherwise the drawn head, with the same hop and breathing motion.
struct PackDogView: View {
    @EnvironmentObject var store: GameStore
    let managerID: String
    var pose: DogPose = .idle
    var height: CGFloat = 60
    var facingLeft = false
    var hopCount = 0

    @State private var hopping = false
    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dog = DogID(rawValue: managerID)
        if PoseLibrary.image(for: dog, pose: pose) != nil {
            DogSpriteView(dog: dog, pose: pose, height: height, facingLeft: facingLeft, hopCount: hopCount)
        } else if let m = store.config.manager(managerID) {
            DrawnDogHead(portrait: store.sim.portrait(m, store.state), size: height, happy: true)
                .scaleEffect(x: 1, y: breathing ? 1.02 : 1, anchor: .bottom)
                .offset(y: hopping ? -height * 0.12 : 0)
                .onChange(of: hopCount) { _, _ in hop() }
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathing = true }
                }
        }
    }

    private func hop() {
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.16, dampingFraction: 0.55)) { hopping = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { hopping = false }
        }
    }
}
