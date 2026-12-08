import SwiftUI

// REUSED from the original Good Boy Empire project (Views/Components/Components.swift).
// Changes: RarityBadge takes the config's rarity string.

// Reusable building blocks used on every screen.

// MARK: - Bone icon (the currency symbol, drawn — not an SF Symbol)

struct BoneShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let r = h * 0.26
        let barInset = r * 1.2
        p.addRoundedRect(in: CGRect(x: rect.minX + barInset, y: rect.midY - h * 0.17,
                                    width: w - barInset * 2, height: h * 0.34),
                         cornerSize: CGSize(width: h * 0.1, height: h * 0.1))
        for (cx, cy) in [(rect.minX + r, rect.midY - r * 0.75), (rect.minX + r, rect.midY + r * 0.75),
                         (rect.maxX - r, rect.midY - r * 0.75), (rect.maxX - r, rect.midY + r * 0.75)] {
            p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }
        return p
    }
}

struct BoneIcon: View {
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            BoneShape().fill(Color(red: 0.99, green: 0.95, blue: 0.86))
            BoneShape().stroke(Color(red: 0.45, green: 0.30, blue: 0.20), lineWidth: max(1, size * 0.07))
        }
        .frame(width: size, height: size * 0.55)
        .rotationEffect(.degrees(-20))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Resource display

/// The big bones counter with the per-second rate underneath.
struct ResourceDisplay: View {
    let amount: Double
    let perSecond: Double

    var body: some View {
        HStack(spacing: 10) {
            BoneIcon(size: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text(BigNumber.format(amount))
                    .font(.game(.title, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: amount))
                    .animation(.snappy(duration: 0.25), value: BigNumber.format(amount))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(BigNumber.rate(perSecond)) \(GameConfig.Currency.plural.lowercased())/sec")
                    .font(.game(.caption, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BigNumber.format(amount)) \(GameConfig.Currency.plural), earning \(BigNumber.rate(perSecond)) per second")
    }
}

// MARK: - Price / buy button

/// The chunky "press me" button used for every purchase.
struct ChunkyButtonStyle: ButtonStyle {
    var tint: Color
    var enabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        return configuration.label
            .font(.game(.subheadline, weight: .bold))
            .foregroundStyle(enabled ? Color.white : Theme.inkSoft)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(enabled ? tint : Theme.inkSoft.opacity(0.15))
                    .shadow(color: enabled ? tint.opacity(0.6) : .clear, radius: 0, x: 0, y: pressed ? 0 : 4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.black.opacity(enabled ? 0.12 : 0.05), lineWidth: 1)
                    )
            )
            .offset(y: pressed ? 3 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
    }
}

/// A button showing a price with the bone icon.
struct PriceButton: View {
    let title: String
    let cost: Double
    let affordable: Bool
    var tint: Color = Theme.diesel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if !title.isEmpty { Text(title) }
                BoneIcon(size: 18)
                Text(BigNumber.format(cost)).monospacedDigit()
            }
        }
        .buttonStyle(ChunkyButtonStyle(tint: tint, enabled: affordable))
        .disabled(!affordable)
        .accessibilityLabel("\(title.isEmpty ? "Buy" : title) for \(BigNumber.format(cost)) \(GameConfig.Currency.plural)")
        .accessibilityHint(affordable ? "" : "Not enough \(GameConfig.Currency.plural.lowercased()) yet")
    }
}

// MARK: - Progress bar

struct GameProgressBar: View {
    let value: Double   // 0...1
    var tint: Color = Theme.leaf
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.ink.opacity(0.10))
                Capsule()
                    .fill(tint)
                    .frame(width: max(height, geo.size.width * min(1, max(0, value))))
                    .opacity(value > 0 ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: value)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(min(1, max(0, value)) * 100)) percent")
    }
}

// MARK: - Locked card

/// Teaser for something not discovered yet.
struct LockedCard: View {
    let hint: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Theme.ink.opacity(0.08))
                Image(systemName: "questionmark")
                    .font(.game(.title2, weight: .heavy))
                    .foregroundStyle(Theme.inkSoft.opacity(0.6))
            }
            .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Something new…")
                    .font(.game(.headline, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
                Label(hint, systemImage: "lock.fill")
                    .font(.game(.footnote, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .gameCard()
        .opacity(0.85)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Locked. \(hint)")
    }
}

// MARK: - Speech bubble

struct SpeechBubbleView: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.game(.caption, weight: .bold))
            .foregroundStyle(Color(red: 0.25, green: 0.16, blue: 0.10))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                BubbleShape()
                    .fill(Color.white)
                    .overlay(BubbleShape().stroke(tint, lineWidth: 2))
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            )
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 160)
    }
}

/// Rounded rectangle with a little tail at the bottom-center.
struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tail: CGFloat = 7
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - tail)
        var p = Path(roundedRect: body, cornerRadius: 12, style: .continuous)
        p.move(to: CGPoint(x: rect.midX - 7, y: body.maxY - 0.5))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX + 7, y: body.maxY - 0.5))
        p.closeSubpath()
        return p
    }
}

// MARK: - Small pieces

struct CountBadge: View {
    let count: Int
    var tint: Color = Theme.diesel

    var body: some View {
        Text("\(count)")
            .font(.game(.subheadline, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint))
            .accessibilityLabel("\(count) owned")
    }
}

struct RarityBadge: View {
    let rarity: String
    var body: some View {
        Text(rarity.uppercased())
            .font(.game(.caption2, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.color(forRarity: rarity)))
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.game(.title3, weight: .heavy))
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.game(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A tab-wide warm background.
struct GameBackground: View {
    var body: some View {
        Theme.background.ignoresSafeArea()
    }
}
