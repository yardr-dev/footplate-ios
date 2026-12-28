# App Store listing

The store listing of footplate for iOS, as App Store Connect asks for it: five
texts, and two sets of six iPhone screenshots and six iPad screenshots to upload.
Paste the texts and upload the images as the table below says. The App Privacy
form, the age rating, the price and the category are App Store Connect's own and
stay yours. A draft of the App Privacy answers and the notes for App Review are
at the end.

Made on 30 Nov 2026. The limits are those on App Store Connect Help that day,
from the three pages named below. App Store Connect counts again when you paste,
and nothing here checks it. The shots were made again on 22 Dec 2026, over the
app at footplate-ios@6aef779, which has the Pages tab, the one header with its
yard drawer, and Chat. `03-crew.png` and `04-conversation.png` were made again
that day over footplate-ios@aa3d581 (footplate-ios-x2y5), where an ask in a
conversation is a row of two lines. `06-yards.png` is still the one from
4d8e50d.

## What goes where

In App Store Connect, open the app. Name and Subtitle are on App Information.
The other fields are on the page of the iOS version.

| File | App Store Connect field | Limit | Now |
|---|---|---|---|
| `name.txt` | App Information, Name | 2 to 30 characters | 15 |
| `subtitle.txt` | App Information, Subtitle | 30 characters | 26 |
| `promotional-text.txt` | Version page, Promotional Text | 170 characters | 155 |
| `description.txt` | Version page, Description | 4,000 characters, plain text | 2,512 |
| `keywords.txt` | Version page, Keywords | 100 bytes, keywords of more than two characters | 87 |
| `shots/iphone/` | Version page, iPhone screenshots, the 6.9 inch display | 1 to 10 files, `.jpeg`, `.jpg` or `.png`, no alpha, 1260 x 2736, 1290 x 2796 or 1320 x 2868 | 6 to upload, each 1320 x 2868, no alpha |
| `shots/iphone-medium/` | Version page, iPhone screenshots, the required Dynamic Island medium display | 1 to 10 files, `.jpeg`, `.jpg` or `.png`, no alpha, 1179 x 2556 or 1206 x 2622 | 6 to upload, each 1206 x 2622, no alpha |
| `shots/ipad/` | Version page, iPad screenshots, the 13 inch display | the same, 2064 x 2752 or 2048 x 2732 | 6 to upload, each 2064 x 2752, no alpha |

The counts leave out the final newline of each text file. Keywords are counted
in bytes and these are all ASCII, so bytes and characters agree. The name is the
one the phone shows under the icon, `CFBundleDisplayName` in the project, so the
store and the home screen say the same. App Store Connect refuses a name that is
taken, and nothing here checks that one is free.

The keywords are separated by a comma and no space. Apple's page says the app
is searchable by its name and company name, so the keywords repeat no word of
the name, and none of the subtitle's either. The page bars the names of other
apps and companies, and the keywords name no product.

The files are numbered in the order to upload them. Leave out `06-yards.png`: it
is kept in the repository and not uploaded, so six shots of each set go to the
listing.

Fields of the version page that are not files:

- Support URL, required: `https://yardr.dev/support/`, which gives an email
  address to write to. Apple's page says it must lead to actual contact
  information.
- Marketing URL, optional: `https://yardr.dev`
- Privacy Policy URL, required for iOS: `https://yardr.dev/privacy/`, which
  `/privacy` redirects to. The page covers footplate for Android and for iOS.
- Copyright, required: `2026 Christopher Scott`, the holder `NOTICE` names. Apple
  adds the symbol. Change it where the rights belong to an entity.
- What's New: Apple's page says a first version has none.
- Category, age rating, price and availability, content rights, App Privacy and
  export compliance: yours. The build says `public.app-category.productivity`
  and `ITSAppUsesNonExemptEncryption = NO`. The app has its own channel and
  pairing code exchange (`ChannelBinding/`), so confirm that last answer before
  you submit.
- Default language: English, which the texts are in.

### What Apple's pages say

Read on 30 Nov 2026. None of the three shows a date.

