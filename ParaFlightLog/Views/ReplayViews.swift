//
//  ReplayViews.swift
//  ParaFlightLog
//
//  Reusable UI pieces for the 3D flight replay:
//    - `VarioPalette`: the continuous variometer color gradient (kept out of
//      `ReplayEngine` so the engine stays UI-free / testable).
//    - `AltitudeProfileScrubber`: the timeline drawn as the flight's altitude
//      curve, with a generous touch target and a draggable playhead knob.
//
//  Target: iOS only
//

import SwiftUI

// MARK: - Vario color palette

/// Maps vertical speed (m/s) to a variometer color. Piecewise-linear RGB
/// between fixed stops: strong sink → red, sink → orange, neutral → cyan,
/// climb → light green, strong climb → green.
nonisolated enum VarioPalette {
    private static let stops: [(v: Double, r: Double, g: Double, b: Double)] = [
        (-4.0, 0.95, 0.15, 0.15),
        (-1.5, 1.00, 0.55, 0.10),
        ( 0.0, 0.25, 0.80, 0.95),
        ( 1.5, 0.55, 0.90, 0.30),
        ( 4.0, 0.10, 0.85, 0.25)
    ]

    static func color(_ verticalSpeed: Double) -> Color {
        let v = min(max(verticalSpeed, stops.first!.v), stops.last!.v)
        for i in 0..<(stops.count - 1) {
            let a = stops[i], b = stops[i + 1]
            if v <= b.v {
                let f = b.v > a.v ? (v - a.v) / (b.v - a.v) : 0
                return Color(red: a.r + (b.r - a.r) * f,
                             green: a.g + (b.g - a.g) * f,
                             blue: a.b + (b.b - a.b) * f)
            }
        }
        let last = stops.last!
        return Color(red: last.r, green: last.g, blue: last.b)
    }
}

// MARK: - Flight track tint palette

/// Colours the track drawn on a flight's map. Separate from `VarioPalette`,
/// which serves the 3D replay: that ramp spans ±4 m/s and is centred on cyan,
/// which washed a real paraglider track — almost all of it inside ±1 m/s —
/// into one pale mid-tone.
nonisolated enum TrackTintPalette {
    /// Sink → slate → climb. No pale middle: a near-neutral glide still has to
    /// read against both terrain and water.
    private static let vario: [(t: Double, r: Double, g: Double, b: Double)] = [
        (-1.00, 0.08, 0.35, 0.92),
        (-0.35, 0.20, 0.55, 0.90),
        ( 0.00, 0.50, 0.53, 0.58),
        ( 0.35, 1.00, 0.62, 0.08),
        ( 1.00, 0.92, 0.12, 0.08)
    ]

    /// Slow → fast, for a `tint` in 0…1. The legacy ramp, kept for tracks
    /// logged without altitude.
    private static func speedColor(_ tint: Double) -> Color {
        Color(hue: 0.33 * (1 - min(max(tint, 0), 1)), saturation: 0.85, brightness: 0.9)
    }

    static func color(_ tint: Double, kind: TrackTintKind) -> Color {
        guard kind == .vario else { return speedColor(tint) }
        let v = min(max(tint, -1), 1)
        for i in 0..<(vario.count - 1) {
            let a = vario[i], b = vario[i + 1]
            if v <= b.t {
                let f = b.t > a.t ? (v - a.t) / (b.t - a.t) : 0
                return Color(red: a.r + (b.r - a.r) * f,
                             green: a.g + (b.g - a.g) * f,
                             blue: a.b + (b.b - a.b) * f)
            }
        }
        let last = vario[vario.count - 1]
        return Color(red: last.r, green: last.g, blue: last.b)
    }

    /// Width of the dark casing drawn under the track.
    ///
    /// A coloured line alone competes with whatever the basemap puts beneath
    /// it, and where a track crosses itself — every thermal, every ridge beat —
    /// there is nothing to tell one pass from the next. The casing is what
    /// makes the line read as one object lying on top of the map.
    static let casingWidth: CGFloat = 2.0
    static let lineWidth: CGFloat = 4.5
    static let casingColor = Color.black.opacity(0.55)
}

// MARK: - AltitudeProfileScrubber

/// Timeline scrubber drawn as the flight's altitude profile: the flown part is
/// filled, a playhead knob marks the current position, and dragging scrubs
/// time. The drawing sits in a shorter band while the whole control keeps a
/// tall, finger-friendly hit area.
struct AltitudeProfileScrubber: View {
    /// Normalised altitude curve (x = time 0…1, y = altitude 0…1).
    let profile: [CGPoint]
    /// Current playback progress, 0…1.
    let progress: Double
    let onScrub: (Double) -> Void
    let onScrubEnd: () -> Void

