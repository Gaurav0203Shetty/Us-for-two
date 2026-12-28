// Pushes for the two-person pair, plus server-side privacy cleanup.
const { onDocumentCreated, onDocumentDeleted } = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getStorage } = require("firebase-admin/storage");
const { setGlobalOptions } = require("firebase-functions/v2");

// Next to the eur3 Firestore database; capped so a bug can never run up a bill.
setGlobalOptions({ region: "europe-west1", maxInstances: 2 });

initializeApp();
const db = getFirestore();

const capital = (s) => s.charAt(0).toUpperCase() + s.slice(1);

// What the other phone sees, per moment kind. [title, body, category]
const TEXT = {
  heart: (n) => [n, "sent you ❤️", "HEART"],
  tap: (n, t) => [n, t.startsWith("Nox") || t.startsWith("Call") || t.startsWith("Box") ? t : `is ${t.toLowerCase()}`, "TAP"],
  home: (n) => [`Mischief managed, ${n}’s home 🏠`, "", "HOME"],
  up: (n) => [`Lumos, ${n}’s up`, "", "HEART"],
  ask: (n) => [n, `${capital(n)} asked to see where you are`, null],
  snap: (n, t) => [n, t ? `New snap on your widget: ${t}` : "New snap on your widget", null],
  message: () => null, // chat messages are pushed by onMessage with their text
  call: (n, t) => [n, `wants a video call: ${t}`, null],
  answered: (n) => [n, "answered today’s question. Answer yours to see it.", null],
  memory: (n) => [n, "added a memory 📷", null],
  thought: (n) => [n, "put a thought on the board 💭", null],
  reacted: (n, t) => [n, `reacted ${t} to your thought`, null],
  hold: (n) => [n, "is holding on to you. Open Us and hold back 🤲", null],
  checkin: (n, t) => [n, `checked in: ${t}`, null],
  spot: (n, t) => [n, `wants to go to ${t} with you 📍`, null],
  quiz: (n, t) => [n, `finished “${t}”. Do yours to compare 📝`, null],
  answer: (n, t) => [n, t === "accepted" ? "said yes to your video call 📹" : "can’t make that video call", null],
  msgreact: (n, t) => [n, `reacted ${t}`, null],
  pet: (n, t) => [n, t, null],
  jar: (n) => [n, "put a new note in your jar 💌", null],
  jaropen: (n) => [n, "opened a note from your jar 💌", null],
  todo: (n, t) => [n, t, null],
  journal: (n) => [n, "shared a journal entry with you 📖", null],
  journalheart: (n) => [n, "loved your journal entry ❤️", null],
  date: (n, t) => [n, `ticked off a date: ${t} 💕`, null],
  lovelang: (n) => [n, "did the Love languages quiz. Do yours to see each other’s 💞", null],
};

/// The red number on the receiver's app icon: unread messages from the sender, and games waiting on them.
async function badgeFor(pairId, toUid, toRole) {
  try {
    const [msgs, games] = await Promise.all([
      db.collection(`pairs/${pairId}/messages`).orderBy("at", "desc").limit(100).get(),
      db.collection(`pairs/${pairId}/games`).get(),
    ]);
    let n = msgs.docs.filter((d) => d.get("uid") !== toUid && !d.get("readAt") && d.get("kind") !== "line").length;
    if (toRole) n += games.docs.filter((d) => !d.get("winner") && d.get("turn") === toRole).length;
    return n;
  } catch (e) {
    console.warn("badge failed", e.message);
    return undefined;
  }
}

const other = (role) => (role === "partnerA" ? "partnerB" : role === "partnerB" ? "partnerA" : undefined);

async function push(pairId, fromUid, text, data = {}, fromRole) {
  const pair = (await db.doc(`pairs/${pairId}`).get()).data();
  if (!pair) return;
  const to = pair.members.find((u) => u !== fromUid);
  await pushTo(to, pairId, text, data, to && (await badgeFor(pairId, to, other(fromRole))));
}

async function pushTo(to, pairId, [title, body, category], data = {}, badge) {
  const token = to && (await db.doc(`tokens/${to}`).get()).get("fcm");
  if (!token) return;
  await getMessaging().send({
    token,
    notification: { title, body },
    data,
    apns: {
      payload: {
        aps: { sound: "default", "content-available": 1, "thread-id": pairId, ...(category ? { category } : {}),
               ...(badge !== undefined ? { badge } : {}) },
      },
    },
  }).catch((e) => console.warn("push failed", e.code)); // stale token: the app re-saves it on next launch
}

exports.onMoment = onDocumentCreated("pairs/{pairId}/moments/{id}", async (event) => {
  const m = event.data.data();
  const make = TEXT[m.kind];
  const text = make && make(m.name || "", m.text || "");
  if (!text) return;
  // "Got home" waits out the 30 s undo; if the sender undid it, nothing is sent.
  if (m.kind === "home") {
    await new Promise((r) => setTimeout(r, 30_000));
    if (!(await event.data.ref.get()).exists) return;
  }
  await push(event.params.pairId, m.uid, text, { kind: m.kind }, m.person);
});

exports.onMessage = onDocumentCreated("pairs/{pairId}/messages/{id}", async (event) => {
  const m = event.data.data();
  const body = { text: m.text, voice: "Voice message", photo: "Photo", video: m.round ? "Video message 🎥" : "Video" }[m.kind];
  if (!body) return; // taps and local lines notify through moments
  const name = m.name || "";
  let quoted = "";
  if (m.replyTo) {
    const o = (await db.doc(`pairs/${event.params.pairId}/messages/${m.replyTo}`).get()).data();
    const t = o && ({ voice: "Voice message", photo: "Photo", video: "Video" }[o.kind] || o.text);
    if (t) quoted = `↩︎ “${t.length > 40 ? t.slice(0, 40) + "…" : t}”\n`;
  }
  await push(event.params.pairId, m.uid, [name, quoted + body, null], { kind: "message" }, m.from);
});

// Unpair: remove everything for both phones, including media.
exports.onPairDeleted = onDocumentDeleted("pairs/{pairId}", async (event) => {
  const { pairId } = event.params;
  await db.recursiveDelete(db.doc(`pairs/${pairId}`));
  await getStorage().bucket().deleteFiles({ prefix: `pairs/${pairId}/` }).catch(() => {});
});

// Location sharing ends at the chosen time even if the phone is off; old moments go too.
exports.cleanup = onSchedule("every 15 minutes", async () => {
  const now = Timestamp.now();
  const expired = await db.collectionGroup("people").where("sharingUntil", "<", now).get();
  await Promise.all(expired.docs.filter((d) => d.get("location")).map((d) =>
    d.ref.update({ location: FieldValue.delete() })));
  const dayAgo = Timestamp.fromMillis(Date.now() - 86_400_000);
  const old = await db.collectionGroup("moments").where("at", "<", dayAgo).get();
  await Promise.all(old.docs.map((d) => d.ref.delete()));
  const codes = await db.collection("codes").where("expiresAt", "<", now).get();
  await Promise.all(codes.docs.map((d) => d.ref.delete()));
});
