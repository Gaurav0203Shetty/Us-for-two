import SwiftUI

// MARK: Chat ideas: today's conversation starters, one per mood

enum ChatIdeas {
    static let moods: [(String, [String])] = [
        ("💭 Deep", [
            "What’s something you’ve changed your mind about this year?", "When do you feel most like yourself?",
            "What’s a fear you’ve never said out loud?", "What did you need more of as a kid?",
            "What does home mean to you now?", "What’s a moment you were really proud of me?",
            "What’s something you’re still healing from?", "What do you hope people say about you?",
            "When did you last cry, and why?", "What’s one thing you wish I asked you more?",
            "What part of yourself are you still getting to know?", "What do you think about right before you fall asleep?",
            "Which memory would you keep if you could only keep one?", "What’s the kindest thing you’ve done that nobody knows about?",
            "What does a good life look like to you?", "When do you feel closest to me, even from far away?",
            "What’s a belief you got from your family that you’ve kept?", "What’s something you’re scared to want?",
            "What would you tell your 15-year-old self?", "What makes you feel safe?",
            "What’s a small thing that ruins your day, and a small thing that saves it?", "How do you know when you’re really happy?",
            "What’s the hardest thing about us being apart, honestly?", "What are you most grateful for this month?",
        ]),
        ("😂 Fun", [
            "What’s the worst film you secretly love?", "If you were a snack, what would you be?",
            "What would your wrestling entrance song be?", "Which fictional world would you move to?",
            "What’s your most useless talent?", "What’s the weirdest thing you’ve googled this week?",
            "If animals could talk, which one would be the rudest?", "What’s your villain origin story?",
            "Describe your day using only emojis.", "What would you name a boat?",
            "If you had to eat one meal forever, what is it?", "What’s the most embarrassing song you know all the words to?",
            "What would your reality show be called?", "If our pet could talk, what’s the first thing it would say about us?",
            "What’s a hill you would die on?", "What’s the strangest food combo you love?",
            "If you could swap lives with a celebrity for a day, who?", "What’s your go-to karaoke song?",
            "What conspiracy theory do you kind of believe?", "Rate your day out of 10 using only a fruit.",
            "What’s the funniest thing that happened to you this week?", "If you were a ghost, who would you haunt and why?",
            "Which emoji are you today?", "What’s the most chaotic thing you’ve done on a whim?",
        ]),
        ("😏 Flirty", [
            "What did you first notice about me?", "What’s your favourite photo of me?",
            "Describe our perfect lazy morning together.", "What outfit of mine do you like most?",
            "What’s something I do that drives you crazy (in a good way)?", "When did you know you liked me?",
            "What would you do if I showed up at your door tonight?", "Which of my voice notes do you replay?",
            "What’s a date we haven’t done yet that you keep imagining?", "Tell me one thing you miss about my hands.",
            "What’s the first thing you’ll do when you see me?", "Where would you kiss me right now?",
            "What do I smell like, in your memory?", "Send me a photo of what you’re wearing right now 👀",
            "Which of my habits do you find cute?", "What’s your favourite thing I say?",
            "What would our perfect night in look like?", "If I were there now, what would we be doing?",
            "What do you daydream about when you think of me?", "What’s the most romantic thing I’ve done?",
            "Describe me in three words, no thinking.", "What should I wear on our next date?",
        ]),
        ("🏡 Future", [
            "City flat or house with a garden?", "Where should we live first when the distance ends?",
            "What does a normal Tuesday look like for us in five years?", "Which tradition do we keep from each of our families?",
            "What should our first big trip together be?", "How do we split chores, honestly?",
            "What’s one skill we should learn together?", "Dog, cat, or plants only?",
            "What’s the first thing we buy for our place?", "What do you want our weekends to feel like?",
            "Which city should we try living in for a year?", "What does our kitchen look like?",
            "How do we celebrate our anniversaries?", "What festival do we celebrate the biggest together?",
            "What’s on our bucket list for this year?", "Where do we spend the holidays?",
            "What’s one thing we should save up for?", "What would our dream Sunday be, once we live together?",
            "Which languages should our home speak?", "What’s our first road trip?",
        ]),
        ("🌍 Long distance", [
            "What’s the time-zone moment you like most in our day?", "What should we do on our next video call that we’ve never done?",
            "What would make the distance feel smaller this week?", "Which little update from my day do you like most?",
            "What should I post you in a care package?", "What do you do when you miss me the most?",
            "What’s one place in your city I have to see next visit?", "How should we count down to the next visit?",
            "What’s something we could do at exactly the same time today?", "Which of our calls was your favourite so far?",
            "What’s a song we should both listen to tonight?", "What should our next visit start with: food, sleep or a walk?",
            "What do you want to show me on a walk call?", "What’s one thing you’d change about how we talk every day?",
            "What helps you most on the hard days apart?", "Which snack from your country should I try?",
        ]),
        ("💌 Sweet", [
            "What’s one thing I did this week that you liked?", "Tell me a memory of us that makes you smile.",
            "What’s something about me you’d never change?", "Which day with me would you relive?",
            "What song makes you think of me?", "What do you love about the way I love you?",
            "When did you last feel really looked after by me?", "What’s a tiny habit of mine you secretly love?",
            "What do you want to thank me for?", "What’s your favourite way I say goodnight?",
            "What made you fall for me a little more recently?", "If you wrote me a note right now, what would it say?",
            "What’s my best quality, in your opinion?", "When do I make you laugh the most?",
        ]),
        ("🤔 Would you rather", [
            "Would you rather only whisper or only shout for a day?", "Would you rather live by the sea or in the mountains?",
            "Would you rather time-travel to the past or the future?", "Would you rather never use your phone again or never watch a film again?",
            "Would you rather always be 10 minutes late or 20 minutes early?", "Would you rather have a rewind button or a pause button?",
            "Would you rather eat only sweet or only savoury forever?", "Would you rather be famous or rich and anonymous?",
            "Would you rather fight one horse-sized duck or 100 duck-sized horses?", "Would you rather know every language or play every instrument?",
            "Would you rather have a surprise visit or a planned one you can count down to?", "Would you rather read minds or be invisible?",
            "Would you rather have a cabin in the woods or a flat by the beach?", "Would you rather lose your sense of taste or smell?",
            "Would you rather be able to teleport or to fly?", "Would you rather relive one day forever or skip a year?",
            "Would you rather only text or only call for a month?", "Would you rather give up coffee or chocolate?",
        ]),
        ("🎲 Random", [
            "What’s on your desk right now?", "What did you have for lunch, and rate it.", "What’s the last photo you took?",
            "What’s the best thing you’ve watched lately?", "What are you procrastinating on?", "What’s the weather doing there?",
            "What’s your current phone wallpaper?", "What’s one thing you bought recently that you love?",
            "What’s the last thing that made you laugh out loud?", "What’s playing in your headphones right now?",
            "Who’s the last person you texted besides me?", "What’s your plan for tonight?",
            "What smell reminds you of home?", "What’s your comfort show at the moment?",
            "What’s the best thing you ate this week?", "Send a photo of the view from where you are.",
        ]),
    ]

