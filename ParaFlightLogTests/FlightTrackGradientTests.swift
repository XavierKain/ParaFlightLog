//
//  FlightTrackGradientTests.swift
//  ParaFlightLogTests
//
//  The track-colouring maths behind the flight detail maps.
//
//  What matters here is the choices the shipping code depends on: that a
//  climb and a glide get opposite tints, that colouring survives gaps in the
//  altitude data, that a track without altitude still gets coloured by speed,
//  and that run grouping stays bounded and leaves no gaps in the line.
//

import Foundation
import CoreLocation
import Testing
@testable import ParaFlightLog

private func track(
    seconds: Int,
    altitude: (Int) -> Double?,
    speed: (Int) -> Double? = { _ in 8 }
) -> [GPSTrackPoint] {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    return (0..<seconds).map { i in
        GPSTrackPoint(
            timestamp: start.addingTimeInterval(Double(i)),
            // A gentle drift, so consecutive points are never identical.
            latitude: 45.0 + Double(i) * 0.00002,
            longitude: 6.0 + Double(i) * 0.00002,
            altitude: altitude(i),
            speed: speed(i)
        )
    }
}

@Suite("Flight track gradient")
struct FlightTrackGradientTests {

    @Test("A steady climb and a steady glide land on opposite sides of the ramp")
    func climbAndGlideAreOpposite() throws {
        // +1.5 m/s for 60 s, then -1.5 m/s for 60 s.
        let points = track(seconds: 120, altitude: { i in
            i < 60 ? 1000 + Double(i) * 1.5 : 1090 - Double(i - 60) * 1.5
        })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.kind == .vario)

        // Sample the middle of each half, away from the window's edges.
        let climbing = result.runs.filter { $0.coordinates.count > 1 }
        #expect(climbing.contains { $0.tint > 0.5 }, "no run reads as climbing")
        #expect(climbing.contains { $0.tint < -0.5 }, "no run reads as sinking")
    }

    @Test("The ramp saturates, so a 6 m/s dive is not off the scale")
    func tintStaysNormalised() throws {
        let points = track(seconds: 60, altitude: { i in 2000 - Double(i) * 6 })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.runs.allSatisfy { $0.tint >= -1.0001 && $0.tint <= 1.0001 })
    }

    @Test("Level flight sits near the middle of the ramp")
    func levelFlightIsNeutral() throws {
        let points = track(seconds: 60, altitude: { _ in 1200 })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.runs.allSatisfy { abs($0.tint) < 0.1 })
    }

    @Test("A gap in the altitude data does not break the colouring")
    func altitudeGapsTolerated() throws {
        // Every third sample has no altitude, as happens when the barometer
        // drops out mid-flight.
        let points = track(seconds: 90, altitude: { i in
            i % 3 == 0 ? nil : 1000 + Double(i) * 1.2
        })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.kind == .vario)
        #expect(result.runs.contains { $0.tint > 0.5 })
    }

    @Test("Without altitude it falls back to ground speed, not to nothing")
    func fallsBackToSpeed() throws {
        let points = track(seconds: 90, altitude: { _ in nil }, speed: { i in Double(i) / 9 })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.kind == .speed)
        #expect(result.runs.allSatisfy { $0.tint >= 0 && $0.tint <= 1 })
        #expect(result.runs.contains { $0.tint > 0.7 })
    }

    @Test("With neither altitude nor speed there is nothing to colour")
    func noDataMeansNoGradient() {
        let points = track(seconds: 90, altitude: { _ in nil }, speed: { _ in nil })
        #expect(FlightTrackGradient.runs(for: points) == nil)
    }

    @Test("A track too short to fill the smoothing window is not treated as vario")
    func shortTrackFallsBack() throws {
        let points = track(seconds: 8, altitude: { i in 1000 + Double(i) })
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.kind == .speed, "8 s is shorter than the 15 s vario window")
    }

    @Test("Runs stay bounded and join without gaps on a long track")
    func runsAreBoundedAndContiguous() throws {
        // 40 minutes of alternating climbs and glides, one sample a second.
        let points = track(seconds: 2400, altitude: { i in
            1000 + Double(i / 120 % 2 == 0 ? i % 120 : 120 - i % 120) * 1.4
        })
        let result = try #require(FlightTrackGradient.runs(for: points, maxRuns: 60))
        #expect(result.runs.count <= 90, "run count ran away: \(result.runs.count)")
        #expect(result.runs.allSatisfy { $0.coordinates.count >= 2 })

        // Each run must start where the previous one ended, or the drawn line
        // shows a gap at every colour change.
        for (a, b) in zip(result.runs, result.runs.dropFirst()) {
            let end = try #require(a.coordinates.last)
            let start = try #require(b.coordinates.first)
            #expect(abs(end.latitude - start.latitude) < 1e-9)
            #expect(abs(end.longitude - start.longitude) < 1e-9)
        }
    }

    @Test("Points arriving out of order are sorted, not drawn as a zigzag")
    func unsortedInputIsSorted() throws {
        let points = track(seconds: 120, altitude: { i in 1000 + Double(i) * 1.2 }).shuffled()
        let result = try #require(FlightTrackGradient.runs(for: points))
        #expect(result.kind == .vario)
        #expect(result.runs.contains { $0.tint > 0.5 })
    }
}

@Suite("Track signal gaps")
struct FlightTrackSignalGapTests {

    /// A straight-line hop of `metres` in one second, in the middle of an
    /// otherwise ordinary track.
    private func trackWithHop(metres: Double) -> [GPSTrackPoint] {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var points: [GPSTrackPoint] = []
        var latitude = 45.0
        for i in 0..<120 {
            latitude += (i == 60 ? metres : 8) / 111_320.0
            points.append(GPSTrackPoint(
                timestamp: start.addingTimeInterval(Double(i)),
                latitude: latitude, longitude: 6.0,
                altitude: 1000 + Double(i), speed: 8
            ))
        }
        return points
    }

    @Test("A 700 m hop in one second is a lost fix, not a glide")
    func implausibleHopIsFlagged() {
        let gaps = FlightTrackGradient.signalGaps(trackWithHop(metres: 700))
        // The hop lands on point 60, so the unflyable segment is 59 -> 60.
        #expect(gaps == [59], "expected exactly the hop to be flagged, got \(gaps.sorted())")
    }

    @Test("Ordinary flying speed is never mistaken for a lost fix")
    func normalFlightHasNoGaps() {
        // 25 m/s is 90 km/h — a fast dive, and still a real one.
        #expect(FlightTrackGradient.signalGaps(trackWithHop(metres: 25)).isEmpty)
    }

    @Test("No run draws across the gap")
    func noRunSpansTheGap() throws {
        let points = trackWithHop(metres: 700)
        let result = try #require(FlightTrackGradient.runs(for: points))

        // The two coordinates either side of the hop must never be adjacent
        // inside any run — that segment is the false straight bar.
        let before = points[59].latitude
        let after = points[60].latitude
        for run in result.runs {
            for (a, b) in zip(run.coordinates, run.coordinates.dropFirst()) {
                let spans = abs(a.latitude - before) < 1e-9 && abs(b.latitude - after) < 1e-9
                #expect(!spans, "a run still draws straight through the gap")
            }
        }
    }

    @Test("The track either side of the gap is still drawn")
    func bothSidesSurvive() throws {
        let result = try #require(FlightTrackGradient.runs(for: trackWithHop(metres: 700)))
        let drawn = result.runs.reduce(0) { $0 + $1.coordinates.count }
        #expect(drawn > 100, "the break swallowed the track: \(drawn) points drawn")
    }
}
