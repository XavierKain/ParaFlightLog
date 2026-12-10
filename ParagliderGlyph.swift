//
//  ParagliderGlyph.swift
//  ParaFlightLog
//
//  The paraglider mark's geometry, in one place.
//
//  Target: iOS app + widget extensions
//

import SwiftUI

/// A paraglider seen from the side: crescent canopy, risers, pilot.
///
/// Geometry only, so the complication, the app and a Mapbox bitmap all draw
/// the same wing. It lives in a unit square and is mapped through a caller-
/// supplied point function, which is what lets the same curves serve a 20 pt
/// marker and a 96 pt preview without a second set of numbers.
nonisolated enum ParagliderGlyph {

    /// Line weight for the risers, relative to the glyph's size.
    static let riserWidth: CGFloat = 0.018

    /// The drawn ink spans y 0.12 to 0.935 of the unit square, so its midpoint
    /// sits below the square's. Left uncorrected the mark hangs high in a
    /// circular frame, which reads as a misalignment rather than as a glider
    /// with air beneath it. Lifting by the difference centres the ink itself,
    /// which is what the eye measures.
    static let inkOffsetY: CGFloat = 0.5 - (0.12 + 0.935) / 2

    /// The canopy: two arcs sharing their tips, so the wing reads as a crescent
    /// with the camber of an inflated glider rather than a flat banana.
    ///
    /// Span-to-depth is held near 6:1 and the tips hang below the centre. A
    /// rounder dome over a wide fan of lines reads as a parachute instead —
    /// what separates the two silhouettes is the aspect ratio, not the detail.
    static func canopy(_ p: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var path = Path()
        path.move(to: p(0.03, 0.40))
        path.addQuadCurve(to: p(0.97, 0.40), control: p(0.50, 0.12))
        path.addQuadCurve(to: p(0.03, 0.40), control: p(0.50, 0.33))
        path.closeSubpath()
        return path
    }

    /// Four risers fanning from the canopy's trailing edge to the pilot.
    ///
    /// The anchors are points sampled off the canopy's lower curve, so the
    /// lines meet the wing exactly rather than floating under it.
    static func risers(_ p: (CGFloat, CGFloat) -> CGPoint) -> Path {
        let hang = p(0.50, 0.825)
        var path = Path()
        for anchor in [(0.735, 0.374), (0.594, 0.366), (0.406, 0.366), (0.265, 0.374)] {
            path.move(to: p(anchor.0, anchor.1))
            path.addLine(to: hang)
        }
        return path
    }

    /// The pilot, a single mass — at marker size a harness and a body resolve
    /// into one blob anyway, so draw the blob deliberately.
    static func pilot(_ p: (CGFloat, CGFloat) -> CGPoint) -> Path {
        let centre = p(0.50, 0.885)
        let radius = p(0.55, 0.885).x - centre.x
        return Path(ellipseIn: CGRect(
            x: centre.x - radius, y: centre.y - radius,
            width: radius * 2, height: radius * 2
        ))
    }

    /// Maps the unit square onto `size`, centred on the shortest side, with the
    /// ink correction applied.
    static func mapper(in size: CGSize) -> (CGFloat, CGFloat) -> CGPoint {
        let scale = min(size.width, size.height)
        let originX = (size.width - scale) / 2
        let originY = (size.height - scale) / 2
        return { x, y in
            CGPoint(x: originX + x * scale, y: originY + (y + inkOffsetY) * scale)
        }
    }
}

/// The mark as a view: one colour, filled and stroked.
struct ParagliderGlyphView: View {
    var body: some View {
        Canvas { context, size in
            let point = ParagliderGlyph.mapper(in: size)
            let scale = min(size.width, size.height)
            context.fill(ParagliderGlyph.canopy(point), with: .style(.primary))
            context.stroke(
                ParagliderGlyph.risers(point),
                with: .style(.primary),
                style: StrokeStyle(lineWidth: ParagliderGlyph.riserWidth * scale, lineCap: .round)
            )
            context.fill(ParagliderGlyph.pilot(point), with: .style(.primary))
        }
        .accessibilityHidden(true)
    }
}

// watchOS has UIKit but no UIGraphicsImageRenderer, and no map to
// put a bitmap on either.
#if canImport(UIKit) && !os(watchOS)
import UIKit

extension ParagliderGlyph {
    /// The mark as a bitmap, for the map layers that take a `UIImage` rather
    /// than a view (Mapbox style images).
    ///
    /// `UIGraphicsImageRenderer` has a y-down origin like `Canvas`, so the
    /// unit-square geometry carries over unchanged.
    static func image(side: CGFloat, color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let point = mapper(in: CGSize(width: side, height: side))
            color.setFill()
            color.setStroke()

            cg.addPath(canopy(point).cgPath)
            cg.fillPath()

            cg.setLineWidth(max(riserWidth * side, 0.75))
            cg.setLineCap(.round)
            cg.addPath(risers(point).cgPath)
            cg.strokePath()

            cg.addPath(pilot(point).cgPath)
            cg.fillPath()
        }
    }
}
#endif
