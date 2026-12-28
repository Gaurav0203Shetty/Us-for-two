# Us, for two

A small iOS app for two people: chat, a shared calendar, widgets, games, and a pet you look after together. No subscription, no paywall, and your data lives in a Firebase project that you own.

> **Shared as is.** I deleted this app after the breakup. What's here is what I could get back, rebuilt from old logs, so some things may be missing, outdated or broken. It builds and opens in the Simulator, but I haven't tested the features, the Firebase setup or the security rules since recovering it. Check the rules yourself before putting anything private in it. I'm not planning to maintain it, so feel free to fork it and make it your own.

## Why I built this

I hated that all the couple apps were behind a paywall.

I was in a long-distance relationship, and I wanted to be connected with my partner, not just through texts but with small games and a pet we could take care of together. I wanted to shrink the distance. What held me back was having to pay someone, without even knowing whether my data would be safe. My photos and my messages would be out there.

So as a developer with zero Swift experience, I built my own app, with Claude. **Us, for two.**

The effort my partner put into our relationship made me want to build something for her, for us. I wanted her to know her efforts were not going to waste. I wanted her to feel seen. That's why I built this.

I'm putting it on GitHub so you can use it with your partner without worrying about a paywall. I joined the Apple Developer Program and used TestFlight to make the best of it.

## What's in it

- **Chat** with photos, voice and video messages, reactions, replies and search
- **A shared pet** to feed, play with, bathe and dress up
- **Games** for two, daily questions and quizzes
- **Shared calendar** that shows when you're both free, plus visit countdowns
- **Widgets** and lock screen glances, including snaps that land on your partner's home screen
- **Love notes, journal, to-dos, date ideas and memories**
- **Transit help** for the one who's travelling

### Transit

Because we were long-distance, I built in something to help her get around. It sends a notification when your stop is coming up and tells you how many stops are left, and you can share the trip so your partner can follow along. It currently supports only a few cities in Germany: Berlin, Potsdam and Chemnitz.

## Make it yours

Play with the code. Change the colours to your partner's favourite, theme it around their favourite character or F1 team, add the thing only the two of you would understand.

## Get started

Follow [SETUP.md](SETUP.md). You need a Mac with Xcode. You can try the app with sample data before setting up any backend.

## Privacy and cost, honestly

- You create your own Firebase project, so your photos and messages are stored in your account, not mine. I never see them.
- Only the two paired phones can read your shared data, enforced by the [security rules](firebase/firestore.rules). **Deploy them.**
- It is **not end-to-end encrypted**. Google hosts the data, and whoever owns the Firebase project can read it.
- Features like transit and weather send location to the public services that answer them.
- Photo storage and push notifications need Firebase's Blaze (pay-as-you-go) plan. For two people, usage should normally stay within the free quota, but set a budget alert.

## License

[MIT](LICENSE). Use it, change it, share it.

## A note to the couples out there

Show your love. Put in the effort and make it work. Don't spend all your developer experience on dollar outcomes for your company; put some of that same knowledge into building something for your partner. Let them know you see them and their efforts.

Make the most of your relationship. Fight for it. Beg for it. Give it everything you have. Only walk away when you know you tried everything, with not one drop of regret in your heart.

Unfortunately for me, maybe we were puzzle pieces that fit, but belonged to two entirely different puzzles. Life took us our own ways. A mutual end, maybe the worst kind, but that's how life is. I move forward knowing I did everything I could to save it. I want everyone out there to do the same.

---

*Dedicated to D. Life may have taken us our own ways, but I will always root for you. Wishing you nothing but the best for your future.* <3