- Screenshot specifications,
  `https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/`.
  "You must include at least one screenshot and can upload up to 10 screenshots
  per device size in .jpeg, .jpg, or .png formats." "Images can't include alpha
  channels or transparencies." The group "iPhone with Dynamic Island (large
  display)", which holds the 6.9 inch phones, takes 1260 x 2736, 1290 x 2796 or
  1320 x 2868. The page also requires "At least one screenshot for iPhone with
  Dynamic Island (medium display)", which takes 1179 x 2556 or 1206 x 2622.
  The 13 inch iPad group takes 2064 x 2752 or 2048 x 2732 and is "Required if
  app runs on iPad". Landscape is the same sizes turned.
- Platform version information,
  `https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/`.
  Promotional text "can't be longer than 170 characters". The description is
  "Limited to 4000 characters", plain text, and "HTML format isn't supported".
  Keywords: "You can provide up to 100 bytes of content", each keyword "greater
  than two characters", and "Names of other apps or companies aren't allowed".
  Support URL: "must lead to actual contact information (legal address, email
  address, telephone number), as may be required by local law". The notes for App
  Review "can contain up to 4000 bytes".
- App information,
  `https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/`.
  The name "must be at least two characters and no more than 30 characters". The
  subtitle "can't be longer than 30 characters". The privacy policy URL is
  "Required for iOS and macOS apps".

The medium Dynamic Island set is required for iPhone apps. The 6.9 inch set is
in the large display group, so both accepted sizes are included: App Store
Connect can take the 6.9 inch images in its large display group and the
1206 x 2622 images in its required medium group.

## The words

The voice is yardr.dev's front page: short sentences in plain words, and product
names in lowercase, even at the start of a sentence, as the design system has it.

- The subtitle has no railway word (yard, bead, crew, decision, line). The
  description says in one sentence what yard, crew and bead mean, uses them
  after it and has a section headed by each tab's name, so the tabs and the
  yard names in the shots read.
- No product of another company is named, apart from the platforms the app and
  yardr run on (iOS, iPhone, iPad, macOS and Linux) and Apple's own Face ID, Touch
  ID and Keychain. No price, ranking or call to action stands in a field.
- The words are adapted from the Google Play listing's (`docs/play/` in
  footplate-android, read at cf9731c), fitted to Apple's fields; the subtitle,
  description and keywords also reflect later picks. Each sentence of the Play
  text was read against this app before it was kept:

| Play text | On iOS | In this listing |
|---|---|---|
| Write back, attach a picture from the gallery or the camera | The plus menu has Camera, Photos and, while the clipboard holds a picture, Paste picture (`UI/ConversationScreen.swift`) | "from your photos or the camera" |
| Or react with an emoji | The app draws a reaction the yard sends and has no call that sends one | dropped |
| Tap the microphone to dictate | Every request sets `requiresOnDeviceRecognition`, and the microphone is offered only where the phone can recognise the language on the device (`Speech/SpeechDictation.swift`) | kept, with where the sound stays |
| Voice and Read answers aloud, the gear, Settings | There is no Settings page and nothing speaks | dropped |
| A live session with a provider key saved in Settings | There is no provider key and no live session | dropped |
| Fingerprint, face or screen lock | Face ID, Touch ID or the passcode, and with no screen lock the ask's number typed back (`Unlock/Unlock.swift`) | "Face ID, Touch ID or your passcode" |
| You type an API key on the phone where the channel is sealed | The same: `givable` in `Model/DecisionModel.swift` | kept |
| A bead id in a message opens that bead's card | A chip opens the card as a sheet over the conversation | kept |
| The Android Keystore | The Keychain, this device only (`Yard/Records.swift`) | "the iOS Keychain, on this phone only" |
| yardr.dev/privacy says what the app keeps and sends | The page covers both apps, and the policy has its own field (Privacy Policy URL) | dropped |
| While the app is open, it tells you | The permission prompt says the same (`UI/YardTabs.swift`) | kept, with "if you allow notifications" |
| On your own machine, a yardr command shows both | footplate on the computer has Pair a phone, and the first screen sends a new person there (`UI/PairScreen.swift`) | In footplate on your computer, "Pair a phone" shows both |

New sentences, beyond the ones the table covers: Try a demo, which the first
screen offers (`Demo/`); the drawer sentence, about the button at the top left
of every tab (`UI/PlaceHeader.swift`, `UI/YardSwitchView.swift`); the crew
button in the Chat section, which takes the place of the Play text's Crew
(`UI/ChatScreen.swift`); the Pages section (`UI/PagesScreen.swift`); and that
footplate runs on iPhone and iPad.

