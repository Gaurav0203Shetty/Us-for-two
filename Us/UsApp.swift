import SwiftUI
import FirebaseCore
import FirebaseMessaging
import UserNotifications
import LocalAuthentication

@main
struct UsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("setupDone") private var setupDone = false
    @AppStorage("appearance") private var appearance = "system"
    @StateObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0
    @AppStorage("lockApp") private var lockApp = false
    @State private var locked = UserDefaults.standard.bool(forKey: "lockApp")

    var body: some Scene {
        WindowGroup {
            Group {
                if setupDone {
                    TabView(selection: $tab) {
                        UsScreen().tabItem { Label("Us", systemImage: "heart.fill") }.tag(0)
                        ChatScreen().tabItem { Label("Chat", systemImage: "bubble.left") }.tag(1).badge(model.unread.count)
                        TogetherSheet(asTab: true).tabItem { Label("Together", systemImage: "sparkles") }.tag(4).badge(model.togetherBadge)
                        CalendarScreen().tabItem { Label("Calendar", systemImage: "calendar") }.tag(2)
                        TransitScreen().tabItem { Label("Transit", systemImage: "tram") }.tag(3)
                    }
                    .tint(.usTint)
                } else {
                    SetupFlow()
                }
            }
            .overlay { if locked && setupDone { LockScreen { locked = false } } }
            .environmentObject(model)
            .scrollDismissesKeyboard(.interactively)   // everywhere: scrolling pulls the keyboard away, like Messages
            .preferredColorScheme(Appearance.scheme(appearance))
            .onChange(of: model.appBadge) { AppModel.setIconBadge($0) }
            .onOpenURL { if $0.host == "pet" { tab = 4 } }
            .onChange(of: setupDone) { done in
                guard done else { return }
                let d = UserDefaults.standard
                model.me.sleepStart = d.object(forKey: "sleepStart") as? Int ?? model.me.sleepStart
                model.me.wakeTime = d.object(forKey: "wakeTime") as? Int ?? model.me.wakeTime
                LocationFeed.shared.watchHome()
                LocationFeed.shared.watchPlaces()
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                if setupDone { model.expireStatus(); model.autoStatus() }
            }
            .onChange(of: phase) { p in
                if p == .background && lockApp { locked = true }   // Face ID again next time it opens
                if p != .active { AppModel.setIconBadge(model.appBadge) }
                guard p == .active, setupDone else { return }
                if Store.defaults.bool(forKey: "statusFromWidget"), let saved: PersonState = Store.load("me") {
                    model.me.status = saved.status   // set from the iOS 17 widget while the app was closed
                    Store.defaults.set(false, forKey: "statusFromWidget")
                }
                if UserDefaults.standard.bool(forKey: "pendingHome") { tab = 3 }   // Siri: take me home
                model.expireStatus()
                Task { await CalendarImport.run(model); model.autoStatus() }
                LocationFeed.shared.watchHome()
                LocationFeed.shared.watchPlaces()
                Task { await Weather.refresh() }
            }
        }
    }

}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated {
            Notify.registerCategories(partner: Person.me.partner)
            if Sync.isConfigured {
                FirebaseApp.configure()
                FirebaseSync.useEmulatorsIfAsked()
                Messaging.messaging().delegate = self
                Sync.shared.backend = FirebaseSync()
            }
        }
        app.registerForRemoteNotifications()
        return true
    }

    func application(_ app: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        if Sync.isConfigured { Messaging.messaging().apnsToken = token }
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        guard let token else { return }
        Task { @MainActor in (Sync.shared.backend as? FirebaseSync)?.saveToken(token) }
    }

    /// Pushes also wake the app so the snap widget and partner card refresh.
    func application(_ app: UIApplication, didReceiveRemoteNotification info: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        try? await Task.sleep(nanoseconds: 3_000_000_000)   // let the Firestore listener deliver
        WidgetBridge.reload()
        await MainActor.run { AppModel.setIconBadge(AppModel.shared.appBadge) }
        return .newData
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }

    /// One-tap replies from notifications, without opening the app.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let action = r.actionIdentifier
        done()
        Task { @MainActor in
            let model = AppModel.shared
            switch action {
            case "HEART": model.sendHeart()
            case "TOO": model.sendTap("Missing you too")
            case "LATER": model.sendTap("Call later?")
            case "UNDO_HOME": model.undoHome()
            case "FACETIME": model.callPartner()
            case "GOODNIGHT": model.sayGoodnight()
            default: break
            }
        }
    }
}

/// Covers the app until Face ID (or the passcode) says it's you.
struct LockScreen: View {
    let unlocked: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var failed = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "heart.fill").font(.system(size: 54)).foregroundColor(.usTint)
            Text("Us is locked").font(.title2.weight(.semibold))
            Button { unlock() } label: {
                Label("Unlock", systemImage: "faceid").font(.headline).foregroundColor(.usOnTint)
                    .padding(.horizontal, 28).frame(height: 50).background(Color.usTint, in: Capsule())
            }
            if failed { Text("Didn’t work. Try again.").font(.footnote).foregroundColor(.usInk2) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
        .onAppear { if phase == .active { unlock() } }
        .onChange(of: phase) { if $0 == .active { unlock() } }
    }

    private func unlock() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { return unlocked() }   // no Face ID or passcode at all: nothing to check
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Us") { ok, _ in
            Task { @MainActor in if ok { unlocked() } else { failed = true } }
        }
    }
}
