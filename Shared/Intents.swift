import AppIntents
import WidgetKit

// Widget buttons that have to reach the server. As LiveActivityIntents they run in the app's process
// (launched in the background if needed), where Firebase lives; the widget only draws the button.

@available(iOS 17, *)
struct ThinkingOfYouIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Send “Thinking of you”"
    init() {}
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await WidgetActions.thinking()
        #endif
        return .result()
    }
}

@available(iOS 17, *)
struct PetCareIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Look after your pet"
    @Parameter(title: "What") var what: String
    init() {}
    init(_ what: String) { self.what = what }
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await WidgetActions.pet(what)
        #endif
        return .result()
    }
}

#if !WIDGET
@MainActor enum WidgetActions {
    /// The widget button runs this in the background; if iOS opens Us instead, the us://tap link does. Either way, once.
    static func thinking() async {
        let d = Store.defaults
        if let started = d.object(forKey: "thinkingStartedAt") as? Date, Date.now.timeIntervalSince(started) < 10 { return }
        d.set(Date.now, forKey: "thinkingStartedAt")
        let fb = Sync.shared.backend as? FirebaseSync
        if let fb, await !fb.ready() { return }
        AppModel.shared.lastTapSent = nil   // a widget tap is always deliberate
        AppModel.shared.sendTap("Thinking of you")
        try? await Task.sleep(for: .milliseconds(600))   // the chat copy is written from a Task
        await fb?.flush()
        // Only now, once it has gone: the widget shows "Sent" for 5 s from here.
        Store.defaults.set(Date.now, forKey: "widgetTapAt")
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// "feed" picks something they're allowed; "cuddle" cuddles.
    static func pet(_ what: String) async {
        let fb = Sync.shared.backend as? FirebaseSync
        if let fb, await !fb.ready() { return }
        let model = AppModel.shared
        // The one who needs it most: the hungriest for food, the least happy for a cuddle.
        let now = model.pets.map { PetRules.advance($0, to: .now) }.filter { $0.egg == nil }
        guard let p = what == "feed" ? now.min(by: { $0.food < $1.food }) : now.min(by: { $0.fun < $1.fun }) else { return }
        let level = PetRules.level(p.xp)
        let food = PetRules.foods.filter { $0.level <= level }.randomElement()?.emoji ?? "🍓"
        let refused = await model.petDo(what == "feed" ? .feed(food) : .cuddle, id: p.id)
        Store.defaults.set(refused ?? (what == "feed" ? "\(p.name): Yum! \(food)" : "\(p.name): Hehe! 💕"), forKey: "petWidgetNote")
        Store.defaults.set(Date.now, forKey: "petWidgetNoteAt")
        await fb?.flush()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
#endif
