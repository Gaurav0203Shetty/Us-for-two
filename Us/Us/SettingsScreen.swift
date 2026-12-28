import SwiftUI
import LocalAuthentication

/// A4 Settings, A4b Sharing log, A5 Unpair.
struct SettingsScreen: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("ticket") private var ticket = "Deutschlandticket"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("lockApp") private var lockApp = false
    @State private var lockNote: String?
    @State private var sharingSheet = false
    @State private var confirmUnpair = false
    @State private var confirmDelete = false
    @State private var editingHome = false
    @FocusState private var typing: Bool
    @State private var nickname = UserDefaults.standard.string(forKey: "partnerNickname") ?? ""

    var body: some View {
        let partner = model.who.partner
        List {
            Section {
                Toggle("Pause all sharing", isOn: Binding(get: { model.me.paused }, set: { model.setPaused($0) }))
            } footer: {
                HStack(spacing: 4) {
                    Text("\(partner.name) would just see “Paused”.")
                    NavigationLink("Sharing log") { SharingLogScreen() }.foregroundColor(.usTint).fontWeight(.semibold)
                }
            }

            Section("What \(partner.name) sees") {
                Toggle("Location", isOn: Binding(get: { model.me.isSharing }, set: { $0 ? (sharingSheet = true) : model.stopSharing() }))
                Toggle("Status", isOn: $model.me.shares.status)
                Toggle("Got home safe", isOn: $model.me.shares.gotHome)
                Toggle("Trips", isOn: $model.me.shares.trips)
                NavigationLink("Calendars & timetable link") { CalendarSourcesScreen() }
                Picker("Events you add", selection: $model.me.shares.calendarTitles) {
                    Text("Busy only").tag(false)
                    Text("Full titles").tag(true)
                }
            }

            Section {
                Button { editingHome = true } label: { value("Home", "Change") }
                ForEach(placeNames, id: \.self) { name in
                    VStack(alignment: .leading) {
                        Text(name).fontWeight(.semibold)
                        Toggle("Show “At \(name)” when I’m there", isOn: listBinding("presencePlaces", name))
                        Toggle("Share trips here automatically", isOn: listBinding("autoSharePlaces", name))
                    }
                    .font(.subheadline)
                }
            } header: { Text("Places") } footer: {
                Text("Off unless you switch it on. \(partner.name) sees only the place name, never where it is. Save more places from Transit search.")
            }

            Section {
                TextField("Their name", text: $nickname)
                    .focused($typing).submitLabel(.done).onSubmit { typing = false }
                    .onChange(of: nickname) { Person.setNickname($0); model.objectWillChange.send(); WidgetBridge.reload() }
            } header: {
                Text("What you call them")
            } footer: {
                Text("e.g. “my babygurl”. Only on your phone; empty uses their name.")
            }
            Section {
                TextField("Phone number or Apple ID email", text: $model.me.facetime)
                    .keyboardType(.emailAddress).textContentType(.telephoneNumber)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($typing).submitLabel(.done).onSubmit { typing = false }
            } header: {
                Text("Your FaceTime")
            } footer: {
                Text("So \(model.who.partner.name)’s Call button rings you. Only shared with them.")
            }
            Section("You") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.options, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("Ticket", selection: $ticket) {
                    ForEach(["Deutschlandticket", "AB single", "ABC single", "None"], id: \.self) { Text($0) }
                }
                Button { UIApplication.shared.open(URL(string: UIApplication.openNotificationSettingsURLString)!) } label: {
                    value("Notifications", "")
                }
            }

            Section {
                Toggle("Lock with Face ID", isOn: Binding(get: { lockApp }, set: { on in setLock(on) }))
            } footer: {
                Text(lockNote ?? "Asks for Face ID or your passcode each time Us opens.")
            }

            Section {
                Toggle("Good-morning nudge", isOn: nudge("nudgeMorning"))
                if UserDefaults.standard.bool(forKey: "nudgeMorning") { DatePicker("At", selection: nudgeTime("nudgeMorningAt", 8 * 60), displayedComponents: .hourAndMinute) }
                Toggle("Good-night nudge", isOn: nudge("nudgeNight"))
                if UserDefaults.standard.bool(forKey: "nudgeNight") { DatePicker("At", selection: nudgeTime("nudgeNightAt", 22 * 60 + 30), displayedComponents: .hourAndMinute) }
            } header: { Text("Nudges") } footer: { Text("A gentle reminder at your time, with a one-tap ❤️.") }

            Section {
                Button("Unpair from \(partner.name)") { confirmUnpair = true }.foregroundColor(.usCancel)
                Button("Delete my data") { confirmDelete = true }.foregroundColor(.usCancel)
            }
        }
        .tint(.usTint)
        .foregroundColor(.usInk)
        .scrollDismissesKeyboard(.interactively)
        .background(DismissKeyboardOnTap())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { typing = false }.fontWeight(.semibold) }
        }
        .scrollContentBackground(.hidden)
        .background(Color(light: 0xF3EBE7, dark: 0x151824).ignoresSafeArea())
        .navigationTitle("Settings")
        .sheet(isPresented: $sharingSheet) { StartSharingSheet().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $confirmUnpair) { UnpairSheet() }
        .sheet(isPresented: $editingHome) { HomeScreen { editingHome = false } }
        // A centred alert: the newer iOS popover style anchored this to the row in an odd place.
        .alert("Delete your data?", isPresented: $confirmDelete) {
            Button("Delete my data", role: .destructive) { model.deleteMyData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes everything this phone has shared and stored: chats, games, board, places, memories, photos, and your pairing. This can’t be undone.")
        }
    }

    /// Turning the lock on checks Face ID once, so nobody locks themselves out by accident.
    private func setLock(_ on: Bool) {
        guard on else { lockApp = false; return }
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            lockNote = "Set up Face ID or a passcode in iPhone Settings first."
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Lock Us with Face ID") { ok, _ in
            Task { @MainActor in lockApp = ok; lockNote = ok ? nil : "Face ID didn’t match, so the lock stays off." }
        }
    }

    private func nudge(_ key: String) -> Binding<Bool> {
        Binding(get: { UserDefaults.standard.bool(forKey: key) },
                set: { UserDefaults.standard.set($0, forKey: key); Nudges.schedule(); model.objectWillChange.send() })
    }

    private func nudgeTime(_ key: String, _ fallback: Int) -> Binding<Date> {
        Binding(get: {
            let m = UserDefaults.standard.object(forKey: key) as? Int ?? fallback
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now)!
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            UserDefaults.standard.set(c.hour! * 60 + c.minute!, forKey: key)
            Nudges.schedule()
        })
    }

    private var placeNames: [String] {
        let saved = (UserDefaults.standard.data(forKey: "savedPlaces")).flatMap { try? JSONDecoder().decode([String: PlaceRec].self, from: $0) } ?? [:]
        return saved.keys.sorted()
    }

    /// A switch backed by a list of place names in UserDefaults.
    private func listBinding(_ key: String, _ name: String) -> Binding<Bool> {
        Binding(get: { (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(name) },
                set: { on in
                    var l = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
                    if on { l.insert(name) } else { l.remove(name) }
                    UserDefaults.standard.set(Array(l), forKey: key)
                    LocationFeed.shared.watchPlaces()
                    model.objectWillChange.send()
                })
    }

    private func value(_ title: String, _ detail: String) -> some View {
        HStack { Text(title).foregroundColor(.usInk); Spacer(); Text(detail).foregroundColor(.usInk2) }
    }
}