    /// Same pick for both phones on a given day; `shuffle` moves along the list.
    static func pick(_ list: [String], shuffle: Int, _ d: Date = .now) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!   // same ideas on both phones, whatever their time zones
        let day = utc.ordinality(of: .day, in: .era, for: d) ?? 0
        return list[(day * 3 + shuffle) % list.count]
    }
}

struct ChatIdeasSheet: View {
    let use: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shuffle = 0

    var body: some View {
        NavigationStack {
            List {
                ForEach(ChatIdeas.moods, id: \.0) { mood, list in
                    Section(mood) {
                        ForEach(0..<3, id: \.self) { i in
                            let idea = ChatIdeas.pick(list, shuffle: shuffle * 3 + i)
                            Button { use(idea); dismiss() } label: { Text(idea).foregroundColor(.usInk) }
                        }
                    }
                }
            }
            .navigationTitle("Something to talk about").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { shuffle += 1 } label: { Image(systemName: "shuffle") }.accessibilityLabel("Shuffle")
                }
            }
        }
        .presentationDetents([.large])
        .tint(.usTint)
    }
}

// MARK: Questionnaires: answer privately, compare once you've both finished

struct Quiz: Identifiable {
    let id: String
    let title: String
    var mirrored = false             // Me / You / Both: the other phone's "Me" means "You" here
    let questions: [(String, [String])]

    /// Two questions at a time; each round is answered, then compared, on its own.
    static let perRound = 2
    var rounds: Int { questions.count / Self.perRound }
    func key(_ r: Int) -> String { "quiz-\(id)-r\(r)" }
    func round(_ r: Int) -> [(String, [String])] { Array(questions[r * Self.perRound ..< (r + 1) * Self.perRound]) }

