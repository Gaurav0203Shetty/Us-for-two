import SwiftUI
import AppIntents
import CoreLocation

// MARK: VBB as a second live source for Berlin and Potsdam (Transitous often lacks live bus data there)

enum VBB {
    struct Dep: Decodable {
        let when: Date?
        let plannedWhen: Date?
        let platform: String?
        let direction: String?
        let cancelled: Bool?
        let line: Line?
        let remarks: [Remark]?
        struct Line: Decodable { let name: String? }
        struct Remark: Decodable { let type: String?; let text: String?; let summary: String? }
    }

    /// Transitous stop ids embed the VBB id: "de-VBB_de:11000:900100003::4" → "900100003".
    static func id(from stopId: String?) -> String? {
        stopId.flatMap { $0.range(of: #"900\d{6}"#, options: .regularExpression).map { String(stopId![$0]) } }
    }

    static func departures(_ id: String, minutes: Int = 90) async throws -> [Dep] {
        struct R: Decodable { let departures: [Dep] }
        var req = URLRequest(url: URL(string: "https://v6.vbb.transport.rest/stops/\(id)/departures?duration=\(minutes)&results=200&language=en&remarks=true")!,
                             timeoutInterval: 10)
        req.setValue("us-app/1.0 (private, non-commercial)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(R.self, from: data).departures
    }

    /// Fill in live time, platform and cancellation for departures Transitous has only as scheduled.
    static func merge(_ deps: [Transit.Departure], with vbb: [Dep]) -> [Transit.Departure] {
        deps.map { d in
            guard !d.isLive, let planned = d.place.scheduledDeparture,
                  let v = vbb.first(where: { $0.line?.name == d.line && abs(($0.plannedWhen ?? .distantPast).timeIntervalSince(planned)) < 60 })
            else { return d }
            var out = d
            if let when = v.when { out.place.departure = when; out.place.departureTimestampReason = "PREDICTED"; out.realTime = true }
            if out.place.track == nil { out.place.track = v.platform }
            if v.cancelled == true { out.place.cancelled = true }
            return out
        }
    }

    /// Live data for a stop if it's a VBB stop; otherwise the departures unchanged.
    static func enrich(_ deps: [Transit.Departure], stopId: String?) async -> [Transit.Departure] {
        guard let id = id(from: stopId), let vbb = try? await departures(id) else { return deps }
        return merge(deps, with: vbb)
    }
}

// MARK: Disruption feed: warnings on the lines at their stops

struct DisruptionsScreen: View {
    @State private var items: [(line: String, text: String)] = []
    @State private var loading = true

    var body: some View {
        List {
            if loading { ProgressView().frame(maxWidth: .infinity) }
            else if items.isEmpty { Text("No disruptions at your stops right now.").foregroundColor(.usInk2) }
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    LineBadge(line: items[i].line, mode: nil)
                    Text(items[i].text).font(.subheadline)
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
        .navigationTitle("Disruptions")
        .task { await load() }
        .refreshable { await load() }
    }

    /// Saved places, recent places and the nearest stops; VBB warnings in English, deduplicated.
    private func load() async {
        loading = true
        var ids = (Places.saved.values.map(\.stopId) + Places.recent.map(\.stopId)).compactMap { VBB.id(from: $0) }
        if let here = LocationPermission.shared.location?.coordinate, let near = try? await Transit.nearby(here) {
            ids += near.prefix(3).compactMap { VBB.id(from: $0.stopId) }
        }
        var seen = Set<String>(), out: [(String, String)] = []
        for id in Array(Set(ids)).prefix(8) {
            for d in (try? await VBB.departures(id, minutes: 120)) ?? [] {
                for r in d.remarks ?? [] where r.type == "warning" {
                    let text = [r.summary, r.text].compactMap { $0 }.joined(separator: ": ")
                    if !text.isEmpty, seen.insert(text).inserted { out.append((d.line?.name ?? "", text)) }
                }
            }
        }
        items = out
        loading = false
    }
}

// MARK: Siri / Shortcuts: "Take me home"

struct TakeMeHomeIntent: AppIntent {
    static let title: LocalizedStringResource = "Take me home"
    static let description = IntentDescription("Plans the trip home from where you are.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "pendingHome")
        return .result()
    }
}

struct UsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TakeMeHomeIntent(), phrases: ["Take me home with \(.applicationName)", "\(.applicationName) take me home"],
                    shortTitle: "Take me home", systemImageName: "house")
    }
}
