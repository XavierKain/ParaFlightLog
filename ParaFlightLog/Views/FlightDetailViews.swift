//
//  FlightDetailViews.swift
//  ParaFlightLog
//
//  Flight detail sheet + GPX/IGC share + detail stat cards.
//  Split from FlightsViews.swift (Lot C).
//  Target: iOS only
//

import SwiftUI
import SwiftData
import MapKit
import UIKit

// MARK: - FlightDetailView (flight detail)

struct FlightDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let flight: Flight

    @State private var showingEditSheet = false
    @State private var showingTrimSheet = false
    @State private var showingReplay = false
    @State private var exportedFile: ExportedTrackFile?
    @State private var exportErrorMessage: String?

    private enum TrackExportFormat {
        case gpx, igc
    }

    // Region showing the whole GPS track
    private var mapRegion: MKCoordinateRegion {
        // Frame what is actually drawn, not every recorded fix. A single
        // stray position from a lost signal is dropped from the runs, and
        // framing to it squeezed the real flight into a corner of the map.
        let drawn = trackGradient?.runs.flatMap(\.coordinates)
        if let drawn, drawn.count >= 2 {
            return Self.region(enclosing: drawn)
        }
        if let track = flight.gpsTrack, !track.isEmpty {
            let lats = track.map { $0.latitude }
            let lons = track.map { $0.longitude }
            let minLat = lats.min() ?? 0
            let maxLat = lats.max() ?? 0
            let minLon = lons.min() ?? 0
            let maxLon = lons.max() ?? 0

            let centerLat = (minLat + maxLat) / 2
            let centerLon = (minLon + maxLon) / 2
            let spanLat = max(0.01, (maxLat - minLat) * 1.3)
            let spanLon = max(0.01, (maxLon - minLon) * 1.3)

            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon),
                span: MKCoordinateSpan(latitudeDelta: spanLat, longitudeDelta: spanLon)
            )
        } else if let lat = flight.latitude, let lon = flight.longitude {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
            )
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 45.9, longitude: 6.1),
            span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0)
        )
    }

    /// A region holding every coordinate, with a margin so the track does not
    /// touch the map's edge.
    private static func region(enclosing coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        let lats = coordinates.map(\.latitude)
        let lons = coordinates.map(\.longitude)
        let minLat = lats.min() ?? 0, maxLat = lats.max() ?? 0
        let minLon = lons.min() ?? 0, maxLon = lons.max() ?? 0
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2,
                                           longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(latitudeDelta: max(0.01, (maxLat - minLat) * 1.3),
                                   longitudeDelta: max(0.01, (maxLon - minLon) * 1.3))
        )
    }

    /// The track's coloured runs, built once per flight.
    ///
    /// Colouring moved from ground speed to vertical speed here: see
    /// `FlightTrackGradient`, which explains why speed was close to the wrong
    /// variable for a wing.
    private var trackGradient: (runs: [TrackRun], kind: TrackTintKind)? {
        guard let track = flight.gpsTrack, track.count >= 2 else { return nil }
        return FlightTrackGradient.runs(for: track)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Map with the GPS track, or a simple marker
                    if flight.gpsTrack != nil || (flight.latitude != nil && flight.longitude != nil) {
                        Map(initialPosition: .region(mapRegion)) {
                            // Show the GPS track when available, coloured by
                            // ground speed (green → yellow → red). Falls back
                            // to a single blue line when no speeds were logged.
                            if let track = flight.gpsTrack, track.count >= 2 {
                                // Casing for every run first, then the
                                // colours: drawn run by run, a later run's
                                // casing would cover the colour of the one
                                // before it at each join. Per run rather than
                                // one polyline over the whole track, so a
                                // break at a GPS gap stays a break.
                                if let gradient = trackGradient {
                                    ForEach(gradient.runs) { run in
                                        MapPolyline(coordinates: run.coordinates)
                                            .stroke(TrackTintPalette.casingColor,
                                                    style: StrokeStyle(
                                                        lineWidth: TrackTintPalette.lineWidth + TrackTintPalette.casingWidth * 2,
                                                        lineCap: .round, lineJoin: .round))
                                    }
                                    ForEach(gradient.runs) { run in
                                        MapPolyline(coordinates: run.coordinates)
                                            .stroke(TrackTintPalette.color(run.tint, kind: gradient.kind),
                                                    style: StrokeStyle(lineWidth: TrackTintPalette.lineWidth,
                                                                       lineCap: .round, lineJoin: .round))
                                    }
                                } else {
                                    let coordinates = track.map {
                                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                                    }
                                    MapPolyline(coordinates: coordinates)
                                        .stroke(TrackTintPalette.casingColor,
                                                style: StrokeStyle(
                                                    lineWidth: TrackTintPalette.lineWidth + TrackTintPalette.casingWidth * 2,
                                                    lineCap: .round, lineJoin: .round))
                                    MapPolyline(coordinates: coordinates)
                                        .stroke(.blue, style: StrokeStyle(lineWidth: TrackTintPalette.lineWidth,
                                                                          lineCap: .round, lineJoin: .round))
                                }

                                // Takeoff marker (green)
                                if let first = track.first {
                                    Marker("Takeoff", systemImage: "flag.fill", coordinate:
                                        CLLocationCoordinate2D(latitude: first.latitude, longitude: first.longitude))
                                        .tint(.green)
                                }

                                // Landing marker (red)
                                if let last = track.last {
                                    Marker("Landing", systemImage: "flag.checkered", coordinate:
                                        CLLocationCoordinate2D(latitude: last.latitude, longitude: last.longitude))
                                        .tint(.red)
                                }
                            } else if let lat = flight.latitude, let lon = flight.longitude {
                                Marker(flight.spotName ?? "Flight", coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
                                    .tint(.blue)
                            }
                        }
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal)

                        // GPS track info + replay
                        if let track = flight.gpsTrack, !track.isEmpty {
                            HStack {
                                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                                    .foregroundStyle(.blue)
                                Text("\(track.count) GPS points recorded")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal)

                            // Without this the colours are decoration: a red
                            // stretch could as easily mean fast as climbing.
                            if let gradient = trackGradient {
                                TrackGradientLegend(kind: gradient.kind)
                                    .padding(.horizontal)
                            }

                            if track.count >= 2 {
                                Button {
                                    showingReplay = true
                                } label: {
                                    Label("Replay Flight", systemImage: "play.circle.fill")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.borderedProminent)
                                .padding(.horizontal)
                            }
                        }
                    }

                    // Main info
                    VStack(spacing: 16) {
                        // Duration, large
                        VStack(spacing: 4) {
                            Text("Flight duration")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(flight.durationFormatted)
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .foregroundStyle(.blue)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.blue.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                        // Flight statistics (right below the duration)
                        if flight.startAltitude != nil || flight.maxAltitude != nil || flight.endAltitude != nil ||
                           flight.totalDistance != nil || flight.maxSpeed != nil || flight.maxGForce != nil {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Flight statistics")
                                    .font(.headline)

                                VStack(spacing: 8) {
                                    // Altitudes
                                    if flight.startAltitude != nil || flight.maxAltitude != nil || flight.endAltitude != nil {
                                        HStack(spacing: 8) {
                                            if let alt = flight.startAltitude {
                                                DetailStatCard(title: "Takeoff alt.", value: "\(Int(alt)) m", color: .orange, icon: "arrow.up.circle")
                                            }
                                            if let alt = flight.maxAltitude {
                                                DetailStatCard(title: "Max alt.", value: "\(Int(alt)) m", color: .red, icon: "arrow.up")
                                            }
                                            if let alt = flight.endAltitude {
                                                DetailStatCard(title: "Landing alt.", value: "\(Int(alt)) m", color: .orange, icon: "arrow.down.circle")
                                            }
                                        }
                                    }

                                    // Distance and speed
                                    HStack(spacing: 8) {
                                        if let distance = flight.totalDistance {
                                            DetailStatCard(
                                                title: "Distance",
                                                value: formatDistanceText(distance),
                                                color: .cyan,
                                                icon: "point.topleft.down.to.point.bottomright.curvepath"
                                            )
                                        }
                                        if let speed = flight.maxSpeed {
                                            DetailStatCard(
                                                title: "Max speed",
                                                value: "\(Int(speed * 3.6)) km/h",
                                                color: .purple,
                                                icon: "speedometer"
                                            )
                                        }
                                        if let gForce = flight.maxGForce {
                                            DetailStatCard(
                                                title: "Max G-Force",
                                                value: String(format: "%.1f G", gForce),
                                                color: .green,
                                                icon: "waveform.path.ecg"
                                            )
                                        }
                                    }
                                }
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // Date and time
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("Start", systemImage: "play.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(flight.startDate, format: .dateTime.weekday(.abbreviated).day().month().year())
                                    .font(.subheadline)
                                Text(flight.startDate, format: .dateTime.hour().minute())
                                    .font(.headline)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Label("End", systemImage: "stop.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(flight.endDate, format: .dateTime.weekday(.abbreviated).day().month().year())
                                    .font(.subheadline)
                                Text(flight.endDate, format: .dateTime.hour().minute())
                                    .font(.headline)
                            }
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.horizontal)

                    // Wing, flight type and spot
                    VStack(spacing: 12) {
                        if let wing = flight.wing {
                            HStack(spacing: 12) {
                                CachedImage(
                                    data: wing.photoData,
                                    key: wing.id.uuidString,
                                    size: CGSize(width: 50, height: 50)
                                ) {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.blue.opacity(0.2))
                                        .overlay {
                                            Image(systemName: "wind")
                                                .foregroundStyle(.blue)
                                        }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Wing")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(wing.name)
                                        .font(.headline)
                                    if let size = wing.size {
                                        Text("\(size) m²")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if let type = flight.flightTypeEnum {
                            HStack {
                                Image(systemName: type.symbolName)
                                    .foregroundStyle(.indigo)
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Flight type")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(type.rawValue)
                                        .font(.headline)
                                }
                                Spacer()
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if let spotName = flight.spotName {
                            HStack {
                                Image(systemName: "location.fill")
                                    .foregroundStyle(.blue)
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Spot")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(spotName)
                                        .font(.headline)
                                }
                                Spacer()
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // Weather snapshot at takeoff (best-effort, may be absent)
                        if hasTakeoffWeather {
                            takeoffConditionsCard
                        }

                        // What pilots said about the air around this flight.
                        FlightConditionReportsCard(flight: flight)
                    }
                    .padding(.horizontal)

                    // Notes
                    if let notes = flight.notes, !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes")
                                .font(.headline)
                            Text(notes)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal)
                    }

                    Spacer(minLength: 40)
                }
            }
            .navigationTitle("Flight Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if flight.gpsTrack?.isEmpty == false {
                        Menu {
                            Button {
                                export(.gpx)
                            } label: {
                                Label("GPX", systemImage: "map")
                            }
                            Button {
                                export(.igc)
                            } label: {
                                Label("IGC", systemImage: "doc.text")
                            }
                            Divider()
                            Button {
                                showingTrimSheet = true
                            } label: {
                                Label("Trim flight…", systemImage: "scissors")
                            }
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                }
            }
            .sheet(isPresented: $showingEditSheet) {
                EditFlightView(flight: flight)
            }
            .sheet(isPresented: $showingTrimSheet) {
                TrimFlightView(flight: flight)
            }
            .fullScreenCover(isPresented: $showingReplay) {
                ReplayLauncherView(points: flight.gpsTrack ?? [])
            }
            .sheet(item: $exportedFile) { file in
                TrackShareSheet(url: file.url)
                    .presentationDetents([.medium, .large])
            }
            .alert("Export Failed", isPresented: Binding(
                get: { exportErrorMessage != nil },
                set: { if !$0 { exportErrorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportErrorMessage ?? "Unknown error.")
            }
        }
    }

    // MARK: - Conditions at takeoff

    private var hasTakeoffWeather: Bool {
        flight.takeoffWindSpeed != nil || flight.takeoffWindGusts != nil ||
        flight.takeoffWindDirection != nil || flight.takeoffTemperature != nil
    }

    /// Compact "Conditions at takeoff" card: wind speed + gusts + direction
    /// arrow/compass + temperature (whatever the snapshot managed to record).
    private var takeoffConditionsCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "wind")
                .foregroundStyle(.teal)
                .font(.title2)

            VStack(alignment: .leading, spacing: 2) {
                Text("Conditions at takeoff")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    if let speed = flight.takeoffWindSpeed {
                        Text("\(Int(speed.rounded())) km/h")
                            .font(.headline)
                    }
                    if let gusts = flight.takeoffWindGusts {
                        Text("gusts \(Int(gusts.rounded()))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let direction = flight.takeoffWindDirection {
                        HStack(spacing: 3) {
                            // Wind comes FROM `direction`; arrow shows the flow.
                            Image(systemName: "location.north.fill")
                                .font(.caption)
                                .foregroundStyle(.teal)
                                .rotationEffect(.degrees(direction + 180))
                            Text(WeatherService.degreesToCompass(direction))
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
            }

            Spacer()

            if let temperature = flight.takeoffTemperature {
                Text("\(Int(temperature.rounded()))°C")
                    .font(.title3.weight(.medium))
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func export(_ format: TrackExportFormat) {
        do {
            let url: URL
            switch format {
            case .gpx:
                url = try TrackExporter.gpxFile(for: flight)
            case .igc:
                url = try TrackExporter.igcFile(for: flight)
            }
            exportedFile = ExportedTrackFile(url: url)
        } catch {
            logError("Track export failed: \(error.localizedDescription)", category: .flight)
            exportErrorMessage = error.localizedDescription
        }
    }
}

// MARK: - FlightConditionReportsCard

/// Condition reports filed at this flight's spot, around the time it was
/// flown — the pilot's own and the other pilots' alike.
///
/// Reads the LOCAL archive, never the server: `spot_reports` rows are dropped
/// 3 hours after they are filed, so by the time anyone opens a flight card
/// there is nothing left to fetch. `ArchivedSpotReport` is the copy taken
/// while they were still readable.
///
/// Renders nothing when no report matches — most flights have none, and an
/// empty "no reports" box on every card is noise.
struct FlightConditionReportsCard: View {
    @Environment(DataController.self) private var dataController
    let flight: Flight

    @State private var reports: [ArchivedSpotReport] = []

    var body: some View {
        Group {
            if !reports.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "bubble.left.and.text.bubble.right.fill")
                            .foregroundStyle(.teal)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pilot reports")
                                .font(.headline)
                            Text("^[\(reports.count) report](inflect: true) at this spot around this flight")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    ForEach(reports) { report in
                        Divider()
                        ArchivedReportRow(report: report)
                    }
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        // Reports can be archived asynchronously just after a flight is saved,
        // so this reads on appearance rather than once at init.
        .task(id: flight.id) {
            reports = dataController.conditionReports(for: flight)
        }
    }
}

/// One archived report. Shows the clock time rather than "3 weeks ago": on a
/// flight card what matters is where the report sits inside the session.
private struct ArchivedReportRow: View {
    let report: ArchivedSpotReport
    @AppStorage(WindUnit.storageKey) private var windUnit: WindUnit = .kmh

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(report.statusEnum?.emoji ?? "🪂")
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(report.isMine ? String(localized: "You") : report.pilotName)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if let status = report.statusEnum {
                        Text(status.label)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(status.color)
                            .background(status.color.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }

                if let condition = conditionText {
                    Text(condition)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let note = report.note, !note.isEmpty {
                    Text("“\(note)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(report.createdAt, format: .dateTime.hour().minute())
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
    }
}

private extension ArchivedReportRow {
    /// "SW · moderate 11–18 kt" from whichever wind fields the report carries.
    var conditionText: String? {
        var parts: [String] = []
        if let direction = report.windDirectionDeg {
            parts.append(WeatherService.degreesToCompass(direction))
        }
        if let force = report.windForceEnum {
            parts.append("\(force.label.lowercased()) \(force.rangeHint(in: windUnit))")
        }
        if let wingSize = report.wingSize, !wingSize.isEmpty {
            parts.append(wingSize)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - ExportedTrackFile + TrackShareSheet

/// Identifiable wrapper so the share sheet can be driven by .sheet(item:)
struct ExportedTrackFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// UIActivityViewController wrapper for sharing an exported track file
/// (named to avoid clashing with the backup ShareSheet in SettingsViews)
struct TrackShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - DetailStatCard (stat card for the detail view)

struct DetailStatCard: View {
    let title: LocalizedStringKey
    let value: String
    let color: Color
    let icon: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

