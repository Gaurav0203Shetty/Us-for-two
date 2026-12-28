import SwiftUI

/// Filled tint button, 54 pt (e.g. "Continue").
struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }

    var body: some View {
        Button(action: action) {
            Text(title).font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundColor(.usOnTint)
                .background(Color.usTint, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
        }
    }
}

/// Text-only tint button, 48 pt (e.g. "Not now").
struct QuietButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity, minHeight: 48).foregroundColor(.usTint)
        }
    }
}

/// Selectable card row: 2 pt tint ring and check when selected.
struct ChoiceRow: View {
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(selected ? .bold : .semibold)).foregroundColor(.usInk)
                    if !detail.isEmpty { Text(detail).font(.system(size: 14)).foregroundColor(.usInk2) }
                }
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(.title3.weight(.semibold)).foregroundColor(.usTint) }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .background(Color.usSurface, in: RoundedRectangle(cornerRadius: Radius.choice, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.choice, style: .continuous)
                .strokeBorder(selected ? Color.usTint : .clear, lineWidth: 2))
            .shadow(color: selected ? .clear : Color(light: 0x501E2D, dark: 0x000000, lightAlpha: 0.12, darkAlpha: 0), radius: 10, y: 6)
        }
    }
}

/// Title + detail with a tint switch, between hairlines.
struct ToggleRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.system(size: 14)).foregroundColor(.usInk2)
            }
        }
        .tint(.usTint)
        .padding(.vertical, 16)
        .overlay(alignment: .top) { Hairline() }
        .overlay(alignment: .bottom) { Hairline() }
    }
}

struct Hairline: View {
    var body: some View { Color.usSep.frame(height: 0.5) }
}

/// Round −/+ button used for time steppers.
struct RoundStepButton: View {
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(symbol).font(.system(size: 20)).foregroundColor(.usInk)
                .frame(width: 36, height: 36).background(Color.usFill, in: Circle())
        }
    }
}

/// Shared layout for the "plain-words page before a prompt" screens: icon, title, body, bottom actions.
struct ExplainerPage<Content: View>: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil
    var footnote: String? = nil
    let primary: (String, () -> Void)
    let secondary: (String, () -> Void)
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol).font(.system(size: 36)).foregroundColor(.usTint)
            Text(title).font(.screenTitle).padding(.top, 22)
            if let subtitle {
                Text(subtitle).font(.body).foregroundColor(.usInk2).padding(.top, 10)
            }
            content.padding(.top, 32)
            Spacer(minLength: 16)
            VStack(spacing: 4) {
                if let footnote {
                    Text(footnote).font(.footnote).foregroundColor(.usInk2).multilineTextAlignment(.center).padding(.bottom, 12)
                }
                PrimaryButton(primary.0, action: primary.1)
                QuietButton(secondary.0, action: secondary.1)
            }
        }
        .padding(.horizontal, 28).padding(.top, 56).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.usBg.ignoresSafeArea())
        .foregroundColor(.usInk)
    }
}

/// Tap anywhere outside a text field to put the keyboard away. Taps still reach buttons and switches.
/// Used on Settings and setup; not in chat, where tapping Send should keep the keyboard up.
struct DismissKeyboardOnTap: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        DispatchQueue.main.async { context.coordinator.attach(to: v.window) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { DispatchQueue.main.async { context.coordinator.attach(to: v.window) } }
    static func dismantleUIView(_ v: UIView, coordinator: Coordinator) { coordinator.detach() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var tap: UITapGestureRecognizer?

        func attach(to window: UIWindow?) {
            guard tap == nil, let window else { return }
            let t = UITapGestureRecognizer(target: self, action: #selector(hide))
            t.cancelsTouchesInView = false
            t.delegate = self
            window.addGestureRecognizer(t)
            tap = t
        }

        func detach() { tap?.view?.removeGestureRecognizer(tap!); tap = nil }

        @objc private func hide() { tap?.view?.endEditing(true) }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var v = touch.view
            while let x = v { if x is UITextField || x is UITextView { return false }; v = x.superview }
            return true
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
