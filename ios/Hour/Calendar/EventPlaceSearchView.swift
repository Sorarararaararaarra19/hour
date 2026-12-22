import Contacts
import MapKit
import SwiftUI

struct EventPlaceSearchView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @State private var request: Request?
    @State private var search: MKLocalSearch?
    @State private var matches: [Match] = []
    @State private var status: Status = .idle
    let onSelect: (String, EventMapPlace) -> Void

    init(query: String, onSelect: @escaping (String, EventMapPlace) -> Void) {
        _query = State(initialValue: query)
        self.onSelect = onSelect
    }

    private struct Request: Equatable {
        let query: String
        let id = UUID()
    }
    private struct Match: Identifiable {
        let id = UUID()
        let name: String
        let location: EventMapPlace
    }
    private enum Status: Equatable { case idle, searching, finished, failed }

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("施設名・住所", text: $query)
                        .submitLabel(.search).onSubmit(beginSearch)
                        .accessibilityIdentifier("eventPlaceSearchQuery")
                    Button("検索", action: beginSearch)
                        .disabled(searchText.isEmpty || searchText.count > 150 || status == .searching)
                        .accessibilityIdentifier("runEventPlaceSearch")
                }.listRowBackground(theme.white)
                Section {
                    if status == .searching { ProgressView("検索中…") }
                    if status == .finished && matches.isEmpty { Text("候補が見つかりませんでした。") }
                    if status == .failed { Text("検索できませんでした。通信を確認して、もう一度検索してください。") }
                    ForEach(matches) { match in
                        Button {
                            onSelect(match.name, match.location)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(match.name).foregroundStyle(theme.ink)
                                if !match.location.address.isEmpty, match.location.address != match.name {
                                    Text(match.location.address).font(.caption).foregroundStyle(theme.muted)
                                }
                            }
                        }
                    }
                }.listRowBackground(theme.white)
            }
            .scrollContentBackground(.hidden).background(theme.paper)
            .navigationTitle("場所を検索").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
            }
            .onChange(of: query) { _, _ in
                search?.cancel()
                request = nil
                matches = []
                status = .idle
            }
            .onDisappear { search?.cancel() }
            .task(id: request?.id) {
                if let request { await findPlaces(for: request) }
            }
        }
    }

    private func beginSearch() {
        guard !searchText.isEmpty, searchText.count <= 150, status != .searching else { return }
        matches = []
        status = .searching
        request = Request(query: searchText)
    }

    @MainActor
    private func findPlaces(for request: Request) async {
        let parameters = MKLocalSearch.Request()
        parameters.naturalLanguageQuery = request.query
        parameters.resultTypes = [.address, .pointOfInterest]
        let lookup = MKLocalSearch(request: parameters)
        search = lookup
        defer { if self.request == request { search = nil } }
        do {
            let response = try await lookup.start()
            guard !Task.isCancelled, self.request == request else { return }
            matches = Array(response.mapItems.compactMap { item -> Match? in
                let address = item.placemark.postalAddress.map {
                    CNPostalAddressFormatter.string(from: $0, style: .mailingAddress)
                        .split(whereSeparator: \.isNewline).joined(separator: " ")
                } ?? ""
                let coordinate = item.placemark.coordinate
                let location = EventMapPlace(address: address, latitude: coordinate.latitude, longitude: coordinate.longitude)
                let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? address
                guard !name.isEmpty, name.count <= 150, location.isValid else { return nil }
                return Match(name: name, location: location)
            }.prefix(8))
            status = .finished
        } catch {
            if !Task.isCancelled, self.request == request { status = .failed }
        }
    }
}
