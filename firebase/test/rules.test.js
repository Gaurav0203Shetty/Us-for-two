// Firestore rules tests. Run: npm test (starts the emulator).
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, deleteDoc, updateDoc, writeBatch, collection, query, where, getDocs, Timestamp } = require("firebase/firestore");

let env;
const inAnHour = () => Timestamp.fromMillis(Date.now() + 3600_000);

before(async () => {
  env = await initializeTestEnvironment({ projectId: "us-rules-test", firestore: { rules: fs.readFileSync(`${__dirname}/../firestore.rules`, "utf8") } });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const db = (uid) => env.authenticatedContext(uid).firestore();

async function paired() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "pairs/ABC123"), { members: ["partnerB-uid", "partnerA-uid"] });
  });
}

test("a code can be created by its owner only, for at most 24 h", async () => {
  await assertSucceeds(setDoc(doc(db("partnerB-uid"), "codes/ABC123"), { uid: "partnerB-uid", person: "partnerB", name: "Sam", pronouns: "he", expiresAt: inAnHour() }));
  await assertFails(setDoc(doc(db("partnerB-uid"), "codes/ABC124"), { uid: "partnerB-uid", person: "partnerB", name: "Sam", pronouns: "xe", expiresAt: inAnHour() }));
  await assertFails(setDoc(doc(db("partnerA-uid"), "codes/XYZ999"), { uid: "partnerB-uid", person: "partnerB", expiresAt: inAnHour() }));
  await assertFails(setDoc(doc(db("partnerA-uid"), "codes/XYZ999"),
    { uid: "partnerA-uid", person: "partnerA", expiresAt: Timestamp.fromMillis(Date.now() + 48 * 3600_000) }));
});

test("joining pairs both people and uses the code up", async () => {
  await setDoc(doc(db("partnerB-uid"), "codes/ABC123"), { uid: "partnerB-uid", person: "partnerB", expiresAt: inAnHour() });
  const partnerA = db("partnerA-uid");
  const batch = writeBatch(partnerA);
  batch.set(doc(partnerA, "pairs/ABC123"), { members: ["partnerB-uid", "partnerA-uid"] });
  batch.delete(doc(partnerA, "codes/ABC123"));
  await assertSucceeds(batch.commit());
  // Second use fails: the code is gone.
  const stranger = db("stranger-uid");
  const again = writeBatch(stranger);
  again.set(doc(stranger, "pairs/ABC123"), { members: ["partnerB-uid", "stranger-uid"] });
  await assertFails(again.commit());
});

test("joining without deleting the code is refused (single use)", async () => {
  await setDoc(doc(db("partnerB-uid"), "codes/ABC123"), { uid: "partnerB-uid", person: "partnerB", expiresAt: inAnHour() });
  await assertFails(setDoc(doc(db("partnerA-uid"), "pairs/ABC123"), { members: ["partnerB-uid", "partnerA-uid"] }));
});

test("an expired code cannot be joined", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "codes/ABC123"), { uid: "partnerB-uid", person: "partnerB", expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  });
  const partnerA = db("partnerA-uid");
  const batch = writeBatch(partnerA);
  batch.set(doc(partnerA, "pairs/ABC123"), { members: ["partnerB-uid", "partnerA-uid"] });
  batch.delete(doc(partnerA, "codes/ABC123"));
  await assertFails(batch.commit());
});

test("members read each other; strangers read nothing", async () => {
  await paired();
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/people/partnerA-uid"), { city: "Berlin" }));
  await assertSucceeds(getDoc(doc(db("partnerB-uid"), "pairs/ABC123/people/partnerA-uid")));
  await assertFails(getDoc(doc(db("stranger-uid"), "pairs/ABC123/people/partnerA-uid")));
  await assertFails(getDoc(doc(db("stranger-uid"), "pairs/ABC123")));
  await assertSucceeds(getDocs(query(collection(db("partnerA-uid"), "pairs"), where("members", "array-contains", "partnerA-uid"))));
});

