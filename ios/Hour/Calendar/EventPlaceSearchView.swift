import Contacts
import CoreLocation
import MapKit
import SwiftUI

/// A one-shot, foreground-only location request. The user's position is never
/// persisted in the library; only the place they explicitly select is saved.
private final class HourSearchLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var fix: CLLocation?
    @Published var message: String?
    @Published var busy = false
    private let manager = CLLocationManager()
    private var requested = false
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }
    func request() {
        message = nil; requested = true; busy = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: unavailable()
        @unknown default: unavailable()
        }
    }
    func cancel() { requested = false; busy = false; manager.stopUpdatingLocation() }
    private func unavailable() {
        requested = false; busy = false
        message = "現在地を利用できません。施設名や住所を入力して検索できます。"
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard requested else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: unavailable()
        default: break
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard requested else { return }
        requested = false; busy = false
        guard let point = locations.last, point.horizontalAccuracy >= 0,
              abs(point.timestamp.timeIntervalSinceNow) < 300 else { unavailable(); return }
        fix = point
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { if requested { unavailable() } }
}

struct EventPlaceSearchView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = HourSearchLocation()
    @State private var query: String
    @State private var request: Request?
    @State private var search: MKLocalSearch?
    @State private var matches: [Match] = []
    @State private var selected: Match?
    @State private var waitingForLocation = false
    @State private var status: Status = .idle
    let onSelect: (String, EventMapPlace) -> Void
    init(query: String, onSelect: @escaping (String, EventMapPlace) -> Void) {
        _query = State(initialValue: query); self.onSelect = onSelect
    }
    private struct Request: Equatable {
        let query: String
        var latitude: Double? = nil
        var longitude: Double? = nil
        let id = UUID()
    }
    private struct Match: Identifiable {
        let id = UUID()
        let name: String
        let location: EventMapPlace
        let distance: Double?
    }
    private enum Status: Equatable { case idle, searching, finished, failed }
    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSearch: Bool { !searchText.isEmpty && searchText.count <= 150 && status != .searching && !location.busy }
    var body: some View {
        NavigationStack {
            HourPage {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.muted)
                    TextField("施設名・住所", text: $query).submitLabel(.search)
                        .onSubmit { beginSearch() }.accessibilityIdentifier("eventPlaceSearchQuery")
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                        .buttonStyle(.plain).accessibilityLabel("検索語を消す")
                }
                HourRule()
                Button { beginSearch() } label: { Label("検索", systemImage: "magnifyingglass").frame(minHeight: 44) }
                    .disabled(!canSearch).accessibilityIdentifier("runEventPlaceSearch")
                Button {
                    waitingForLocation = true
                    selected = nil; matches = []; location.request()
                } label: { Label("現在地から探す", systemImage: "location").frame(minHeight: 44) }
                    .disabled(!canSearch).accessibilityIdentifier("searchNearMe")
                if location.busy { ProgressView("現在地を確認しています…") }
                if let message = location.message { Text(message).font(typography.font(.subheadline)).foregroundStyle(theme.muted) }
                HourRule()
                if status == .searching { ProgressView("検索中…") }
                if status == .finished && matches.isEmpty { Text("候補が見つかりませんでした。") }
                if status == .failed { Text("検索できませんでした。通信を確認して、もう一度検索してください。") }
                ForEach(matches) { match in
                    Button { selected = match } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "mappin.and.ellipse").frame(width: 22)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(match.name).font(typography.font(.headline)).foregroundStyle(theme.ink)
                                if !match.location.address.isEmpty, match.location.address != match.name {
                                    Text(match.location.address).font(typography.font(.caption)).foregroundStyle(theme.muted)
                                }
                            }
                            Spacer(minLength: 0)
                            if let distance = match.distance {
                                Text(distance < 1000 ? "\(Int(distance.rounded()))m" : String(format: "%.1fkm", distance / 1000))
                                    .font(typography.font(.caption)).foregroundStyle(theme.muted)
                            }
                            if selected?.id == match.id { Image(systemName: "checkmark").foregroundStyle(theme.green) }
                        }.padding(.vertical, 8).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected?.id == match.id ? [.isSelected] : [])
                    HourRule()
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !matches.isEmpty {
                    Button("この場所にする") {
                        guard let selected else { return }
                        onSelect(selected.name, selected.location); dismiss()
                    }.buttonStyle(HourPrimaryButton()).disabled(selected == nil)
                        .padding(20).background(theme.paper).accessibilityIdentifier("confirmEventPlace")
                }
            }
            .navigationTitle("場所を探す").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
            .onChange(of: query) { _, _ in
                location.cancel(); waitingForLocation = false
                search?.cancel(); request = nil; matches = []; selected = nil; status = .idle
            }
            .onReceive(location.$fix) { point in
                guard waitingForLocation, let point else { return }
                waitingForLocation = false; beginSearch(near: point)
            }
            .onDisappear { waitingForLocation = false; location.cancel(); search?.cancel() }
            .task(id: request?.id) { if let request { await findPlaces(for: request) } }
        }.hourAppearance()
    }
    private func beginSearch(near point: CLLocation? = nil) {
        guard !searchText.isEmpty, searchText.count <= 150, status != .searching else { return }
        if point == nil { waitingForLocation = false; location.cancel() }
        matches = []; selected = nil; status = .searching
        request = Request(query: searchText, latitude: point?.coordinate.latitude, longitude: point?.coordinate.longitude)
    }
    @MainActor private func findPlaces(for request: Request) async {
        let parameters = MKLocalSearch.Request()
        parameters.naturalLanguageQuery = request.query
        parameters.resultTypes = [.address, .pointOfInterest]
        let origin: CLLocation?
        if let latitude = request.latitude, let longitude = request.longitude {
            origin = CLLocation(latitude: latitude, longitude: longitude)
            parameters.region = MKCoordinateRegion(center: origin!.coordinate, latitudinalMeters: 10000, longitudinalMeters: 10000)
        } else { origin = nil }
        let lookup = MKLocalSearch(request: parameters)
        search = lookup
        defer { if self.request == request { search = nil } }
        do {
            let response = try await lookup.start()
            guard !Task.isCancelled, self.request == request else { return }
            var results = response.mapItems.compactMap { item -> Match? in
                let address = item.placemark.postalAddress.map {
                    CNPostalAddressFormatter.string(from: $0, style: .mailingAddress)
                        .split(whereSeparator: \.isNewline).joined(separator: " ")
                } ?? ""
                let coordinate = item.placemark.coordinate
                let place = EventMapPlace(address: address, latitude: coordinate.latitude, longitude: coordinate.longitude)
                let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? address
                guard !name.isEmpty, name.count <= 150, place.isValid else { return nil }
                return Match(name: name, location: place, distance: origin.map {
                    $0.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
                })
            }
            if origin != nil { results.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) } }
            matches = Array(results.prefix(20)); status = .finished
        } catch { if !Task.isCancelled, self.request == request { status = .failed } }
    }
}
