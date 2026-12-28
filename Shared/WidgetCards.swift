import SwiftUI
import WidgetKit

/// The snap widget's face: the photo fills the whole widget (cropped, never stretched), the caption sits
/// inside the rounded corners. Lives in Shared so a test can render it at real widget sizes.
struct SnapCard: View {
    let snap: Snap?
    let image: UIImage?
    let name: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.usSurface
            if let snap, let image {
                // Color.clear takes exactly the widget's size; the photo fills it and is cropped,
                // so a tall photo can't push the caption off the bottom.
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    if !snap.caption.isEmpty { Text(snap.caption).font(.subheadline.weight(.semibold)).lineLimit(2) }
                    Text("\(name) · \(Overlap.hhmm(snap.at, TimeZone.current.identifier))").font(.caption).lineLimit(1)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16).padding(.bottom, 14)   // clear of the rounded corners
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "camera")
                    Text("No snap yet").font(.caption)
                }
                .foregroundColor(.usInk2).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Thinking of you: after a send the widget says "Sent" for a few seconds, then it's a heart again, ready for the next.
enum ThinkingSent {
    static let seconds: TimeInterval = 5
    static func shows(at date: Date, sentAt: Date?) -> Bool {
        guard let t = sentAt else { return false }
        return date >= t.addingTimeInterval(-1) && date < t.addingTimeInterval(seconds)
    }
    /// The extra timeline moment that turns "Sent" back into the heart, while it's showing.
    static func resetAt(now: Date, sentAt: Date?) -> Date? {
        guard let t = sentAt, t.addingTimeInterval(seconds) > now else { return nil }
        return t.addingTimeInterval(seconds + 0.1)
    }
}

/// The Thinking of you button: a heart, or a green "Sent 💌".
/// ponytail: one plain view whose text and colour change, the shape the button had when it sent in place.
/// Swapping two views with transitions (and invalidatableContent) made iOS treat taps as opening the app.
struct ThinkingFace: View {
    let sent: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: sent ? "checkmark.circle.fill" : "heart").font(.system(size: 26, weight: .semibold))
            Text(sent ? "Sent 💌" : "Thinking of you").font(.caption.weight(sent ? .bold : .semibold)).lineLimit(1)
        }
        .foregroundColor(sent ? .white : .usOnTint).frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(sent ? Color.usLive : Color.usTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    /// For widgets drawn edge to edge (a photo, the pixel world): the whole design becomes the widget's
    /// background, which runs under iOS 17's content margins instead of sitting inset with bars around it.
    @ViewBuilder func fullBleedWidget() -> some View {
        if #available(iOS 17, *) {
            Color.clear.containerBackground(for: .widget) { self }
        } else {
            self
        }
    }
}