    /// Height of the drawn curve band inside the taller touch area.
    private let bandHeight: CGFloat = 44

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let bandTop = (size.height - bandHeight) / 2
            let clampedProgress = min(max(progress, 0), 1)
            let playheadX = size.width * clampedProgress

            ZStack(alignment: .topLeading) {
                // The curve band, vertically centered.
                ZStack(alignment: .leading) {
                    profilePath(in: CGSize(width: size.width, height: bandHeight), closed: true)
                        .fill(Color.white.opacity(0.12))
                    profilePath(in: CGSize(width: size.width, height: bandHeight), closed: false)
                        .stroke(Color.white.opacity(0.4), lineWidth: 1.5)

                    profilePath(in: CGSize(width: size.width, height: bandHeight), closed: true)
                        .fill(Color.blue.opacity(0.45))
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: playheadX)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                }
                .frame(height: bandHeight)
                .offset(y: bandTop)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                // Playhead line spanning the whole height, with a knob.
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: size.height)
                    .shadow(color: .black.opacity(0.4), radius: 1)
                    .offset(x: playheadX - 1)

                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.4), radius: 2)
                    .offset(x: playheadX - 8, y: bandTop + bandHeight / 2 - 8)
            }
            .contentShape(Rectangle())   // full band is draggable
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let fraction = min(max(value.location.x / size.width, 0), 1)
                        onScrub(fraction)
                    }
                    .onEnded { _ in onScrubEnd() }
            )
        }
        .accessibilityElement()
        .accessibilityLabel("Flight timeline")
        .accessibilityHint("Drag to move through the flight")
        .accessibilityValue("\(Int(min(max(progress, 0), 1) * 100)) percent")
    }

    /// Altitude curve path; `closed` adds the baseline for a fillable area.
    private func profilePath(in size: CGSize, closed: Bool) -> Path {
        Path { path in
            guard profile.count >= 2 else {
                path.move(to: CGPoint(x: 0, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                if closed {
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.addLine(to: CGPoint(x: 0, y: size.height))
                    path.closeSubpath()
                }
                return
            }

            // Headroom so peaks don't touch the edge.
            func point(_ p: CGPoint) -> CGPoint {
                CGPoint(x: p.x * size.width,
                        y: size.height - (p.y * (size.height - 10) + 5))
            }

            path.move(to: point(profile[0]))
            for p in profile.dropFirst() { path.addLine(to: point(p)) }
            if closed {
                path.addLine(to: CGPoint(x: profile.last.map { $0.x * size.width } ?? size.width, y: size.height))
                path.addLine(to: CGPoint(x: profile.first.map { $0.x * size.width } ?? 0, y: size.height))
                path.closeSubpath()
            }
        }
    }
}

// MARK: - Track gradient legend

/// The key for the coloured track on a flight map.
///
/// Small and horizontal rather than a labelled scale: the point is to say what
/// the colours mean at a glance, not to let anyone read a value off the map.
struct TrackGradientLegend: View {
    let kind: TrackTintKind

    private var stops: [Color] {
        let samples = stride(from: -1.0, through: 1.0, by: 0.1)
        switch kind {
        case .vario: return samples.map { TrackTintPalette.color($0, kind: .vario) }
        case .speed: return stride(from: 0.0, through: 1.0, by: 0.05).map {
            TrackTintPalette.color($0, kind: .speed)
        }
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            // Written out rather than picked with a ternary: a conditional
            // between two literals can resolve to Text's plain-String
            // overload, which never reaches the string catalog. The app has
            // already shipped that bug once.
            if kind == .vario {
                Text("Sinking").modifier(TrackGradientLegendLabel())
            } else {
                Text("Slower").modifier(TrackGradientLegendLabel())
            }

            LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing)
                .frame(height: 6)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(.black.opacity(0.25), lineWidth: 0.5))

            if kind == .vario {
                Text("Climbing").modifier(TrackGradientLegendLabel())
            } else {
                Text("Faster").modifier(TrackGradientLegendLabel())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind == .vario
                            ? "Track colour: blue is sinking, red is climbing"
                            : "Track colour: green is slower, red is faster")
    }
}

/// Shared styling for the legend's two end labels.
private struct TrackGradientLegendLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}