    static let all = [
        Quiz(id: "this-or-that", title: "☕️ This or that", questions: [
            ("Coffee or Tea?", ["Coffee", "Tea"]),
            ("Film or Game?", ["Film", "Game"]),
            ("Beach or City?", ["Beach", "City"]),
            ("Pizza or Sushi?", ["Pizza", "Sushi"]),
            ("Snow or Sun?", ["Snow", "Sun"]),
            ("Voice notes or Typing?", ["Voice notes", "Typing"]),
            ("Sleep in or Up early?", ["Sleep in", "Up early"]),
            ("Live gig or Headphones at home?", ["Live gig", "Headphones at home"]),
            ("Ice cream or Cake?", ["Ice cream", "Cake"]),
            ("Train or Plane?", ["Train", "Plane"]),
            ("Paper books or Kindle?", ["Paper books", "Kindle"]),
            ("Dog or Cat?", ["Dog", "Cat"]),
            ("Sweet breakfast or Savoury breakfast?", ["Sweet breakfast", "Savoury breakfast"]),
            ("Autumn or Spring?", ["Autumn", "Spring"]),
            ("Long walk or Long bath?", ["Long walk", "Long bath"]),
            ("Selfies or Scenery photos?", ["Selfies", "Scenery photos"]),
            ("Rewatch a favourite or Something new?", ["Rewatch a favourite", "Something new"]),
            ("Big group or Just us?", ["Big group", "Just us"]),
            ("Mountains or Sea?", ["Mountains", "Sea"]),
            ("Early bird or Night owl?", ["Early bird", "Night owl"]),
            ("Texting or Calling?", ["Texting", "Calling"]),
            ("Cook or Order in?", ["Cook", "Order in"]),
            ("Sneakers or Sandals?", ["Sneakers", "Sandals"]),
            ("Window seat or Aisle seat?", ["Window seat", "Aisle seat"]),
            ("Spicy or Mild?", ["Spicy", "Mild"]),
            ("Chocolate or Vanilla?", ["Chocolate", "Vanilla"]),
            ("Fries or Rice?", ["Fries", "Rice"]),
            ("Board games or Video games?", ["Board games", "Video games"]),
            ("Sunrise or Sunset?", ["Sunrise", "Sunset"]),
            ("Road trip or Flight?", ["Road trip", "Flight"]),
            ("Hoodie or Jacket?", ["Hoodie", "Jacket"]),
            ("Plan everything or Go with the flow?", ["Plan everything", "Go with the flow"]),
            ("Podcast or Music?", ["Podcast", "Music"]),
            ("Museum or Theme park?", ["Museum", "Theme park"]),
            ("Breakfast date or Dinner date?", ["Breakfast date", "Dinner date"]),
            ("Cuddle or Space while sleeping?", ["Cuddle", "Space while sleeping"]),
            ("Handwritten letter or Long voice note?", ["Handwritten letter", "Long voice note"]),
            ("Comedy or Horror?", ["Comedy", "Horror"]),
            ("Fancy restaurant or Street food?", ["Fancy restaurant", "Street food"]),
            ("Rain or Thunderstorm?", ["Rain", "Thunderstorm"]),
        ]),
        Quiz(id: "would-you-rather", title: "🤔 Would you rather", questions: [
            ("Would you rather…", ["Only text", "Only video call"]),
            ("Would you rather…", ["Live by the sea", "Live in the mountains"]),
            ("Would you rather…", ["See each other every weekend for a day", "Once a month for a week"]),
            ("Would you rather…", ["Time-travel to the past", "Time-travel to the future"]),
            ("Would you rather…", ["Be always 10 min late", "Always 20 min early"]),
            ("Would you rather…", ["Have a rewind button", "Have a pause button"]),
            ("Would you rather…", ["Never use social media", "Never watch films"]),
            ("Would you rather…", ["Speak every language", "Play every instrument"]),
            ("Would you rather…", ["Live without music", "Live without films"]),
            ("Would you rather…", ["Know how we met in a past life", "Know how our story ends"]),
            ("Would you rather…", ["Fight one horse-sized duck", "100 duck-sized horses"]),
            ("Would you rather…", ["Read minds", "Be invisible"]),
            ("Would you rather…", ["Cook every meal", "Wash every dish"]),
            ("Would you rather…", ["Never be cold", "Never be hot"]),
            ("Would you rather…", ["Have a cat that talks", "A dog that sings"]),
            ("Would you rather…", ["Give up coffee", "Give up chocolate"]),
            ("Would you rather…", ["Teleport to me once a week", "Talk anytime but never visit"]),
            ("Would you rather…", ["Have a big wedding", "A tiny secret one"]),
            ("Would you rather…", ["Live by the sea", "Live in the mountains"]),
            ("Would you rather…", ["Be famous", "Be rich and unknown"]),
            ("Would you rather…", ["Always say what you think", "Never speak again"]),
            ("Would you rather…", ["Relive our first date", "Skip to our next one"]),
            ("Would you rather…", ["Be stuck in a lift with me", "On a desert island with me"]),
            ("Would you rather…", ["Only eat sweet", "Only eat savoury"]),
            ("Would you rather…", ["Have no phone for a week", "No sleep for a night"]),
            ("Would you rather…", ["Win a trip for two", "Win money for one"]),
            ("Would you rather…", ["Have a song written about you", "A painting of you"]),
            ("Would you rather…", ["Always know the time", "Always know the way"]),
            ("Would you rather…", ["Live in a treehouse", "A houseboat"]),
            ("Would you rather…", ["Be a morning person", "A night person"]),
            ("Would you rather…", ["Have a personal chef", "A personal driver"]),
            ("Would you rather…", ["Lose your keys daily", "Lose your phone weekly"]),
            ("Would you rather…", ["Spend a day in my shoes", "Let me spend a day in yours"]),
            ("Would you rather…", ["Eat only pizza", "Only pasta forever"]),
            ("Would you rather…", ["Have one 3-hour call", "Six 30-minute calls"]),
            ("Would you rather…", ["Get a surprise visit", "A surprise parcel"]),
            ("Would you rather…", ["Travel the world alone", "Stay home together"]),
            ("Would you rather…", ["Go back to school", "Never study again"]),
            ("Would you rather…", ["Live where there are no trains", "Where there are no cafés"]),
            ("Would you rather…", ["Hear my thoughts for a day", "Let me hear yours"]),
        ]),
        Quiz(id: "most-likely", title: "👀 Who’s more likely to", mirrored: true, questions: [
            ("Who’s more likely to fall asleep during a film?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to cry at a movie?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to forget an anniversary?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to get lost with GPS on?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to eat the last slice?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to start a dance party?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to plan a surprise?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to burn the toast?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to say ‘I love you’ first on a call?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to overpack?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to lose their phone at home?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to win an argument?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to apologise first?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to send a meme at 3am?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to talk to strangers?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to adopt a pet on a whim?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to laugh at the wrong time?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to spend too much on food?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to be late to a call?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to remember small details?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to cry at a wedding?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to binge a whole series in a day?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to make the first move?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to get hangry?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to fall for a scam ad?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to sing in the shower?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to text back instantly?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to leave dishes for tomorrow?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to take a hundred photos?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to become famous someday?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to quit their job to travel?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to forget where they parked?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to snore?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to steal the blanket?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to plan the next visit?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to cook something fancy?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to get a tattoo?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to start a fight about nothing?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to say ‘I’m fine’ when they’re not?", ["Me", "You", "Both of us"]),
            ("Who’s more likely to book tickets without checking?", ["Me", "You", "Both of us"]),
        ]),
        Quiz(id: "love-languages", title: "💞 How we love", questions: [
            ("I feel most loved when you…", ["Say it", "Do something for me", "Give me a little gift", "Spend time with me", "Touch me"]),
            ("After a bad day I want…", ["Kind words", "Help with stuff", "A surprise", "A long call", "A hug"]),
            ("Best long-distance surprise", ["A letter", "Food delivered", "A parcel", "A random video call", "Seeing you sooner"]),
            ("I show love mostly by…", ["Saying it", "Doing things", "Giving things", "Making time", "Being close"]),
            ("What hurts most is…", ["Harsh words", "Not helping", "Forgetting dates", "Being distracted", "Distance in bed"]),
            ("Best compliment is about my…", ["Looks", "Mind", "Kindness", "Effort", "Humour"]),
            ("A perfect gift is…", ["Thoughtful and small", "Something I need", "An experience", "Handmade", "Nothing, just you"]),
            ("When we meet, first I want…", ["Your voice", "A long hug", "To eat together", "To sit close", "To talk all night"]),
            ("Good-morning text or call?", ["Text", "Call", "Voice note", "Both", "Neither"]),
            ("I feel closest when we…", ["Talk deep", "Laugh a lot", "Do nothing together", "Plan the future", "Flirt"]),
            ("A small thing that means a lot", ["Remembering details", "Checking in", "Sending songs", "Saying sorry first", "Making me laugh"]),
            ("When stressed, help me by…", ["Listening", "Fixing it", "Distracting me", "Leaving me be", "Reassuring me"]),
            ("Anniversary plans", ["Big gesture", "Quiet day", "Trip", "Letter", "Don’t mind"]),
            ("How often ‘I love you’?", ["Every day", "Every call", "When it’s felt", "All the time"]),
            ("What makes distance easier?", ["Routine calls", "Surprises", "Plans to meet", "Sharing little moments"]),
            ("I miss most…", ["Your voice in person", "Your smell", "Holding hands", "Doing nothing together"]),
            ("Words I love hearing", ["I’m proud of you", "I miss you", "You’re beautiful", "I’m here"]),
            ("Acts I love", ["Making me food", "Booking things", "Fixing stuff", "Remembering little things"]),
            ("Gifts I love", ["Flowers", "Snacks", "Books", "Clothes", "Jewellery"]),
            ("Time I love", ["Calls", "Watching together", "Long walks", "Lazy mornings"]),
            ("Touch I love", ["Hugs", "Hand-holding", "Head scratches", "Kisses"]),
            ("Public affection", ["Love it", "A little", "Not much"]),
            ("Pet names", ["Love them", "One or two", "No thanks"]),
            ("Love letters", ["Write them", "Read them", "Both"]),
            ("Surprise or planned?", ["Surprise", "Planned"]),
            ("Who says sorry first?", ["Me", "You", "Whoever was wrong"]),
            ("Best way to say goodnight", ["Call", "Voice note", "Text", "Fall asleep on call"]),
            ("Jealousy is…", ["Cute sometimes", "A red flag", "Normal", "Never ok"]),
            ("Space when apart", ["Need lots", "Some", "Very little"]),
            ("Feeling secure needs…", ["Words", "Consistency", "Plans", "Honesty"]),
        ]),
        Quiz(id: "communication", title: "📞 How we talk", questions: [
            ("Ideal call length", ["10 minutes", "Half an hour", "Hours", "Falls asleep on call"]),
            ("When upset I need…", ["Talk right away", "Some space first", "A distraction", "To write it down"]),
            ("Good-morning text", ["Every day", "When it happens", "Not needed"]),
            ("Late reply means…", ["Busy, all fine", "Something’s up", "I overthink it"]),
            ("Best way to fix a fight", ["Call", "Voice note", "Long text", "Wait till we’re together"]),
            ("How often to video call", ["Daily", "Few times a week", "Weekends", "Whenever"]),
            ("Bad news: how?", ["Straight away", "When we can talk", "In person if possible"]),
            ("Texting through the day", ["Constant", "A few check-ins", "Only when it matters"]),
            ("Sharing locations", ["Always on", "When travelling", "Rarely"]),
            ("If I go quiet, you should…", ["Ask what’s wrong", "Give me time", "Send something sweet"]),
            ("Talking about feelings is…", ["Easy for me", "Hard but I try", "Easier in writing"]),
            ("Time zones: who adjusts?", ["Me", "You", "Take turns", "Find the overlap"]),
            ("Rants: advice?", ["Yes, solve it", "No, just listen", "Ask me first"]),
            ("Voice notes", ["Love them", "Short ones only", "Not really"]),
            ("Going to sleep angry", ["Never", "Sometimes ok", "Sleep on it"]),
            ("Apologies should be…", ["Said out loud", "Shown in actions", "Both"]),
            ("Read receipts", ["On", "Off", "Don’t care"]),
            ("Phone during calls", ["Never", "Sometimes", "Multitasker"]),
            ("Good-night ritual", ["Call", "Text", "Both"]),
            ("Talking about exes", ["Fine", "Rarely", "Never"]),
            ("Posting about us", ["Lots", "Some", "Private"]),
            ("Sharing passwords", ["Yes", "Some", "No"]),
            ("Checking in when out", ["Always", "Sometimes", "Not needed"]),
            ("Hard talks", ["Video", "Call", "Text", "In person only"]),
            ("Response time expected", ["Minutes", "Hours", "Whenever"]),
            ("Sending memes", ["Constantly", "Sometimes", "Rarely"]),
            ("Planning calls", ["Scheduled", "Spontaneous"]),
            ("Arguments mostly about", ["Time", "Attention", "Jealousy", "Plans"]),
            ("Feedback style", ["Direct", "Gentle", "Sandwich it"]),
            ("Silent treatment is…", ["Never ok", "Sometimes needed"]),
        ]),
        Quiz(id: "future", title: "🏡 Our future", questions: [
            ("Where we live", ["Your city", "My city", "Somewhere new", "Anywhere together"]),
            ("Home", ["Flat in the city", "House with garden", "Something tiny and cosy"]),
            ("Pets", ["Dog", "Cat", "Both", "Plants only"]),
            ("Money", ["All shared", "Some shared", "Separate"]),
            ("Wedding", ["Big party", "Small and close", "Elope", "Not fussed"]),
            ("Kids", ["Yes", "Maybe later", "No", "Not sure yet"]),
            ("Close the distance by", ["Within a year", "1–2 years", "When studies end", "Let’s plan it"]),
            ("Who cooks?", ["Me", "You", "Together", "Takeaway, obviously"]),
            ("Weekends will be…", ["Adventures", "Lazy at home", "Friends over", "A mix"]),
            ("Holidays", ["Same place every year", "Somewhere new each time", "Visiting family"]),
            ("Car?", ["Yes", "Bikes and trains", "Whatever’s practical"]),
            ("Our home style", ["Minimal", "Cosy and full", "Plants everywhere", "Colourful"]),
            ("Big city or small town?", ["Big city", "Small town", "Near nature", "Undecided"]),
            ("Sunday mornings", ["Long breakfast", "Gym or a run", "Sleep", "Market"]),
            ("Retire…", ["By the sea", "In the mountains", "Near family", "Travelling"]),
            ("One thing we must own", ["Big bed", "Good coffee machine", "Piano", "A huge sofa"]),
            ("Languages at home", ["Mine", "Yours", "Both", "A new one together"]),
            ("Festivals we celebrate", ["Mine", "Yours", "All of them"]),
            ("Separate bathrooms?", ["Must", "Nice to have", "No need"]),
            ("Who handles bills?", ["Me", "You", "Shared app", "Whoever remembers"]),
            ("Work from home?", ["Both", "One of us", "Neither"]),
            ("How many kids, if any?", ["One", "Two", "Three+", "None"]),
            ("Live with family?", ["Never", "For a while", "Yes"]),
            ("Sleep schedule", ["Same time", "Whatever works"]),
            ("Dream trip together", ["Japan", "Iceland", "South America", "Big road trip"]),
            ("Savings goal first", ["Home", "Travel", "Wedding", "Emergency fund"]),
            ("Who picks the furniture?", ["Me", "You", "Together", "IKEA decides"]),
            ("First big purchase", ["Bed", "Car", "Trip", "Sofa"]),
            ("Garden", ["Veggies", "Flowers", "Lawn", "No garden"]),
            ("How often see friends?", ["Weekly", "Monthly", "When it happens"]),
        ]),
        Quiz(id: "dates", title: "🌙 Date nights", questions: [
            ("Perfect date", ["Fancy dinner", "Picnic", "Cooking at home", "Adventure"]),
            ("Long-distance date", ["Watch the same film", "Cook the same recipe", "Play a game", "Just talk for hours"]),
            ("Dress code", ["Dressed up", "Comfy", "Matching pyjamas"]),
            ("Who plans", ["Me", "You", "Take turns", "Spontaneous"]),
            ("End of the night", ["Dessert", "Walk", "Cuddles", "Talk till 3am"]),
            ("Film genre", ["Romance", "Horror", "Comedy", "Animated"]),
            ("Dream date abroad", ["Paris café", "Tokyo nights", "Beach in Goa", "Alps cabin"]),
            ("Rainy day date", ["Museum", "Board games", "Bake something", "Stay in bed"]),
            ("Food on dates", ["Try something new", "Our usual place", "Street food", "Home-cooked"]),
            ("Music on the way", ["Our playlist", "Your music", "My music", "Talk instead"]),
            ("First thing next visit", ["Big meal", "Sightseeing", "Nothing, just be", "Meet friends"]),
            ("Photos on dates", ["Lots", "A few", "None, be present"]),
            ("Sunset or sunrise?", ["Sunset", "Sunrise", "Both, no sleep"]),
            ("Surprise dates?", ["Love them", "Tell me the dress code", "Plan together"]),
            ("Cheap date idea", ["Park walk", "Library", "Cook-off", "Stargazing"]),
            ("Activity date", ["Bowling", "Climbing", "Dancing", "Escape room"]),
            ("Video date game", ["Quiz", "Pictionary", "Online chess", "Guess the song"]),
            ("Virtual outing", ["Museum online", "Live zoo cam", "Street View travel"]),
            ("Same-time activity", ["Workout", "Paint", "Read the same book", "Puzzle"]),
            ("Order each other food?", ["Yes, surprise me", "Only my favourites", "No"]),
            ("Date length on a call", ["1 hour", "2 hours", "Till we sleep"]),
            ("Best season for dates", ["Winter", "Spring", "Summer", "Autumn"]),
            ("Late-night snack", ["Maggi", "Chips", "Ice cream", "Toast"]),
            ("Night drink", ["Wine", "Cocktail", "Mocktail", "Chai"]),
            ("Outdoor date", ["Hike", "Lake", "Market", "Botanical garden"]),
            ("Film at home or cinema?", ["Home", "Cinema"]),
            ("Double date?", ["Love it", "Sometimes", "Just us"]),
            ("Theme night", ["90s night", "Bollywood night", "Karaoke", "Spa night"]),
            ("Best gift on a date", ["Flowers", "Letter", "Playlist", "Snacks"]),
            ("Dream weekend away", ["Cabin", "City break", "Beach", "Road trip"]),
        ]),
        Quiz(id: "deep", title: "💭 Deep", questions: [
            ("What matters most in a partner?", ["Kindness", "Honesty", "Humour", "Ambition"]),
            ("When I’m sad I mostly…", ["Talk", "Go quiet", "Keep busy", "Sleep"]),
            ("Biggest fear about distance", ["Drifting apart", "Missing moments", "Jealousy", "Never closing the gap"]),
            ("What do you value more?", ["Freedom", "Security"]),
            ("My love feels strongest when…", ["We’re apart", "We’re together", "We’re planning", "We’re laughing"]),
            ("Childhood was mostly…", ["Happy", "Complicated", "Lonely", "Busy"]),
            ("Who do you go to first with news?", ["Partner", "Family", "Best friend", "Nobody"]),
            ("Success means…", ["Money", "Peace", "Love", "Making a mark"]),
            ("How do you handle change?", ["Love it", "Slowly", "Hate it"]),
            ("Most important in a home", ["Calm", "Laughter", "Order", "Warmth"]),
            ("Forgiving is…", ["Easy", "Hard", "Depends"]),
            ("Faith or spirituality is…", ["Central", "Somewhat", "Not for me"]),
            ("What scares you more?", ["Failure", "Regret"]),
            ("Ideal life pace", ["Fast", "Steady", "Slow"]),
            ("What do you need after a fight?", ["Talk", "Hug", "Time", "Food"]),
            ("How do you recharge?", ["Alone", "With people", "Outdoors", "Sleep"]),
            ("Would you move countries for love?", ["Yes", "Maybe", "No"]),
            ("What would you change about your past?", ["Nothing", "A decision", "A relationship", "How I treated myself"]),
            ("Family closeness", ["Very close", "Close", "Some distance"]),
            ("What drains you most?", ["People", "Work", "Uncertainty", "Mess"]),
            ("Proudest of…", ["Career", "Character", "Relationships", "Getting through things"]),
            ("Love is mostly…", ["A feeling", "A choice", "Both"]),
            ("Trust once broken…", ["Can heal", "Rarely heals", "Never fully"]),
            ("How do you show you’re upset?", ["Say it", "Go quiet", "Get busy", "Joke"]),
            ("Biggest life goal", ["Family", "Career", "Adventure", "Peace"]),
            ("Money personality", ["Saver", "Spender", "Balanced"]),
            ("Do you believe in ‘the one’?", ["Yes", "No", "We make it"]),
            ("What makes you feel safe?", ["Words", "Presence", "Plans", "Routine"]),
            ("Who are you at a party?", ["Centre", "Corner", "Kitchen", "Left early"]),
            ("Best age so far", ["Childhood", "Teens", "Now", "Still to come"]),
        ]),
        Quiz(id: "spicy", title: "🌶️ Spicy", questions: [
            ("Best time of day", ["Morning", "Afternoon", "Night", "Whenever"]),
            ("Long-distance spice", ["Flirty texts", "Voice notes", "Photos", "Video calls"]),
            ("Turn-on", ["Words", "Looks", "Touch", "Anticipation"]),
            ("Try something new?", ["Yes, please", "Maybe, talk first", "Happy as we are"]),
            ("First thing when we meet", ["Kiss at the station", "Straight home", "Food first, then…", "Can’t say here 😈"]),
            ("Who makes the first move?", ["Me", "You", "Depends on the mood"]),
            ("Lights", ["On", "Off", "Candles"]),
            ("Outfits", ["Yes", "Sometimes", "Not my thing"]),
            ("Teasing over text", ["Love it", "A little", "Save it for in person"]),
            ("Favourite place to be kissed", ["Lips", "Neck", "Forehead", "Secret"]),
            ("Pace", ["Slow", "Not slow", "Both"]),
            ("Talk during?", ["Yes", "A little", "No"]),
            ("Morning after", ["Breakfast in bed", "Round two", "Cuddle and sleep"]),
            ("Role-play", ["Yes", "Curious", "No"]),
            ("Our chemistry", ["Hot", "Very hot", "Call the fire brigade"]),
            ("One word for us", ["Cute", "Wild", "Soft", "Electric"]),
            ("Best kind of kiss", ["Slow", "Surprise", "Forehead", "Long goodbye"]),
            ("Flirting style", ["Words", "Eye contact", "Touch", "Teasing"]),
            ("Cuddling position", ["Big spoon", "Little spoon", "Face to face"]),
            ("Love notes", ["Sweet", "Spicy", "Both"]),
            ("Most attractive trait", ["Confidence", "Voice", "Smile", "Hands"]),
            ("Massages", ["Give", "Receive", "Both"]),
            ("Music for the mood", ["Slow R&B", "Silence", "Our playlist"]),
            ("Location", ["Bedroom", "Anywhere", "Somewhere new"]),
            ("Toys", ["Yes", "Curious", "No"]),
            ("Dirty talk on a call", ["Yes", "Shy but yes", "Not really"]),
            ("Shower together", ["Yes", "Too hot", "Bath instead"]),
            ("Sexiest look on me", ["Dressed up", "Hoodie", "Nothing", "Pyjamas"]),
            ("Time between visits feels", ["Torture", "Builds it up", "Fine"]),
            ("Rate the last kiss", ["Good", "Great", "Unforgettable"]),
        ]),
    ]
}

