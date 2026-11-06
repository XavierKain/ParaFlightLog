//
//  DemoData.swift
//  ParaFlightLog
//
//  Fictional logbook for screenshots. Never ships data, only the ability to
//  create it, and only when a launch argument asks.
//
//  Target: iOS only
//

import Foundation
import SwiftData

/// A plausible logbook, invented.
///
/// App Store and press screenshots need a logbook that looks lived-in. The
/// obvious source — the developer's own flights — is the wrong one: those
/// screenshots are published, and a flight carries a GPS track, a date and a
/// named site. Publishing them says where someone flies and when. So the
/// screenshots are built from invented flights at sites that are already
/// public landmarks.
///
/// Two guards keep this out of a real logbook: it runs only when the launch
/// argument is present (never on a TestFlight or App Store build, which have
/// no way to pass one), and it refuses to run against a store that already
/// holds anything.
enum DemoData {

    /// Set by the screenshot UI test via `XCUIApplication.launchArguments`.
    static let launchArgument = "-SoarXDemoData"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// Fills an empty store with a season's worth of flying.
    ///
    /// Returns without touching anything if a single wing or flight already
    /// exists — a seeder that merges into a real logbook is a seeder that
    /// corrupts one.
    @MainActor
    static func seed(into context: ModelContext) {
        let existingWings = (try? context.fetch(FetchDescriptor<Wing>())) ?? []
        let existingFlights = (try? context.fetch(FetchDescriptor<Flight>())) ?? []
        guard existingWings.isEmpty, existingFlights.isEmpty else {
            logInfo("Demo seed skipped: store is not empty", category: .general)
            return
        }

        let calendar = Calendar.current
        // Anchored to "now" so the logbook never looks abandoned, whenever the
        // screenshots are taken.
        let today = calendar.startOfDay(for: Date())
        func day(_ ago: Int, hour: Int, minute: Int = 0) -> Date {
            let base = calendar.date(byAdding: .day, value: -ago, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
        }

        // MARK: Wings

        let moustache = Wing(name: "Moustache M2", brand: "Flare", size: "19", type: FlightType.soaring.rawValue)
        moustache.color = "Lagon"
        moustache.purchaseDate = day(480, hour: 12)
        moustache.previousHours = 12.5
        moustache.displayOrder = 0

        let line = Wing(name: "Line²", brand: "Flare", size: "13", type: FlightType.speedflying.rawValue)
        line.color = "Graphite"
        line.purchaseDate = day(95, hour: 12)
        line.displayOrder = 1

        let zero = Wing(name: "Zero 3", brand: "Ozone", size: "15", type: FlightType.speedflying.rawValue)
        zero.color = "Corail"
        zero.purchaseDate = day(210, hour: 12)
        zero.purchasedUsed = true
        zero.previousHours = 31.0
        zero.displayOrder = 2

        for wing in [moustache, line, zero] { context.insert(wing) }

        // MARK: Spots
        //
        // Public, well-known French sites — a portfolio screenshot should look
        // like a real logbook without pointing at anybody's home hill.

        let doussard = Spot(name: "Doussard", city: "Annecy", latitude: 45.7869, longitude: 6.2203)
        doussard.windDirections = ["N", "NE"]
        doussard.spotType = FlightType.thermal.rawValue

        let saintHilaire = Spot(name: "Saint-Hilaire-du-Touvet", city: "Grenoble", latitude: 45.3061, longitude: 5.8872)
        saintHilaire.windDirections = ["W", "NW"]
        saintHilaire.spotType = FlightType.thermal.rawValue

        let pyla = Spot(name: "Dune du Pilat", city: "La Teste-de-Buch", latitude: 44.5889, longitude: -1.2131)
        pyla.windDirections = ["W", "SW"]
        pyla.spotType = FlightType.soaring.rawValue

        for spot in [doussard, saintHilaire, pyla] { context.insert(spot) }

        // MARK: Flights

        let entries: [DemoFlight] = [
            DemoFlight(spot: doussard, wing: moustache, type: .thermal,
                       start: day(2, hour: 14, minute: 10), minutes: 78,
                       takeoff: 1150, top: 2340, landing: 450, km: 24.8, topSpeed: 13.4,
                       wind: 14, gusts: 22, from: 20, temp: 19,
                       note: "Première vraie journée de l'été. Plafond à 2300, un peu de vent de vallée en fin de session."),

            DemoFlight(spot: saintHilaire, wing: moustache, type: .thermal,
                       start: day(6, hour: 12, minute: 40), minutes: 52,
                       takeoff: 1000, top: 1760, landing: 290, km: 11.2, topSpeed: 11.8,
                       wind: 9, gusts: 15, from: 290, temp: 22,
                       note: "Thermiques étroits et hachés. Belle vue sur la Chartreuse."),

            DemoFlight(spot: pyla, wing: moustache, type: .soaring,
                       start: day(11, hour: 17, minute: 25), minutes: 41,
                       takeoff: 105, top: 165, landing: 8, km: 9.4, topSpeed: 10.2,
                       wind: 21, gusts: 27, from: 265, temp: 24,
                       note: "Soaring de dune au couchant, régulier du début à la fin."),

            DemoFlight(spot: pyla, wing: line, type: .speedflying,
                       start: day(13, hour: 9, minute: 15), minutes: 9,
                       takeoff: 102, top: 110, landing: 6, km: 2.1, topSpeed: 17.6,
                       wind: 12, gusts: 16, from: 250, temp: 17,
                       note: nil),

            DemoFlight(spot: doussard, wing: zero, type: .speedflying,
                       start: day(19, hour: 8, minute: 30), minutes: 7,
                       takeoff: 1420, top: 1425, landing: 460, km: 3.6, topSpeed: 21.3,
                       wind: 6, gusts: 9, from: 15, temp: 11,
                       note: "Descente matinale, air lisse."),

            DemoFlight(spot: saintHilaire, wing: moustache, type: .thermal,
                       start: day(24, hour: 13, minute: 5), minutes: 96,
                       takeoff: 1000, top: 2510, landing: 290, km: 38.7, topSpeed: 14.1,
                       wind: 11, gusts: 19, from: 300, temp: 25,
                       note: "Le plus long de la saison. Transition jusqu'au Granier et retour."),

            DemoFlight(spot: doussard, wing: moustache, type: .soaring,
                       start: day(31, hour: 16, minute: 50), minutes: 34,
                       takeoff: 1150, top: 1290, landing: 450, km: 7.9, topSpeed: 9.6,
                       wind: 16, gusts: 20, from: 25, temp: 18,
                       note: nil),

            DemoFlight(spot: pyla, wing: line, type: .speedflying,
                       start: day(44, hour: 10, minute: 0), minutes: 11,
                       takeoff: 108, top: 112, landing: 5, km: 2.8, topSpeed: 18.9,
                       wind: 14, gusts: 18, from: 270, temp: 15,
                       note: nil)
        ]

        for entry in entries { context.insert(entry.makeFlight()) }

        do {
            try context.save()
            logInfo("Demo seed: \(entries.count) flights, 3 wings, 3 spots", category: .general)
        } catch {
            logError("Demo seed failed to save: \(error.localizedDescription)", category: .general)
        }
    }
}

// MARK: - One invented flight

/// The shape of a demo flight, kept separate so the table above reads as data
/// rather than as eight blocks of property assignment.
private struct DemoFlight {
    let spot: Spot
    let wing: Wing
    let type: FlightType
    let start: Date
    let minutes: Int
    let takeoff: Double
    let top: Double
    let landing: Double
    /// Distance over the ground, in kilometres — converted to the metres the
    /// model stores.
    let km: Double
    /// Ground speed peak, in m/s.
    let topSpeed: Double
    let wind: Double
    let gusts: Double
    /// Degrees the wind blows FROM.
    let from: Double
    let temp: Double
    let note: String?