test("each person writes only their own state", async () => {
  await paired();
  await assertFails(setDoc(doc(db("partnerB-uid"), "pairs/ABC123/people/partnerA-uid"), { city: "Paris" }));
  await assertFails(setDoc(doc(db("partnerB-uid"), "pairs/ABC123/events/partnerA-uid"), { list: [] }));
  await assertFails(updateDoc(doc(db("partnerA-uid"), "pairs/ABC123"), { members: ["partnerA-uid", "stranger-uid"] }));
});

test("messages: receiver can only mark read; moments are write-only", async () => {
  await paired();
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/messages/m1"), { uid: "partnerA-uid", text: "hi" }));
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m1"), { readAt: Timestamp.now() }));
  await assertFails(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m1"), { text: "edited" }));
  await assertFails(setDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m2"), { uid: "partnerA-uid", text: "spoofed" }));
  // ❤️: either of you, on any message, touching nothing else; outsiders can't.
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m1"), { hearts: ["partnerB"] }));
  await assertSucceeds(updateDoc(doc(db("partnerA-uid"), "pairs/ABC123/messages/m1"), { hearts: ["partnerB", "partnerA"] }));
  await assertFails(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m1"), { hearts: [], text: "edited" }));
  await assertFails(updateDoc(doc(db("stranger-uid"), "pairs/ABC123/messages/m1"), { hearts: ["partnerA"] }));
  await assertSucceeds(getDoc(doc(db("partnerB-uid"), "pairs/ABC123/messages/m1")));
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/moments/x"), { uid: "partnerA-uid", kind: "heart" }));
  await assertFails(getDoc(doc(db("partnerB-uid"), "pairs/ABC123/moments/x")));
  await assertFails(deleteDoc(doc(db("partnerB-uid"), "pairs/ABC123/moments/x")));
  await assertSucceeds(deleteDoc(doc(db("partnerA-uid"), "pairs/ABC123/moments/x")));
});

test("daily answers stay hidden until both have answered", async () => {
  await paired();
  const day = "2026-11-08";
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), `pairs/ABC123/answers/${day}_partnerA-uid`), { uid: "partnerA-uid", date: day, text: "Paris" }));
  await assertFails(getDoc(doc(db("partnerB-uid"), `pairs/ABC123/answers/${day}_partnerA-uid`)));
  await assertFails(setDoc(doc(db("partnerB-uid"), `pairs/ABC123/answers/${day}_partnerA-uid`), { uid: "partnerB-uid", date: day, text: "x" }));
  await assertSucceeds(setDoc(doc(db("partnerB-uid"), `pairs/ABC123/answers/${day}_partnerB-uid`), { uid: "partnerB-uid", date: day, text: "Rome" }));
  await assertSucceeds(getDoc(doc(db("partnerB-uid"), `pairs/ABC123/answers/${day}_partnerA-uid`)));
  await assertFails(getDoc(doc(db("stranger-uid"), `pairs/ABC123/answers/${day}_partnerA-uid`)));
});

test("thought board: both move and react, only the owner deletes, owner can't change", async () => {
  await paired();
  const ref = (u) => doc(db(u), "pairs/ABC123/board/t1");
  await assertFails(setDoc(ref("partnerA-uid"), { uid: "partnerB-uid", text: "hi", x: 1, y: 1 }));
  await assertSucceeds(setDoc(ref("partnerA-uid"), { uid: "partnerA-uid", text: "hi", x: 1, y: 1 }));
  await assertSucceeds(updateDoc(ref("partnerB-uid"), { x: 50, reactions: { partnerB: "🔥" } }));
  await assertFails(updateDoc(ref("partnerB-uid"), { uid: "partnerB-uid" }));
  await assertFails(deleteDoc(ref("partnerB-uid")));
  await assertFails(getDoc(ref("stranger-uid")));
  await assertSucceeds(deleteDoc(ref("partnerA-uid")));
});