Nothing promises a notification with the app closed, since the relay's pushes may
not be sending on the day of the listing. Once they are, add this to the last
paragraph of the description, after its first sentence: "With the app closed, a
push wakes the phone, which then fetches what arrived. The push carries no text."
It adds 104 characters.

## The screenshots

`StoreShotsTests` (`FootplateTests/Demo/`) uses the real `DemoTransport` and
`DemoYard`, and the same `DemoBanner`, `TabsView`, models and screens as Try a
demo. The yard and every model that formats time share a fixed clock, 9:41 UTC
on 5 Nov 2026. The test assembles the models with their existing clock
parameters because `Demo` itself uses the live clock. Nothing in the app's
product code changes, and the demo transport opens no network connection.

| File | Shows |
|---|---|
| `01-decide.png` | The Decide tab lists the demo's question and its wait, above one answered. |
| `02-ask.png` | The demo's question with its context, three options and costs, the recommended one marked, and Pick, Later, Decline and Ask about this. |
| `03-crew.png` | Chat on the demo's yardmaster, with the crew sheet open from the right: the yardmaster, signalman and shunter with the newest letter from each, and on its foot the person's notes to self and the yard's row. |
| `04-conversation.png` | Chat: the demo's yardmaster thread under the header, with the crew member's state word and the crew button with its dot, the waiting question and an answered one as rows of two lines that open their cards in Decide, and letters with bead links. |
| `05-lines.png` | The demo's timetable line, with two flows, stages and beads moving through them. |
| `06-yards.png` | The yard drawer from the left over Chat: the demo yard's row and its Pair a real yard button, and on its foot the Providers entry and the Shell cards switch. The demo banner stands above the drawer. Kept here, not uploaded. |
| `07-pages.png` | The Pages tab on the demo's list: its one page, Weekend timetable, with its version, author and time. |

The class draws the real demo banner and tabs with the window draw of
`DemoScreenshotTests`, which now lives in `FootplateTests/Demo/ScreenshotRender.swift`
as `renderScreenshot` and has two parameters it did not have: the scale, and an
opaque flag that leaves the alpha channel out, since App Store Connect refuses
one. The 6.9 inch iPhone set is a window of 440 x 956 points at scale 3,
1320 x 2868 pixels; the medium iPhone set is 402 x 874 points at scale 3,
1206 x 2622 pixels; and the iPad set is 1032 x 1376 points at scale 2,
2064 x 2752 pixels. The class asserts each file's pixels and that it has no
alpha channel. The device's idiom picks the group, so a phone makes both iPhone
sets and skips the iPad one, and an iPad simulator does the reverse.

Each set is made on the device whose screen is its window, because a window the
size of the screen has the safe areas a person's phone has and another size does
not. The 6.9 inch set is made on the iPhone 17 Pro Max (440 x 956), the medium
iPhone set on the iPhone 17 Pro (402 x 874) and the iPad set on the iPad Pro
13-inch (M5) (1032 x 1376). An iPhone run writes both iPhone groups, and you keep
the one that fits the phone. The iPhone 17 Pro clips the glass tab bar's lower
edge in the 440 x 956 window. The Pro Max, in the 402 x 874 window, draws the
crew sheet's and the drawer's foot almost on the window's bottom edge, with no
room under it for a home indicator. The iPad set needs an iPad simulator because
the idiom and size class come from the device and not from the window.

Make them again with these three runs, from the repository root. The output
directory is absolute because the simulator's working directory is not the
repository, and it is a scratch one because an iPhone run writes both groups.
The middle run is the gate's own, on the iPhone 17 Pro, with its ticket and the
simulator's lock.

    S=$(mktemp -d)

    TEST_RUNNER_STORE_SHOTS_DIR=$S/promax xcodebuild test \
      -project Footplate.xcodeproj -scheme Footplate \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
      -only-testing:FootplateTests/StoreShotsTests

    TEST_RUNNER_STORE_SHOTS_DIR=$S/pro sh .yardr/test StoreShotsTests

    TEST_RUNNER_STORE_SHOTS_DIR=$S/ipad xcodebuild test \
      -project Footplate.xcodeproj -scheme Footplate \
      -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' \
      -only-testing:FootplateTests/StoreShotsTests

    cp $S/promax/iphone/*.png docs/appstore/shots/iphone/
    cp $S/pro/iphone-medium/*.png docs/appstore/shots/iphone-medium/
    cp $S/ipad/ipad/*.png docs/appstore/shots/ipad/

The two xcodebuild runs are on simulators the gate does not use, so they take no
lock: run one at a time on a simulator. xcodebuild boots a simulator that is shut
down and shuts it down after, and leaves one that was running. Then read the
files as App Store Connect does:

    sips -g pixelWidth -g pixelHeight -g hasAlpha docs/appstore/shots/*/*.png