struct QuizListScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List(Quiz.all) { q in
            NavigationLink { QuizScreen(quiz: q) } label: {
                HStack {
                    Text(q.title)
                    Spacer()
                    let done = (0..<q.rounds).filter { model.answers[q.key($0)] != nil }.count
                    Text(done == q.rounds ? "All done" : "\(done)/\(q.rounds) rounds").font(.footnote).foregroundColor(.usInk2)
                }
            }
        }
        .navigationTitle("Quizzes")
    }
}

struct QuizScreen: View {
    @EnvironmentObject var model: AppModel
    let quiz: Quiz
    @State private var picks: [Int: Int] = [:]      // question in this round → option
    @State private var theirs: [Int: [Int]] = [:]   // round → their picks, once both answered

    private var partner: Person { model.who.partner }
    private func mine(_ r: Int) -> [Int]? { model.answers[quiz.key(r)].flatMap { try? JSONDecoder().decode([Int].self, from: Data($0.utf8)) } }
    private var next: Int? { (0..<quiz.rounds).first { mine($0) == nil } }
    private var answered: [Int] { (0..<quiz.rounds).filter { mine($0) != nil }.reversed() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let n = next { ask(n) } else { Text("You’ve done every round 🎉").font(.screenTitle) }
                ForEach(answered, id: \.self) { r in results(r) }
            }
            .padding(24)
        }
        .foregroundColor(.usInk)
        .background(Color.usBg.ignoresSafeArea())
        .navigationTitle(quiz.title).navigationBarTitleDisplayMode(.inline)
        .task {   // keeps checking while open, so their answers appear as soon as they're in
            while !Task.isCancelled { await loadTheirs(); try? await Task.sleep(nanoseconds: 5_000_000_000) }
        }
    }

    private func ask(_ n: Int) -> some View {
        let round = quiz.round(n)
        return VStack(alignment: .leading, spacing: 18) {
            Text("Round \(n + 1) of \(quiz.rounds)").font(.footnote.weight(.semibold)).foregroundColor(.usInk2)
            ForEach(round.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 10) {
                    Text(round[i].0).font(.feeling)
                    ForEach(round[i].1.indices, id: \.self) { o in
                        ChoiceRow(title: round[i].1[o], detail: "", selected: picks[i] == o) { picks[i] = o }
                    }
                }
            }
            PrimaryButton("Share answers") { submit(n) }
                .disabled(picks.count < round.count).opacity(picks.count < round.count ? 0.45 : 1)
            Text("\(partner.name) only sees your answers after answering this round too.").font(.footnote).foregroundColor(.usInk2)
        }
    }

    /// "Who's more likely" answers are Me / You / Both from each phone's side: flip theirs into mine.
    private func fromMySide(_ o: Int) -> Int { quiz.mirrored && o < 2 ? 1 - o : o }
    private func label(_ r: Int, _ i: Int, _ o: Int) -> String {
        quiz.mirrored ? ["you", partner.name, "both of you"][o] : quiz.round(r)[i].1[o]
    }

    private func results(_ r: Int) -> some View {
        let round = quiz.round(r), mineR = mine(r) ?? [], theirsR = theirs[r]?.map(fromMySide)
        let same = theirsR.map { t in zip(mineR, t).filter { $0 == $1 }.count }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Round \(r + 1)").font(.headline)
                Spacer()
                if let same { Text("Same on \(same) of \(round.count)\(same == round.count ? " 💞" : "")").font(.subheadline).foregroundColor(.usInk2) }
            }
            ForEach(round.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 4) {
                    Text(round[i].0).font(.subheadline.weight(.semibold))
                    HStack {
                        Text("You: \(i < mineR.count ? label(r, i, mineR[i]) : "–")").foregroundColor(model.who.ink)
                        Spacer()
                        if let theirsR, i < theirsR.count {
                            Text("\(partner.name): \(label(r, i, theirsR[i]))").foregroundColor(partner.ink)
                            if theirsR[i] == mineR[i] { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                        } else {
                            Text("Waiting for \(partner.name)").foregroundColor(.usInk2)
                        }
                    }
                    .font(.subheadline)
                }
            }
        }
        .padding(16)
        .background(Color.usSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func submit(_ n: Int) {
        let answers = quiz.round(n).indices.map { picks[$0] ?? 0 }
        let json = String(data: (try? JSONEncoder().encode(answers)) ?? Data(), encoding: .utf8) ?? "[]"
        model.answers[quiz.key(n)] = json
        picks = [:]
        Task {
            await (Sync.shared.backend as? FirebaseSync)?.answer(quiz.key(n), json, notify: .quiz("\(quiz.title) · round \(n + 1)"))
            await loadTheirs()
        }
    }

    private func loadTheirs() async {
        for r in answered where theirs[r] == nil {
            if !Sync.isConfigured { theirs[r] = quiz.round(r).map { _ in 0 }; continue }   // demo partner picks the first option
            if let s = await (Sync.shared.backend as? FirebaseSync)?.partnerAnswer(quiz.key(r)),
               let t = try? JSONDecoder().decode([Int].self, from: Data(s.utf8)) { theirs[r] = t }
        }
    }
}
