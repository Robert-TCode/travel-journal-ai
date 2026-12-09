# Travel Journal AI

A travel journal for iPhone that understands your memories on device.

You capture a moment in a tap or two: a note, a photo or a video taken right then, a voice note. The app saves it right away. Then Apple's
on-device model quietly tags it, so later you can find it by asking in plain words: *"the black ice cream"*,
*"best views from my Norway trip"*.

> A learning project about AI inside iOS apps: on-device, cloud and the line between them.
> Work in progress. The numbers below are real measurements, not claims.

<table>
  <tr>
    <td width="25%"><img src="docs/screenshots/trips.png" alt="Trips: each trip a card in the colour of its sky, with its top tags"></td>
    <td width="25%"><img src="docs/screenshots/trip-ongoing.png" alt="An ongoing trip: a day-by-day timeline with tags, and the capture dock"></td>
    <td width="25%"><img src="docs/screenshots/trip-recap.png" alt="A recap written on device: a title and a sentence, day names, named moments and a few stars over the timeline"></td>
    <td width="25%"><img src="docs/screenshots/memory.png" alt="A stacked moment opened as a carousel: the memory's photo, voice note, place and tags"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Trips</b>, coloured by their sky</sub></td>
    <td align="center"><sub><b>Capture</b> in one or two taps</sub></td>
    <td align="center"><sub><b>Recap</b> and moments, written on device</sub></td>
    <td align="center"><sub><b>A moment</b>, swiped through</sub></td>
  </tr>
</table>

<sub>Screenshots use a demo journal: my own photos and videos from Japan, notes written for the demo, and everything
else (tags, mood, places, landmarks, recap) produced by the app on the phone.</sub>

## How it uses AI

| When | What happens | Model | Leaves the phone? |
|---|---|---|---|
| After every save | Tags, mood, landmark and search categories for the note, photos, video frames and voice | On-device `SystemLanguageModel` | No |
| You search | The model queries Spotlight with a tool, then picks among the memories found | On device (Claude in Debug) | No |
| You end a trip | A title and a sentence, day names, short names for stacked moments and a few stars, over your own words | On device, or Private Cloud Compute when entitled | Only for PCC, and the screen says so |
| You ask about a memory | World knowledge about a place or dish ("why is this ice cream black?") | Claude, through a key-holding relay | Yes, on request, marked as Claude's |

Everything else is plain code: date, GPS, place name, weather and nearby places are looked up deterministically and
handed to the model as facts.

## Apple technologies

| | Used for |
|---|---|
| **Foundation Models** | `@Generable` guided generation, dynamic schemas, image attachments, tool calling, streaming, token usage |
| **Private Cloud Compute** | The larger server model for recaps, behind the same `LanguageModelSession` |
| **Core Spotlight** + `SpotlightSearchTool` | Local RAG: the model searches the app's own index |
| **Speech** | On-device transcription of voice notes and of what is said in videos |
| **AVFoundation** | Recording, playback, video keyframes |
| **MapKit** | Reverse geocoding and nearby points of interest, the candidates the model may pick a landmark from |
| **Core Location** | Where each memory was captured |
| **SwiftData** | The journal, with an indexing status so unfinished work survives a kill |
| **PhotoKit** | Add-only copies of what's captured to the photo library |
| **SwiftUI** + Swift 6 | The whole UI, strict concurrency throughout |
| **Swift Testing** | ~290 tests across Domain, DataLayer and Presentation |

## What I learned from Apple's material

The sessions I built from, and the lesson each one turned into in code:

