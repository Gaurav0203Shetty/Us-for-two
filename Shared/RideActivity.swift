import Foundation
import ActivityKit

/// Lock screen / Dynamic Island state for ride mode. Compiled into both the app and the widget extension.
struct RideAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var line: String
        var stopsLeft: Int
        var arrival: Date
        var nextStop: String
    }
    var destination: String
    var who: String? = nil           // set when this is the partner's shared trip
}

#if !WIDGET
@MainActor enum RideActivity {
    static func start(_ s: TripSession) {
        guard #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: RideAttributes(destination: s.destination), contentState: state(s))
    }

    static func update(_ s: TripSession) {
        guard #available(iOS 16.1, *) else { return }
        let st = state(s)
        Task { for a in Activity<RideAttributes>.activities where a.attributes.who == nil { await a.update(using: st) } }
    }

    static func end() {
        guard #available(iOS 16.1, *) else { return }
        Task { for a in Activity<RideAttributes>.activities where a.attributes.who == nil { await a.end(dismissalPolicy: .immediate) } }
    }

    /// The partner's shared trip on this lock screen. Started while the app is open; ends with the trip.
    static func partner(_ trip: SharedTrip?, name: String) {
        guard #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Task {
            let running = Activity<RideAttributes>.activities.contains { $0.attributes.who != nil }
            guard let trip, trip.arrival > .now else {
                for a in Activity<RideAttributes>.activities where a.attributes.who != nil { await a.end(dismissalPolicy: .immediate) }
                return
            }
            let st = RideAttributes.ContentState(line: trip.line, stopsLeft: 0, arrival: trip.arrival, nextStop: trip.destination)
            if !running { _ = try? Activity.request(attributes: RideAttributes(destination: trip.destination, who: name), contentState: st) }
            else { for a in Activity<RideAttributes>.activities where a.attributes.who != nil { await a.update(using: st) } }
        }
    }

    private static func state(_ s: TripSession) -> RideAttributes.ContentState {
        let leg = s.currentLeg
        let left = s.tracker?.stopsLeft ?? max(0, (leg?.stops.count ?? 1) - 1)
        let next = s.tracker.map { $0.stops[min($0.nextIdx, $0.last)].name } ?? leg?.from.name ?? s.destination
        return .init(line: leg?.line ?? "🚶", stopsLeft: left, arrival: s.journey.end, nextStop: next)
    }
}
#endif
