//
//  FlightTrackGradient.swift
//  ParaFlightLog
//
//  Turns a raw GPS track into a handful of coloured runs for the static
//  flight maps. Pure and UI-free so it can be unit-tested and run off the
//  main actor; the views map `tint` to an actual colour.
//
//  Target: iOS only
//

import Foundation
import CoreLocation

/// How a track's colour was derived.
nonisolated enum TrackTintKind {
    /// `tint` is -1 (sinking hard) … 0 (level) … +1 (climbing hard).
    case vario
    /// `tint` is 0 (slowest) … 1 (fastest), scaled to the track's own spread.
    case speed
}

/// One stretch of track sharing a colour.
nonisolated struct TrackRun: Identifiable {
    let id: Int
    let coordinates: [CLLocationCoordinate2D]
    /// Normalised value driving the colour; range depends on `kind`.
    let tint: Double
}

/// Builds the coloured runs drawn on the flight detail maps.
///
/// The maps used to colour by **ground speed**, which is close to the wrong
/// variable for a wing: a paraglider spends the whole flight within a few km/h
/// of trim, so the ramp mostly separated ground time from air time. What
/// actually varies — and what a pilot reads a track for — is vertical speed.
/// Climbs and glides then show up as distinct stretches, which is what makes
/// the overlapping passes of a thermal or a ridge beat legible at all.
///
/// Ground speed stays as the fallback for tracks logged without altitude.
nonisolated enum FlightTrackGradient {

    /// Window over which altitude is differentiated, in seconds.
    ///
    /// Barometric and GPS altitude are both noisy at the one-second scale, and
    /// an unsmoothed derivative renders as confetti. Fifteen seconds is about
    /// one turn in a thermal: long enough to kill the noise, short enough that
    /// entering and leaving lift still reads as a change.
    static let varioWindow: TimeInterval = 15

    /// Ground speed above which two consecutive points cannot be one glide,
    /// m/s. 40 m/s is 144 km/h — far above anything a wing does, speedflying
    /// included, so crossing it means the receiver lost the fix and picked it
    /// up again somewhere else.
    ///
    /// Drawn through, such a gap becomes a straight bar across the map, which
    /// on a flight framed to a kilometre is the most prominent thing on it and
    /// is not a path anyone flew. One in ten of a 297-flight logbook's tracks
    /// contains at least one, lasting a median of five seconds. The line is
    /// broken there instead.
    static let maximumGroundSpeed: Double = 40

    /// Vertical speed at which the colour ramp saturates, m/s.
    ///
    /// Measured against a real 297-flight logbook: the 5th-to-95th percentile
    /// of smoothed vario sits inside ±1.5 m/s for every discipline. The
    /// replay's ±4 m/s scale, applied here, left almost every track a single
    /// washed-out mid-tone. A fixed limit rather than a per-flight one, so the
    /// same colour means the same climb rate from one flight to the next.
    static let varioRange: Double = 0.8

    /// Builds the runs, or nil when the track is too short or too sparse to
    /// colour — the caller then draws one plain line.
    static func runs(for track: [GPSTrackPoint], maxRuns: Int = 160) -> (runs: [TrackRun], kind: TrackTintKind)? {
        guard track.count >= 4 else { return nil }
        let points = track.sorted { $0.timestamp < $1.timestamp }

        let breaks = signalGaps(points)
        if let tints = varioTints(points) {
            return (group(points, tints: tints, breaks: breaks, maxRuns: maxRuns), .vario)
        }
        if let tints = speedTints(points) {
            return (group(points, tints: tints, breaks: breaks, maxRuns: maxRuns), .speed)
        }
        return nil
    }

    /// Indices `i` where the step to `i + 1` is too fast to have been flown.
    static func signalGaps(_ points: [GPSTrackPoint]) -> Set<Int> {
        var gaps: Set<Int> = []
        for i in 0..<max(points.count - 1, 0) {
            let a = points[i], b = points[i + 1]
            let dt = b.timestamp.timeIntervalSince(a.timestamp)
            guard dt > 0 else { continue }
            let here = CLLocation(latitude: a.latitude, longitude: a.longitude)
            let next = CLLocation(latitude: b.latitude, longitude: b.longitude)
            if next.distance(from: here) / dt > maximumGroundSpeed { gaps.insert(i) }
        }
        return gaps
    }

    // MARK: - Tints

    /// Smoothed vertical speed per point, normalised to -1…1.
    ///
    /// Returns nil when fewer than half the points carry an altitude, or when
    /// the track is so short that the window covers all of it.
    private static func varioTints(_ points: [GPSTrackPoint]) -> [Double]? {
        let withAltitude = points.filter { $0.altitude != nil }
        guard withAltitude.count * 2 >= points.count, withAltitude.count >= 4 else { return nil }
        guard let first = points.first, let last = points.last,
              last.timestamp.timeIntervalSince(first.timestamp) >= varioWindow else { return nil }

        let times = points.map { $0.timestamp.timeIntervalSince(first.timestamp) }
        let half = varioWindow / 2

        var tints = [Double](repeating: 0, count: points.count)
        var low = 0, high = 0
        for i in points.indices {
            // Both ends only move forward, so the whole pass is O(n).
            while low < i, times[i] - times[low] > half { low += 1 }
            while high < points.count - 1, times[high] - times[i] < half { high += 1 }

            // Nearest altitude-bearing sample at each end of the window.
            guard let a = altitude(points, from: high, towards: low),
                  let b = altitude(points, from: low, towards: high),
                  a.index != b.index else { continue }
            let dt = times[a.index] - times[b.index]
            guard dt > 0 else { continue }
            tints[i] = clamp((a.value - b.value) / dt / varioRange, -1, 1)
        }
        return tints
    }

    /// Ground speed per point, scaled across the track's 5th–95th percentiles
    /// so a single GPS spike cannot flatten the ramp.
    private static func speedTints(_ points: [GPSTrackPoint]) -> [Double]? {
        let speeds = points.compactMap(\.speed)
        guard speeds.count * 2 >= points.count, speeds.count >= 4 else { return nil }
        let sorted = speeds.sorted()
        let low = sorted[Int(Double(sorted.count - 1) * 0.05)]
        let high = sorted[Int(Double(sorted.count - 1) * 0.95)]
        let span = max(high - low, 0.1)
        return points.map { clamp((($0.speed ?? low) - low) / span, 0, 1) }
    }

    // MARK: - Grouping

    /// Collapses per-point tints into runs of a similar colour, so a 4000-point
    /// track draws as a few dozen polylines instead of thousands.
    ///
    /// Consecutive runs share their boundary point, so the polylines meet
    /// without a gap and without drawing any segment twice. The only breaks
    /// are the deliberate ones, where the receiver lost its fix.
    private static func group(_ points: [GPSTrackPoint], tints: [Double], breaks: Set<Int>, maxRuns: Int) -> [TrackRun] {
        // Quantisation sets how many distinct colours a track can show. Coarse
        // enough to merge noise into blocks, fine enough to keep a gradient.
        let bands = 14.0
        let minimumLength = max(2, points.count / max(maxRuns, 1))

        var runs: [TrackRun] = []
        // The loop below reads breaks from index 1 on, so a gap in the very
        // first segment has to be stepped over here.
        var start = breaks.contains(0) ? 1 : 0
        var id = 0

        func band(_ t: Double) -> Int { Int((t * bands).rounded()) }

        func emit(_ range: ClosedRange<Int>) {
            let slice = points[range]
            guard slice.count >= 2 else { return }
            let mean = tints[range].reduce(0, +) / Double(slice.count)
            runs.append(TrackRun(
                id: id,
                coordinates: slice.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) },
                tint: mean
            ))
            id += 1
        }

        for i in 1..<points.count {
            // A gap ends the run at the last real point and restarts after it,
            // with no segment spanning the two — that segment is the artefact.
            if breaks.contains(i) {
                emit(start...i)
                start = i + 1
                continue
            }
            let longEnough = i - start >= minimumLength
            let changed = band(tints[i]) != band(tints[start])
            guard (longEnough && changed) || i == points.count - 1 else { continue }

            // The next run starts exactly where this one ends, so the line is
            // continuous across a colour change. Resuming at `i` instead drew
            // the segment either side of every join twice.
            let end = min(i + 1, points.count - 1)
            emit(start...end)
            start = end
        }
        if start < points.count - 1 { emit(start...(points.count - 1)) }
        return runs
    }

    private static func clamp(_ x: Double, _ low: Double, _ high: Double) -> Double {
        min(max(x, low), high)
    }

    /// Walks from `from` towards `towards` for the first point that has an
    /// altitude, so a gap in barometric data shortens the window instead of
    /// dropping the sample.
    private static func altitude(_ points: [GPSTrackPoint], from: Int, towards: Int) -> (index: Int, value: Double)? {
        let step = from <= towards ? 1 : -1
        var i = from
        while i >= 0, i < points.count {
            if let altitude = points[i].altitude { return (i, altitude) }
            if i == towards { break }
            i += step
        }
        return nil
    }
}
