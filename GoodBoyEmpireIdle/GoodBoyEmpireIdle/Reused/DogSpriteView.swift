import SwiftUI

// REUSED unchanged from the original Good Boy Empire project.
import UIKit

/// Finds the right image for a dog + pose, walking the pose's fallback chain
/// (see Models/DogPose.swift) until it finds art that exists in Assets.xcassets.
enum PoseLibrary {
    static func image(for dog: DogID, pose: DogPose) -> (image: UIImage, pose: DogPose)? {
        for candidate in pose.resolutionChain {
            if let image = UIImage(named: candidate.assetName(for: dog)) {
                return (image, candidate)
            }
        }
        return nil
    }

    /// Poses that have real art for this dog (used by the Dogs tab gallery).
    static func drawnPoses(for dog: DogID) -> [DogPose] {
        DogPose.allCases.filter { UIImage(named: $0.assetName(for: dog)) != nil }
    }
}

/// Draws one dog in one pose, with a hop when `hopCount` changes and a gentle
/// breathing motion while resting. All poses of a dog share the same canvas
/// height and baseline, so swapping poses never makes the dog jump or resize.
struct DogSpriteView: View {
    let dog: DogID
    let pose: DogPose
    let height: CGFloat
    var facingLeft = false
    var hopCount = 0

    @State private var hopping = false
    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let resolved = PoseLibrary.image(for: dog, pose: pose)
        ZStack(alignment: .bottom) {
            if let resolved {
                Image(uiImage: resolved.image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .id(resolved.pose)
                    .transition(.opacity)
            } else {
                // No art at all for this dog yet: a friendly stand-in, never a crash.
                Circle()
                    .fill(Theme.color(for: dog).opacity(0.85))
                    .overlay(Image(systemName: "pawprint.fill").font(.largeTitle).foregroundStyle(.white))
                    .padding(height * 0.2)
            }
        }
        .frame(height: height)
        .animation(.easeInOut(duration: 0.18), value: resolved?.pose)
        .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
        .scaleEffect(x: 1, y: breathing ? 1.015 : 1, anchor: .bottom)
        .offset(y: hopping ? -height * 0.12 : 0)
        .onChange(of: hopCount) { _, _ in hop() }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathing = true }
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