The gate runs the class on its phone, the iPhone 17 Pro, and checks the
dimensions and alpha of what it writes; the iPad test skips there.
`sh .yardr/test StoreShotsTests` runs just that.

What the shots leave out:

- The status bar, the home indicator and the Dynamic Island. A window draw has
  none, since the system draws them, and the bead chose that: nothing is
  overridden or retouched. The top of each shot is the empty safe area.
- The dark theme. The shots are in the light one and a dark set is left out.
- The iPad's screens run the full width of the window and leave most of the page
  empty below. That is the app as it is.

## App Privacy, drafted

A help for the form, in Apple's terms. It reads the app at footplate-ios@ab9c4cc
on 22 Dec 2026, against Apple's page on app privacy details as read on 30 Nov
2026 (`https://developer.apple.com/app-store/app-privacy-details/`, which shows
no date). The app includes no tracker, analytics, crash reporter or other SDK:
the project has no external dependency (`AGENTS.md`). Every row below describes
what the person's own use sends off the phone: calls to the edge at my.yardr.dev
or their yard, and page script traffic over WebRTC when an answer carries
`scripted_policy`. Apple's page calls data "collected" when it is transmitted off
the device "in a way that allows you and/or your third-party partners to access
it for a period longer than what is necessary to service the transmitted request
in real time". Reading 1 below asks whether that holds here. The draft declares
every row that leaves the phone.

| Apple's type | Collected | Linked to the user | Tracking | Purpose | What goes, and where in `Footplate/` |
|---|---|---|---|---|---|
| Contact Info, Email Address | Yes | Yes | No | App Functionality | The email typed at sign-in goes to the edge (`API/Edge.swift`). The app keeps it with the account record (`Yard/Records.swift`). The password goes once and the app keeps it nowhere. |
| Identifiers, User ID | Yes | Yes | No | App Functionality | The person's user name at each yard rides with the calls, and for a yard paired through the edge so does the session that names the account. A bead card's web view link can also carry the account's handle (`Yard/Records.swift`, `API/YardClient.swift`, `Model/LineModel.swift`). |
| Identifiers, Device ID | Yes | Yes | No | App Functionality | The push token goes to the relay through the edge for each sealed yard paired through it, while the system lets the app notify; at a launch with notifications off the app asks the relay to drop it again. The channel public key goes to the yard at pairing (`Push/PushRegister.swift`, `API/Edge.swift`). If a page answer carries `scripted_policy`, its scripts may expose the phone's network address to a WebRTC peer. |
| User Content, Emails or Text Messages | Yes | Yes | No | App Functionality | Letters, whether to the crew, to another person of the yard or to a party of a linked yard, go to the person's yard, through the edge where the yard was paired there, and the yard passes on those for a linked yard. Apple says in-app private messaging belongs here (`API/YardClient.swift`). |
| User Content, Photos or Videos | Yes, when one is attached | Yes | No | App Functionality | A picture is shrunk to a JPEG, which drops its location, and goes with the letter (`Model/Images.swift`). |
| User Content, Other User Content | Yes | Yes | No | App Functionality | The words of an answer or a decline, a harness login's one-time code and, where the yard is sealed, the secrets a secret card asks for (`Model/DecisionModel.swift`). Also the comment a person writes on a page, which is a note on the yard's page that others there may read and not a private message (`addNote` in `API/YardClient.swift`, `Model/PagesModel.swift`); a scripted page may send what a person types into it over WebRTC. |
| Usage Data, Product Interaction | Yes | Yes | No | App Functionality | Read markers, which say how far through its mail and notices the person has read, and each pick, approval, Later or Decline (`API/YardClient.swift`). Also, both the yard operator's alone, the Shell cards switch turned on or off (`setSwitch`, `Model/InboxModel.swift`) and the start of a provider's sign-in (`providerStep`, `Model/ProvidersModel.swift`); a scripted page may send that it was read over WebRTC. |