    func makeFlight() -> Flight {
        let flight = Flight(
            startDate: start,
            endDate: start.addingTimeInterval(Double(minutes) * 60),
            durationSeconds: minutes * 60
        )
        flight.wing = wing
        flight.spot = spot
        flight.spotName = spot.name
        flight.latitude = spot.latitude
        flight.longitude = spot.longitude
        flight.flightTypeEnum = type
        flight.notes = note
        flight.createdAt = flight.endDate

        flight.startAltitude = takeoff
        flight.maxAltitude = top
        flight.endAltitude = landing
        flight.totalDistance = km * 1000
        flight.maxSpeed = topSpeed

        flight.takeoffWindSpeed = wind
        flight.takeoffWindGusts = gusts
        flight.takeoffWindDirection = from
        flight.takeoffTemperature = temp

        flight.setGPSTrack(track())
        return flight
    }

    /// A track that holds up on the detail map: a drift downwind with a few
    /// turns worked into it, climbing to the flight's own ceiling and landing
    /// at its own altitude. Deterministic — the same flight draws the same
    /// shape on every screenshot run.
    private func track() -> [GPSTrackPoint] {
        guard let originLat = spot.latitude, let originLon = spot.longitude else { return [] }

        let sampleCount = max(24, min(minutes * 4, 400))
        // Heading the wing travels: downwind of the reported wind direction.
        let course = (from + 180).truncatingRemainder(dividingBy: 360) * .pi / 180
        let metresPerDegreeLat = 111_320.0
        let metresPerDegreeLon = metresPerDegreeLat * cos(originLat * .pi / 180)
        let reach = km * 1000 / 2.2   // the path wanders, so it covers less ground than it flies

        return (0..<sampleCount).map { index in
            let t = Double(index) / Double(sampleCount - 1)

            // Along-track progress, plus a lateral weave that reads as turns.
            let along = reach * t
            let across = reach * 0.16 * sin(t * .pi * 5)
            let east = along * sin(course) + across * cos(course)
            let north = along * cos(course) - across * sin(course)

            // Climb to the ceiling in the first third, then glide down.
            let altitude: Double
            if t < 0.34 {
                altitude = takeoff + (top - takeoff) * (t / 0.34)
            } else {
                altitude = top + (landing - top) * ((t - 0.34) / 0.66)
            }

            return GPSTrackPoint(
                timestamp: start.addingTimeInterval(Double(minutes) * 60 * t),
                latitude: originLat + north / metresPerDegreeLat,
                longitude: originLon + east / metresPerDegreeLon,
                altitude: altitude,
                speed: topSpeed * (0.55 + 0.45 * abs(sin(t * .pi * 3)))
            )
        }
    }
}

// MARK: - Real-logbook import for screenshots

/// Loads a `.paraflightlog` backup sitting in the app's Documents directory.
///
/// The invented logbook above is the right source for anything published.
/// This is the other case: screenshots the owner of the data asked for, built
/// from their own backup rather than from a fiction. Rather than teach the
/// screenshot run to reach outside the sandbox, the capture script copies a
/// bundle into the container first and this picks up whatever it finds.
///
/// Guarded exactly like `DemoData`: it runs only when the launch argument is
/// present, which no installable build can pass.
enum ScreenshotBackupImport {

    static let launchArgument = "-SoarXImportBackup"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// Replaces the store's contents with the first backup found in Documents.
    ///
    /// `.replace` rather than `.merge`: a screenshot run wants the backup's
    /// logbook exactly, not the backup layered over whatever the simulator
    /// happened to be holding.
    @MainActor
    static func run(dataController: DataController) {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        guard let root = documents.first else {
            logError("Screenshot import: no Documents directory", category: .general)
            return
        }

        let candidates = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil
        )) ?? []

        guard let bundle = candidates.first(where: { $0.pathExtension == "paraflightlog" }) else {
            logError("Screenshot import: no .paraflightlog bundle in Documents", category: .general)
            return
        }

        logInfo("Screenshot import: restoring \(bundle.lastPathComponent)", category: .general)
        BackupManager.importBackup(from: bundle, dataController: dataController, mode: .replace) { result in
            switch result {
            case .success(let summary):
                logInfo("Screenshot import: \(summary.flightsImported) flights, \(summary.wingsImported) wings, \(summary.spotsImported) spots", category: .general)
            case .failure(let error):
                logError("Screenshot import failed: \(error.localizedDescription)", category: .general)
            }
        }
    }
}
