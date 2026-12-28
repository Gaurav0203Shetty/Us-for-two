# Setup

## 1. What you need

- A Mac with a recent Xcode (the project uses Swift 6)
- Two iPhones on iOS 16 or later, or the iOS Simulator
- [Homebrew](https://brew.sh), then `brew install xcodegen`
- For syncing: a Google account and Node.js 22
- For TestFlight and push notifications: the paid Apple Developer Program

## 2. Make the app IDs yours

Pick a reverse domain you control, for example `com.yourname`. Replace every `com.example` with it:

```bash
grep -rl 'com\.example' project.yml Us Shared UsWidgets | xargs sed -i '' 's/com\.example/com.yourname/g'
```

This covers the bundle ID, the widget's bundle ID and the App Group (`group.com.yourname.Us`). The app and widgets share data through the App Group, so they must match.

## 3. Run with sample data

```bash
xcodegen
```
```bash
open Us.xcodeproj
```

Choose the `Us` scheme and a simulator, then Run. For a real iPhone, select your team under *Signing & Capabilities* for both `Us` and `UsWidgets`. Run `xcodegen` again after adding or removing files.

To keep your team across regenerations, add `DEVELOPMENT_TEAM: YOURTEAMID` under `settings.base` in `project.yml`.

A free Apple ID can't use push notifications. To try the app without the paid program, delete the `aps-environment` line in `project.yml`.

## 4. Create your Firebase project

In the [Firebase console](https://console.firebase.google.com):

1. Create a project.
2. Add an iOS app with your bundle ID (`com.yourname.Us`).
3. Download `GoogleService-Info.plist` into the `Us/` folder. It is git-ignored; never commit it.
4. **Authentication** → Sign-in method → enable **Anonymous**.
5. **Firestore Database** → create, location `eur3`.
6. Upgrade to the **Blaze** plan and set a budget alert.
7. **Storage** → get started.

The push functions run in `europe-west1`, next to `eur3`. If you pick another database location, change `region` in `firebase/functions/index.js`.

## 5. Deploy rules and functions

```bash
cd firebase && npm install && npm --prefix functions install
```
```bash
npx firebase login
```
```bash
npx firebase deploy --project YOUR-PROJECT-ID
```

Do not skip the rules. Without them your data is either unreadable by the app or open to strangers, depending on the mode you chose.

## 6. Push notifications

1. In the Apple Developer portal, create an **APNs key** (`.p8`).
2. In Firebase: Project settings → Cloud Messaging → upload the key with its Key ID and your Team ID.
3. Test on real iPhones.

## 7. Pair the two phones

Install on both. One person creates a code, the other enters it. Codes are valid for 24 hours and work once.

## 8. Share it through TestFlight

1. Create the app in App Store Connect with your bundle ID.
2. In Xcode: *Product* → *Archive* → *Distribute App* → *TestFlight*.
3. Raise `CURRENT_PROJECT_VERSION` in `project.yml` for every new upload.
4. Invite your partner as a tester. Builds expire after 90 days.

## Customising

| Change | Where |
|---|---|
| Colours | `Us/Design/Theme.swift` |
| Pets, food, toys, outfits | `Shared/Pet.swift` |
| Games and trivia | `Us/Us/Games.swift` |
| Quizzes and questions | `Us/Us/Talk.swift` |
| Widgets | `UsWidgets/Widgets.swift` |
| Transit cities and time zone | `Us/Transit/TransitAPI.swift`, `Us/Transit/TripText.swift` |

## Security rules tests (optional)

```bash
cd firebase && npm test
```

Needs Java for the Firebase emulator. These tests may lag behind the rules.

## Troubleshooting

- **Only sample data shows:** `GoogleService-Info.plist` isn't in `Us/`, or you didn't run `xcodegen` after adding it.
- **Widgets are empty:** the App Group differs between the app, the widget and the code.
- **No notifications:** check the APNs key, the Blaze plan and that functions deployed.