Page resource loads are blocked, but the app enables scripts when a page answer
carries `scripted_policy`; those scripts may use WebRTC to send page data,
including what a person types into it and the phone's network address, beyond
the calls that fetch it. A pairing code, like the sign-in password, has no type
in Apple's list, so the draft has no row for it.

Not collected: Audio Data, since dictation is recognised on the phone and the
sound goes nowhere (`Speech/SpeechDictation.swift` sets
`requiresOnDeviceRecognition` on every request, and Apple's page says data
"processed only on device is not collected"); Diagnostics, since the app sends no
crash or performance data of its own; Location, Contacts, Search History,
Browsing History, Purchases, Financial Info, Health and Fitness, Sensitive Info,
Surroundings and Body. Tracking: none. The app has no advertising identifier, no
tracking prompt and no SDK that could link data across apps. Apple's push service
delivers the wakes, and Apple's page says "You are not responsible for disclosing
data collected by Apple".

### Readings for mckean

None of these is answered here.

1. Does what a hosted yard keeps count as collected by you? A yard on the
   person's own machine is not yours. A yard hosted at my.yardr.dev keeps the
   person's letters on yardr's side, and the edge keeps accounts and push tokens.
   Apple's page excuses data "immediately discarded after servicing the request",
   which a sealed call the edge only relays may be. If every yard were the
   person's own, the User Content and Usage Data rows might not need declaring. The
   draft declares them.
2. Is the push token a Device ID? Apple's definition is "the device's advertising
   identifier, or other device-level ID", and the token is a device-level address.
   The draft counts it, with the channel public key beside it.
3. The sign-in password goes to the edge and the app keeps it nowhere. Apple's
   list has no type for a credential, and the draft has no row for it.
4. A harness login's code and a secret card's secrets have no type of their own,
   and the draft puts them under Other User Content. Where the yard is sealed they
   go sealed to it and the edge relays them unread.

## Notes for App Review

Paste into App Review Information, Notes. Apple's page allows up to 4000 bytes,
and this is 2,213. Leave Sign-in required unticked: the demo needs no account.
The contact name, email and phone are yours.

```
footplate is the phone app for yardr, which gets agents' work reviewed, tested where it can be, and merged or handed over. It is a remote for a yard, the workspace a person runs on their own machine or hosts at my.yardr.dev, so it has nothing to show until one is paired.

To review it without a yard, use the demo. It needs no account, no sign-in and no pairing. On the first screen tap Try a demo. It opens a made-up yard under a banner that says so: a crew, a long thread with the yardmaster, a few issues and one question to answer. Nothing in the demo leaves the phone, and Pair a real yard in the banner leaves it.

In the demo:
- Chat opens on the yardmaster's conversation (a list, code with a Copy button, issue ids that open their card); write back in the field under it. The crew button at the top right lists who wrote last, and a tap on a name opens that conversation.
- Decide holds one question with three options. Open it, choose an option and tap Pick, or tap Later or Decline.
- Lines shows the yard's pipeline and the issues moving through it. Open an issue for its card.
- Pages lists the page the yardmaster published in the demo. Open it to read it.

The app asks for these when a feature first needs them. The camera scans a yard's pairing QR code or takes a picture for a letter. Adding to Photos is asked when you save a picture you share; the app only adds there and reads nothing. The microphone and speech recognition dictate a letter: recognition runs on the phone only, every request sets on-device recognition, and the microphone is offered only where the phone can do that. Notifications are asked once, after the first real pairing, and the demo does not ask. Face ID, Touch ID or the passcode is asked before a weighty approval and before the Shell cards switch is turned on. The demo has no weighty approval, but the switch is there, in the list the top left button opens.

The app uses no location, contacts or tracking, and has no ads, analytics or third-party SDKs.

A real yard needs a yardr that a person runs and, unless it has an HTTPS address of its own, an account at my.yardr.dev, which is by invite. There is no account to hand over, and the demo shows all four tabs.
```

## Before you paste

- The description promises no push with the app closed. Check the relay before
  you submit, and add the sentence above if it sends.
- The name `yardr footplate` has to be free in the store.