test("spots: both can tick off, only the owner deletes", async () => {
  await paired();
  const ref = (u) => doc(db(u), "pairs/ABC123/spots/s1");
  await assertSucceeds(setDoc(ref("partnerA-uid"), { uid: "partnerA-uid", name: "Sanssouci", lat: 52.4, lon: 13.04, done: false }));
  await assertSucceeds(updateDoc(ref("partnerB-uid"), { done: true }));
  await assertFails(updateDoc(ref("partnerB-uid"), { uid: "partnerB-uid" }));
  await assertFails(deleteDoc(ref("partnerB-uid")));
  await assertFails(getDoc(ref("stranger-uid")));
  await assertSucceeds(deleteDoc(ref("partnerA-uid")));
});

test("saved places are private to their owner", async () => {
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "users/partnerA-uid"), { places: "{}" }));
  await assertFails(getDoc(doc(db("partnerB-uid"), "users/partnerA-uid")));
});

test("push tokens are private to their owner", async () => {
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "tokens/partnerA-uid"), { fcm: "t" }));
  await assertFails(getDoc(doc(db("partnerB-uid"), "tokens/partnerA-uid")));
});

test("messages: either can react or pin, nobody edits the text", async () => {
  await paired();
  const ref = "pairs/ABC123/messages/m1";
  await setDoc(doc(db("partnerB-uid"), ref), { uid: "partnerB-uid", text: "hi", from: "partnerB" });
  await assertSucceeds(updateDoc(doc(db("partnerA-uid"), ref), { "reacts.partnerA": "😂" }));
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), ref), { pinned: true }));
  await assertFails(updateDoc(doc(db("partnerA-uid"), ref), { text: "changed", "reacts.partnerA": "😂" }));
});

test("love notes: the receiver opens them, nothing else; only the writer deletes", async () => {
  await paired();
  const ref = "pairs/ABC123/notes/n1";
  await assertSucceeds(setDoc(doc(db("partnerB-uid"), ref), { uid: "partnerB-uid", from: "partnerB", text: "hey" }));
  await assertFails(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/notes/n2"), { uid: "partnerB-uid", text: "forged" }));
  await assertFails(updateDoc(doc(db("partnerB-uid"), ref), { openedAt: Timestamp.now() }), "the writer can't open their own");
  await assertFails(updateDoc(doc(db("partnerA-uid"), ref), { text: "edited" }));
  await assertSucceeds(updateDoc(doc(db("partnerA-uid"), ref), { openedAt: Timestamp.now() }));
  await assertFails(deleteDoc(doc(db("partnerA-uid"), ref)));
  await assertSucceeds(deleteDoc(doc(db("partnerB-uid"), ref)));
});

test("journal: shared entries get hearts from the other, edits only from the writer", async () => {
  await paired();
  const ref = "pairs/ABC123/journal/j1";
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), ref), { uid: "partnerA-uid", text: "today", shared: true }));
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), ref), { hearts: ["partnerB"] }));
  await assertFails(updateDoc(doc(db("partnerB-uid"), ref), { text: "mine now" }));
  await assertSucceeds(updateDoc(doc(db("partnerA-uid"), ref), { text: "today, edited" }));
  await assertFails(deleteDoc(doc(db("partnerB-uid"), ref)));
});

test("to-dos and the pet are shared; strangers get nothing", async () => {
  await paired();
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/todos/t1"), { uid: "partnerA-uid", text: "Book flights" }));
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/todos/t1"), { doneBy: "partnerB" }));
  await assertSucceeds(deleteDoc(doc(db("partnerB-uid"), "pairs/ABC123/todos/t1")));
  await assertSucceeds(setDoc(doc(db("partnerA-uid"), "pairs/ABC123/pets/p1"), { name: "Mochi", xp: 0 }));
  await assertSucceeds(setDoc(doc(db("partnerB-uid"), "pairs/ABC123/pets/p2"), { name: "Biscuit", xp: 0 }));
  await assertSucceeds(updateDoc(doc(db("partnerB-uid"), "pairs/ABC123/pets/p1"), { xp: 5 }));
  await assertFails(getDoc(doc(db("stranger-uid"), "pairs/ABC123/pets/p1")));
  await assertFails(setDoc(doc(db("stranger-uid"), "pairs/ABC123/pets/p3"), { name: "Intruder" }));
  await assertFails(setDoc(doc(db("stranger-uid"), "pairs/ABC123/dates/d1"), { uid: "stranger-uid" }));
});