struct SharingLogScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let partner = model.who.partner
        let days = Dictionary(grouping: model.log) { Calendar.current.startOfDay(for: $0.at) }.sorted { $0.key > $1.key }
        List {
            Section {
                Text("Everything \(partner.name) could see from you, and when. Kept for 7 days, on your phone only.")
                    .font(.subheadline).foregroundColor(.usInk2)
            }
            ForEach(days, id: \.key) { day, entries in
                Section(Calendar.current.isDateInToday(day) ? "Today" : Calendar.current.isDateInYesterday(day) ? "Yesterday"
                        : day.formatted(.dateTime.weekday(.wide))) {
                    ForEach(entries) { e in
                        HStack(alignment: .top, spacing: 14) {
                            Text(Overlap.hhmm(e.at, model.me.timeZone)).font(.subheadline.monospacedDigit()).foregroundColor(.usInk2).frame(width: 52, alignment: .leading)
                            Circle().fill(e.quiet ? Color.usInk3 : model.who.color).frame(width: 8, height: 8).padding(.top, 6)
                            Text(e.text)
                        }
                    }
                }
            }
            Section {
                Text("\(partner.name) has \(partner.their) own log for what \(partner.they) shares. Neither of you can see the other’s.")
                    .font(.footnote).foregroundColor(.usInk2)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(light: 0xF3EBE7, dark: 0x151824).ignoresSafeArea())
        .navigationTitle("Sharing log")
    }
}

// MARK: A5

struct UnpairSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Unpair from \(model.who.partner.name)?").font(.screenTitle)
            ForEach(["Sharing stops for both of you, straight away.",
                     "Shared events are removed from both phones.",
                     "Your places, ticket and transit settings stay.",
                     "You can pair again any time with a new code."], id: \.self) {
                Text($0).foregroundColor(.usInk2)
            }
            Spacer()
            Button { model.unpair(); dismiss() } label: {
                Text("Unpair").font(.body.weight(.semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Color.usCancel, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            }
            QuietButton("Keep paired") { dismiss() }
        }
        .padding(28)
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
    }
}