- [Meet the Foundation Models framework](https://developer.apple.com/videos/play/wwdc2025/286/): the on-device model
  is for extraction and tagging, not for facts. Facts come from code and are given to it.
- [Deep dive into the Foundation Models framework](https://developer.apple.com/videos/play/wwdc2025/301/): guided
  generation makes structure a guarantee, and properties are generated in order, so order is part of the prompt.
  Dynamic schemas let the landmark be only one of the places MapKit found.
- [Explore prompt design and safety](https://developer.apple.com/videos/play/wwdc2025/248/): instructions for
  behaviour, the user's words only in the prompt; and guardrails are real. In the simulator the on-device recap of the demo
  Japan trip was declined as unsafe, while on the iPhone it passed every time: the app treats a refusal like any
  other error, and model behaviour is checked on the device.
- [What's new in Foundation Models](https://developer.apple.com/videos/play/wwdc2026/241/): one `LanguageModel`
  protocol for on-device, PCC and third-party models, which is what makes the model switch a one-line routing decision.
- [Bring an LLM provider](https://developer.apple.com/videos/play/wwdc2026/339/): Claude behind the same session
  type, with the API key kept server-side.
- [Human Interface Guidelines: Generative AI](https://developer.apple.com/design/human-interface-guidelines/generative-ai):
  the AI speaks only when asked, says where your words go before they go, and marks what it wrote.

## Principles

- **Save first, enrich after.** Saving never waits for a model. Tags arrive afterwards. If the model fails, the
  memory is still there, and indexing is retried on the next launch.
- **Capture silently, answer on demand.** The app never replies to what you write. AI only speaks when you ask.
- **Facts come from code, judgement from the model.** Date, place, weather and nearby landmarks are looked up by code
  and given to the model as context. The model only picks from what it sees and what it was given.
- **On device by default.** Nothing goes to a cloud model unless you ask for it, and the UI says so.

## The app

Three screens. **Trips** lists every trip as a card in the sky it saw most; a long press deletes one, with its
memories and files. A **trip** is a timeline: a day at a time, round photos, your words as quotes, and memories of one
moment shown as one stack. A **memory** shows
one capture with its tags, note and voice note, all editable. Search is a sheet over all trips, reachable from Trips
and from the trip you're on. With a trip under way, the app opens straight into it, scrolled to today.

## Capturing a memory

The ongoing trip has a capture dock at the bottom: a "What happened?" field, **Photo**, **Video**, and a **Voice**
button you hold to record (release keeps it, slide away cancels). Photos and videos are taken live, never imported,
and also copied to your photo library like the Camera app does. With nothing typed, a capture is saved the moment it's
taken. Once you've started typing, captures join that note and Save stores them together; ✕ on one splits it off as a
memory of its own. A video's own sound is transcribed. A note or a voice note can be added to a photo later, from its
memory screen. Ending the trip saves whatever is still in the dock first.

## How an entry gets indexed

```mermaid
flowchart LR
    A[Save<br/>note · photo · video · voice] --> B[(SwiftData<br/>status: pending)]
    B --> C[Context from code<br/>place · weather · day phase<br/>nearby landmarks]
    C --> D[On-device model<br/>guided generation]
    D --> E[(Entry<br/>tags · mood · landmark)]
    D -. busy or not ready .-> B
```

- **Guided generation with a dynamic schema.** The output schema is built per entry. The landmark is an `anyOf` of
  the places MapKit actually found nearby (plus `none`), so the model can't invent one. Mood is only asked for when
  there is a written note.
- **Voice notes** are transcribed on device with Speech. The audio is the memory; the transcript is for search.
- **Videos** are tagged from three keyframes and from what is said in them. The sound is read straight from the video
  and transcribed on device, then given to the model in its own `<video_speech>` block: context for tags, never a
  source of mood, since other people may be talking.
- **Errors are translated into a retry policy** in the Domain layer: "the model is busy" leaves the entry pending,
  "this note is too long" or "unsupported language" marks it failed and the UI says why.
- **Tags stream in live** while you stay on the screen. Partial results live in memory only; the store is written
  once, with the finished index.
- **Categories for search.** Besides specific tags, the model picks up to four categories from a fixed list of 38
  (food, drink, beach, train…), and the device's weather and time of day are indexed as plain words.
- **Tags are editable.** A wrong tag hurts search, so the user can remove it or add their own from the memory's
  screen. Typed tags are cleaned like the model's (trimmed, lowercased, no duplicates), the mood stays a choice from
  its fixed list, and editing waits until indexing is done so its final save can't undo the edit. Saving re-indexes
  the memory in Spotlight.

## Grouping a moment

Memories stay one entry per capture; the timeline only stacks the ones that belong together. Plain code decides,
from what indexing already stored, with no extra model call:

- photos and videos without words, minutes apart in one spot;
- anything taken in the very same spot (50 m) within a quarter of an hour;
- memories close in time and place that share a landmark or a topic.

A topic is a word the model's tags have in common, singular and without the mood or the place's own name. The model
tagged one memory "figures" and the next "figure", so comparing tags as written missed the obvious stack. A stack
opens as a carousel of its memories, and once a trip has a recap, it carries the recap's name for the moment.

## How search works

```mermaid
flowchart LR
    Q["what did I drink?"] --> R[On-device model<br/>+ SpotlightSearchTool]
    R -->|found entries| S[On-device model<br/>picks from found IDs only]
    S --> C[Cards with your<br/>real photos and places]
    S -. none fits .-> N[Nothing found]
```

Every entry is indexed in Core Spotlight. **Retrieval**: the model turns the question into Spotlight queries through
`SpotlightSearchTool`, and the app collects the IDs of what the tool returned. **Selection**: a second call chooses
among those IDs only, through a schema that lists nothing else, or chooses none. The model never writes an ID, so a
result always opens a real memory.

The same searcher also runs on Claude (see [Choosing the model](#choosing-the-model)): one `LanguageModelSession`
type, a different `LanguageModel`, and a larger budget for what Spotlight returns, since Claude's context isn't 8k.

## Trip recap

An ended trip offers a **recap**: a title and one sentence, a name for each day, a few words for each stacked moment
("Figure shopping", "Knife workshop") and a star on about one memory in five. Your words and photos are the trip; the
recap mostly labels them. An earlier version wrote a three-sentence intro and a sentence under each star, which mostly
repeated the note right below it: both went, and the recap got faster. An example sentence in the schema was copied
word for word by the on-device model, so the description names only the form.

The schema keeps the model to what exists: day names can only name days that have memories, stars only real
entries, and moments are the stacks the [grouping rules](#grouping-a-moment) already made, listed under labels the
model can only name, never redraw. Asked to group freely, the on-device model paired unrelated memories hours and
even days apart. The recap is stored with the IDs of the entries it was written from, so it opens instantly and offers
an update once a memory is added. It never writes on its own: every recap is a tap.

Three writers sit behind one protocol:

- **Private Cloud Compute**, Apple's larger server model. It needs an entitlement, and the app turns it on only when
  signed with one: without it, `PrivateCloudComputeLanguageModel.isAvailable` still reports `true` and the first
  request stops the app inside FoundationModels instead of throwing. Asking for availability also waits on a system
  service, so it's asked once at launch, off the main thread.
- **On device**: the 8k-context model labels only what the notes say, trimming long notes until the journal fits.
- **Claude Opus 5.5**, through Anthropic's [ClaudeForFoundationModels](https://github.com/anthropics/ClaudeForFoundationModels)
  package: the same `LanguageModelSession` and schema; its names may use the well-known name of a place or dish the
  notes describe. Requests go through a small Cloudflare Worker ([`Proxy/`](Proxy/README.md)) that holds the API key, so
  the app ships none.

Claude's App Attest sign-in and the PCC entitlement both need a paid Apple Developer membership, which this project
does without for now: recaps currently run on device.

## Ask about this memory

Some questions need world knowledge the on-device model doesn't have: "why is this ice cream black?" about a photo at
Owakudani. On a memory's screen you can ask Claude. It gets the memory in words (note, voice transcript, what is said in
its video, place, landmark, date and the photo's tags), never the photo, and answers in a few sentences about the place or dish. The
answer appears under the photo, marked as Claude's. **Save to trip** keeps it on the memory, still marked, and apart
from your own words; saved answers are not indexed, so search only finds what you recorded.

## Choosing the model

Claude costs money on every request, so the on-device model is the default everywhere. Debug builds with Claude
configured show a switch on the Trips screen ("On device" / "Claude"), read on every request:

| Feature | Switch off | Switch on |
|---|---|---|
| Search | On device | Claude, and the results say so |
| Trip recap | Private Cloud Compute when entitled and available, else on device | Claude, and the button's note says so before the tap |
| Ask about this memory | Hidden | Claude |

Routing is a small Domain type per feature (`RoutedMemorySearcher`, `RoutedTripStoryWriter`, and
`FallbackTripStoryWriter` for PCC or on device) over a `CloudModelSwitch` protocol, so it is unit-tested without any
model.

## What I measured

Photos: 20 of my own travel photos on an iPhone 17 with iOS 27. Notes: 13 notes × 3 runs on the Mac. Search and
stories: my own journal on the same iPhone. Details, raw tables and what each run taught me:
[photo eval](Evaluation/PhotoEval/README.md) · [prompt lab](Evaluation/PromptLab/README.md) ·
[search eval](Evaluation/SearchEval/README.md) · [story eval](Evaluation/StoryEval/README.md).

| Question | Answer |
|---|---|
| How long does indexing a photo take? | ~2 s, ~550 input tokens |
| And a video? | ~4.7 s for three frames and its speech, ~1,280 input tokens (two short clips) |
| How long does transcribing a video's speech take? | ~350 ms for a 10-word clip, on device |
| Does the model get the mood right without a note? | 10/20 when asked. 20/20 once mood is simply not asked for |
| Does telling it "name things only when sure" stop invented names? | No. It can't tell when it's sure |
| Does writing tags in English help search? | Yes, the one clear gain: labels in Japanese became searchable words |
| Is `OCRTool` worth it for photos? | No: 3.4× slower, timeouts on photos without text, no better tags |
| How noisy is a 20-photo eval? | ±1–2 points between identical runs. Most prompt tweaks are inside that |
| Does streaming make tagging faster? | No. It shows the first tag sooner; most of the wait is before the first token |
| How does the search tool match? | Literally: "views" misses "view", "drink" misses "juice". The small model rarely tries other words |
| What fixed search? | Meaning in the index, not the query: categories and weather words took it from 4/9 to 8/9 questions found |
| Does search ever show a wrong memory? | Not in any run: grounding the answer in the found IDs held, and "nothing found" was always right |
| How long does a search take? | ~1.3 s: retrieval ~1 s, selection ~0.35 s |
| How long does an on-device recap take? | ~2–3 s for a 6-memory trip, ~7.6 s for 23 memories over 9 days |
| And with Claude? | ~7 s and about a cent for a short trip (measured with the earlier, longer recap) |

## Status

- [x] Foundations: model availability, trips, save without AI
- [x] Silent indexing of text: guided generation, mood, error handling
- [x] Photos and context: image input, weather, nearby landmarks with a dynamic schema, OCR experiment
- [x] Voice notes with on-device transcription
- [x] Live tags while you watch
- [x] Search across memories (Core Spotlight, local RAG), with an on-device eval
- [x] Trip story, on device or by Claude through a key-holding relay
- [x] Videos: keyframes and on-device transcription of their speech
- [x] Editable tags
- [x] "Ask about this memory" with Claude, and a switch between on-device and Claude
- [x] Redesign: one timeline per trip with a capture dock, search as a sheet, editable notes
- [x] Short recap (title and sentence, day names, moment names, stars), on Private Cloud Compute when entitled and available
- [ ] Evaluation across models

## Architecture

```
TravelJournal/                 App target: composition root, Debug-only eval runners
Packages/TravelJournalKit/
  Sources/Domain/              Entities, use cases, protocols. No Apple data frameworks
  Sources/DataLayer/           SwiftData, location, weather, MapKit, Speech, Photos, Foundation Models, Claude
  Sources/Presentation/        SwiftUI views and view models
  Tests/                       Swift Testing suites per layer
Packages/DesignSystem/         Tokens and components ("sky by hour" colours)
Evaluation/
  PromptLab/                   Scores prompt changes against the real model on the Mac
  PhotoEval/                   Runs the app's indexer on photos on a real iPhone
  SearchEval/                  Runs search on the iPhone's own journal
  StoryEval/                   Writes every trip's recap on the iPhone, on device, PCC and Claude
Proxy/                         Cloudflare Worker that relays the app's Claude requests and holds the API key
```

Dependencies point inwards: `Presentation → Domain ← DataLayer`. Foundation Models types never leave DataLayer, so
the indexing and retry logic is tested without a model.

## Running it

Requirements: Xcode 27 with the iOS 27 SDK, and an iPhone with Apple Intelligence turned on. The simulator runs the
app and text indexing, but has no image model and no search, and its recaps differed from the iPhone's: the evals run
on the iPhone.

1. Copy `Config/Signing.local.example.xcconfig` to `Config/Signing.local.xcconfig` and set your team ID and bundle ID.
2. Open `TravelJournal.xcodeproj` and run the `TravelJournal` scheme.

Tests:

```bash
xcodebuild test -project TravelJournal.xcodeproj -scheme TravelJournal -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## Privacy

Indexing, search and on-device recaps run on the phone, and so does transcription of voice notes and videos. No API keys ship in the app. Entries are in the phone's Spotlight index, so they also show up in the system search, on the phone only.
Photos and videos taken in the app are also copied to your photo library, like the Camera app does. The app asks for add-only access: it can put photos in the library but never read it.

What does leave the phone when you save an entry, only if location is allowed and there is a network:

| Data | Sent to | Why |
|---|---|---|
| Coordinates | Apple Maps (MapKit) | Place name, and landmarks within 300 m |
| Coordinates | [Open-Meteo](https://open-meteo.com) (no account, no key) | Weather, sunrise and sunset at that moment |

Only for the request you make, and the screen says where it goes before it does:

| You | Data | Sent to | Why |
|---|---|---|---|
| Tap **Make a recap** (PCC entitled and available, switch off) | The trip's notes, transcripts, tags, places and dates (no photos) | Apple's Private Cloud Compute | Apple's server model writes the recap |
| Tap **Make a recap** (switch on Claude) | Same | The app's relay on Cloudflare, then Anthropic's API | Claude writes the recap |
| Search (switch on Claude) | Your question, and the notes, tags, places and dates of the memories Spotlight finds for it | The relay, then Anthropic's API | Claude picks the matching memories |
| Ask about a memory (switch on Claude) | Your question, and that memory's note, transcript, tags, place and date (no photo) | The relay, then Anthropic's API | Claude answers |

The relay passes requests through without storing them. Nothing else is sent: no photos, no identifiers.

The photos and journals used in the evaluations are personal: they and the reports quoting them are not in this
repository.

## License

[MIT](LICENSE)
