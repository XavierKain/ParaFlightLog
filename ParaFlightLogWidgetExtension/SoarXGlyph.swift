//
//  SoarXGlyph.swift
//  ParaFlightLogWidgetExtension
//
//  The paraglider mark, drawn rather than rasterized.
//
//  Target: Widget Extension (iOS + watchOS)
//

import SwiftUI

/// The app's paraglider mark, sized for a complication.
///
/// Drawn as a vector instead of shipped as a PNG for three reasons a watch
/// complication makes unforgiving:
///
///  * **Tinting.** The system renders complications in accented, vibrant or
///    full-colour mode depending on the watch face. A colour raster is
///    desaturated into a grey smudge; a filled path picks up the face's tint.
///  * **Size.** One path serves the 41 mm circular corner and the 49 mm Ultra
///    rectangular slot without a resampling blur.
///  * **Framing.** The old asset was a square crop of the app icon squeezed
///    into a circle, which sliced the wordmark across the bottom edge. A shape
///    laid out in its own unit square cannot be cut off by its container.
///
/// The curves themselves live in `ParagliderGlyph`, shared with the app so the
/// complication and the map markers cannot drift apart.
struct SoarXGlyph: View {
    var body: some View {
        ParagliderGlyphView()
    }
}

#Preview {
    HStack(spacing: 16) {
        SoarXGlyph().frame(width: 24, height: 24)
        SoarXGlyph().frame(width: 48, height: 48)
        SoarXGlyph().frame(width: 96, height: 96)
    }
    .padding()
}
