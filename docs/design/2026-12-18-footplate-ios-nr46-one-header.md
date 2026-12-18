# One header and yard navigation for footplate on iOS and Android

Design footplate-ios-nr46, proposed 2026-12-18. A proposal as it was decided on, not a
description of what the code does today; the decision is on the bead.

The proposed screens of both apps are drawn on one page, kept beside this
document as `2026-12-18-footplate-ios-nr46-one-header.html` and published to
the yard as a page for mckean to pick from (the bead's note gives its
address). Each screen on it is numbered; this document names them by number,
as "screen 5".

## 1. The question

A tester on iOS build 138 could not find Pages: in that build Pages is the
last button of the yard switch sheet, under "Forget this yard"
(`Footplate/UI/YardSwitchView.swift`), three taps deep. mckean asked for one
header on every view, in his words (mail 373092, 17 Dec 2026):

> every view has the top left burger (with the two lines second shorter)
> looks more modern. and on every screen this is like the anchor and does the
> same thing, and it basically shows the yards you can switch to, if clicking
> on the existing yard you get options to rename, forget. on the main part
> where the yards are listed at the bottom sticky you have limits and also the
> shell card toggle. so this removes the place to switch crew members, so this
> moves to the top right on that view. other views might not have a right side
> menu (sidebar sheet yet) but every view shares the same heading otherwise.
> and the title differs, if there is nothing specific it shows the view title,
> or the crew member. going deeper like looking at a page we leave the regular
> top left back button. same for decisions and line details bead details.

His reference was another chat app's phone layout: one header row with a
round menu button top left, the current thing's title beside it and round
action buttons at the right; a bottom bar of four sections that is always
there. It shows where things sit, not how they look: both apps keep yardr's
theme. One proposal covers both apps; the tablet layouts, a new theme and new
features on any screen are not part of it.

## 2. What exists today

Read at footplate-ios `main` 10be428 and footplate-android `main` 1eb126b.

### iOS (footplate-ios)

- **The places.** `Footplate/UI/YardTabs.swift`, `TabsView`: a system
  `TabView` of three tabs, Crew, Decide (with the waiting count as its badge)
  and Lines, each its own `NavigationStack`. `Footplate/Model/Nav.swift`,
  `Place`, has the same three cases, and one path per place: `crewPath`,
  `decidePath`, `linesPath`.
- **The header.** `Footplate/UI/YardPlace.swift`, the `yardPlace` modifier
  every place applies: the place's name as the navigation title ("Crew",
  "Decide", "Lines"); at the leading end a button with the selected yard and
  user (`InboxState.head`, "south · jo") and a chevron, which opens the yard
  switch sheet; at the trailing end the follow's word where the yard is not
  up (`InboxState.word`: "yard away", "sign in again", "pair again"), a button
  where it has an action (`InboxState.action`). The notice and the forget
  error stand under the bar.
- **The yard switch.** `Footplate/UI/YardSwitchView.swift`, opened as a sheet
  over the tabs from `TabsView`: one row per paired yard (title, user and
  channel note, the waiting count as words or the follow's word, the rust
  yard line at the selected one's left, "Pair again by QR" under a row that
  can), then, as bordered buttons, Pair another yard, Rename this yard, Forget
  this yard, **Pages**, the Shell cards switch (`ShellCardsSwitch`, only where
  `InboxState.shellCards` is set, that is for the yard's operator) and
  Providers (`InboxState.providers`, the same operator gate). In a demo, "Pair
  a real yard" replaces the first three buttons.
- **Crew.** `Footplate/UI/CrewScreen.swift`: the Crew tab's root is the list
  of rows in their groups (this yard's crew, linked yards, people) with the
  person's notes and the yard's row on a foot; a tap pushes the conversation
  (`ConversationRoute`) onto `crewPath`. There is no top-level conversation
  and no memory of the last one opened.
- **Pages.** `Footplate/UI/PagesScreen.swift`, `PagesListView` and
  `PageView`. They are pushed onto the Lines stack (`LinesRoute.pages`,
  `LinesRoute.page`); `Nav.showPages(yard:)` shuts the sheet, selects Lines
  and replaces its path with the list.
- **Limits.** iOS has no Limits screen. Its operator-only counterpart is
  Providers (`Footplate/UI/ProvidersScreen.swift`, `ProvidersModel`): the
  provider sign-ins, opened as a sheet from the switch.
- **Inside views** push onto a place's stack, hide the tab bar
  (`.toolbar(.hidden, for: .tabBar)`) and carry the system back button: a
  conversation, a decision (`DecisionScreen`), a route map
  (`RouteMapScreen`), a depot's line (`DepotLineScreen`), a bead's card
  (`BeadCardScreen`), the media grid (`MediaScreen`), the pages list and a
  page.
- **The demo.** `Footplate/UI/DemoTabs.swift`: the same `TabsView` under
  `DemoBanner`, which says the yard is made up and offers "Pair a real yard".
- **A wake with no usable target** opens the switch sheet over Crew
  (`Nav.showYardList`).

### Android (footplate-android, under `app/src/main/kotlin/dev/yardr/footplate/`)

- **The places.** `model/Nav.kt`, `Screen.isPlace`: four places, Chat
  (`Screen.Conversation`), Decide (`Screen.Decisions`), Lines (`Screen.Line`)
  and **Pages** (`Screen.Pages`). `ui/InboxScreen.kt`, `Places`: a
  `ShortNavigationBar` of four icons with no labels (message, circle-help,
  route, files), the waiting count as a badge on Decide. Pages is already a
  section of the bottom bar.
- **Chat.** The Chat place is one conversation, not a list: `Kept.chat()`
  opens the last correspondent of the yard (`lastWith`), or its coordinator
  on a first visit. `ui/ConversationScreen.kt`: its head row has a menu icon
  at the left (three lines, `R.drawable.menu`, with a rust dot when another
  conversation has unread), the crew member's name and state word as the
  title, and the gear for Settings at the right. The menu icon opens a left
  `ModalNavigationDrawer` (`YardScreen`, `screen is Screen.Conversation`)
  holding `YardHeader` and `CrewList`: **this is the place to switch crew
  members that mckean's words move to the top right.**
- **The header of the other places.** `YardHeader` in `ui/InboxScreen.kt`:
  the selected yard's title and user ("south · jo") as the title, a chevron,
  a tap opens the yard switch; the follow's word at the right. No place name
  is shown: Decide, Lines and Pages all read "south · jo".
- **The yard switch.** A `ModalBottomSheet` in `YardScreen`: `YardSwitchRow`
  per yard with `PairAgain` under it, then Pair another yard, Rename this
  yard, Forget this yard (in a demo, "Leave the demo" instead), then for the
  operator (`settings.shellCards != ShellCards.NotOffered`) **Limits**
  (`ui/LimitsScreen.kt`: the yard's usage windows and provider sign-ins,
  opened as `Screen.Limits(kept.selected)`) and `ShellCardsRow`, and last the
  build's version line. The rows and the bottom bar share the one file,
  `ui/InboxScreen.kt` (860 lines).
- **Inside views** are any `Screen` that is not a place: a decision, a page
  (`Screen.Page`), Settings, Limits; they have the back arrow and no bar.
- **Every conversation is Chat.** `Screen.Conversation` is always a place
  (`model/Nav.kt`, `isPlace`), and `YardScreen` draws every conversation in
  its drawer branch (`ui/InboxScreen.kt`, `if (screen is
  Screen.Conversation)`), which hands `ConversationScreen` a non-null
  `openCrew`; its back arrow (`openCrew == null`) is not reached in the app.
  A notification's tap (`MainActivity.openTarget`, which calls
  `nav.show(Screen.Conversation(yard, target.with))`) and a bead card's Ask (`ConversationModel.askAbout`) both open Chat on that
  conversation, with the menu, the drawer and the bottom bar; the system Back
  returns to the screen shown before, through `Nav`'s list of shown screens.
- **Settings** (`ui/SettingsScreen.kt`) is Android's alone: voice and the
  provider key, opened from Chat's gear.

### The design system

`readme.md` of yardr-design: one header line that never wraps, holding only
icon buttons and the title; icon-only buttons only in the header, each with a
label; a dropdown always shows a chevron; an on/off setting is a switch;
counts are words, quiet, at the right; phone type is title 20/28, section
16/24, label 14/20, body 16/24, meta 13/18; touch targets are 48. Lucide has
no two-line menu glyph: its `menu` is three equal lines.

## 3. The proposal

One header on every top-level view of both apps, a yard drawer behind a
burger at its left, the crew list behind a button at the right of Chat, and
the bottom bar of four sections on both apps. Most of it moves what exists:
the yard switch's rows and acts become the drawer, the crew drawer becomes a
sheet from the right. What is new is the burger glyph, the drawer's foot and,
on iOS, a side panel (SwiftUI has no drawer).

### 3.1 Top-level views and inside views

The **top-level views** are the four sections of the bottom bar: **Chat**,
**Decide**, **Lines** and **Pages**. They carry the burger, the bottom bar
and the shared header.

Every other screen is **inside** something: it has the back arrow at the left
(the system's chevron on iOS, `arrow_left` on Android), its own title and
actions, no burger and no bottom bar, and the drawer does not open over it.
Inside are:

- a decision card;
- a line's route map, a depot's line, a bead's card and its media grid;
- a page, with its versions and comments;
- Limits (on iOS, Providers or Limits as question 5 decides), and
  Android's Settings;
- Pair another yard and Sign in stay covers over everything, with their own
  back, as today.

Screens 11 and 12 show a page and a decision card from inside.

A conversation opened from somewhere other than the crew sheet (a
notification's tap, a bead card's Ask, a decision's ask preview) is not in
either list yet: Android opens it as Chat today and iOS pushes it inside the
Crew stack today. Which it becomes is question 8.

### 3.2 The header

One row, the same on all four top-level views (screens 1 to 4), 56 high on
Android as today and the navigation bar's height on iOS, a hairline under it.
(Question 2's option (a) adds a second, meta line under the title; that is an
exception to the design system's header rule, weighed there.)

- **Left: the burger.** Two strokes, the second shorter: 18 and 12 long,
  2 thick, 6 apart, left-aligned, square ends, in primary text colour, in a
  48 touch target. Drawn once per app (an Android vector drawable, a SwiftUI
  `Shape`), since Lucide has no such glyph. Its label is "Yards". A tap opens
  the drawer (3.3).
- **Beside it: the title**, left-aligned in the title role (20/28), one line,
  cut at its end. The title is the view's name: "Decide", "Lines", "Pages".
  On Chat it is the crew member's name ("yardmaster", "josephine@north") with
  the state word beside it in meta ("waiting on you" in accent), as Android's
  conversation head has it today; on the yard's notices it is the yard row's
  name.
- **Under the title: where the yard's name goes is question 2.** The header
  no longer shows "south · jo" as its title; the follow's word ("yard away",
  "sign in again") must still stand somewhere on every top-level view, since
  it is the only sign that the view is stale and "sign in again" is the way
  out of it.
- **Right: icon buttons, at most two,** each 48 with a label. Chat has the
  crew button (3.4) and, on Android, the gear for Settings, where it stands
  today. Decide, Lines and Pages have none: nothing of theirs moves to the
  header, and an empty right is allowed ("other views might not have a right
  side menu yet").

The notice and the forget error keep their place under the header.

### 3.3 The drawer

The burger opens the **drawer**: a panel from the left, 85 per cent of the
width and at most 360 wide, over a scrim. A tap on the scrim, a swipe to the
left or Back closes it, and so does choosing a yard. On Android it is the
`ModalNavigationDrawer` the crew list uses today; on iOS it is a new
`SidePanel` overlay (one view that takes the edge it comes from, used for the
crew sheet too). Screen 5 shows it with two yards.

From the top:

1. **A head:** "Yards" in the section role, and at its right the count as
   words in meta, "2 paired". It is there for every count, and it is what
   tells the one-yard person that there is one (3.6).
2. **The yards**, one row each, as the switch draws them today
   (`YardSwitchView` rows, `YardSwitchRow`): the name, the user and channel
   note under it, the waiting count as words ("3 to decide") or the follow's
   word at the right, the rust yard line at the selected one's left, "Pair
   again by QR" under a row that can. A tap on another yard selects it and
   closes the drawer; the view stays the same section, now of that yard.
3. **The current yard** carries a chevron after its name, since a tap on it
   opens something (the design system's dropdown rule). Its tap offers
   **Rename this yard** and **Forget this yard**, as today: the same rename
   prompt and the same forget confirmation. Whether that is a menu on the row
   or rows that open under it is question 7; screen 6 draws the menu.
4. **The last row of the list: "Pair another yard"**, with a plus, as a row
   of the list and not a bordered button, so that it reads as the next yard
   to come. It opens the Pair cover as today.
5. **The foot**, which stays at the bottom while the list scrolls above it,
   on the sunken surface under a hairline. It is **the current yard's**: its
   head is the current yard's name in meta ("south"), and switching yards in
   the drawer changes it at once. Both apps' screens already read the
   selected yard (Android opens `Screen.Limits(kept.selected)`; iOS's
   `ProvidersModel` and the Shell cards row follow the selected board), so
   the yardmaster's reading holds: the limits are the current yard's. For
   the yard's operator it holds:
   - **Limits** (on iOS its name is question 5), a row with a chevron that
     opens that screen, inside;
   - the **Shell cards** switch with its sentence, unchanged
     (`ShellCardsSwitch`, `ShellCardsRow`);
   - on Android, the build's version line, last, as the sheet has it.

   For a **member who is no operator**, Limits and Shell cards are not shown,
   as today: neither app can offer them, since the yard refuses both to a
   member. What stands in their place is question 4; screen 8 draws the one
   line I would take.

The yard switch sheet is gone on both apps; a wake with no usable target
(`Nav.showYardList` on iOS) opens the drawer instead. On iOS, the Pages and
Providers buttons leave it (Pages to 3.5, Providers to the foot as Limits).

### 3.4 The crew member switch, top right of Chat

On Chat, the crew button stands at the right of the header: Lucide's `users`
glyph (Android has it, `R.drawable.users`), labelled "Crew", with the rust dot
that the menu icon carries today when another conversation has unread mail.
It opens the **crew sheet**: the same side panel from the right edge, with
the head "Crew" and Android's `CrewList` as it stands (the groups with their
heads, the foot with the person's notes and the yard's row). A tap on a row
opens that conversation as Chat and closes the sheet. The yard header that
Android's crew drawer carries today leaves it: switching yards is the
burger's. Screen 10 shows it.

On iOS this assumes the Crew place becomes Chat as Android has it, which is
question 1.

### 3.5 Pages, a section of the bottom bar

The bottom bar has four sections on both apps, in this order: **Chat**,
**Decide**, **Lines**, **Pages**, always there on top-level views, the
waiting count on Decide as today. Android has exactly this bar now. iOS adds
the fourth tab, Pages, with its own stack: the pages list is its root and a
page is pushed inside it; `LinesRoute.pages` and `LinesRoute.page` leave the
Lines stack for it, and a conversation's page chip opens the page there.
Each app keeps its own bar: labelled tabs on iOS, icons on Android.

The other place, a row in the drawer's foot, is weighed in question 3.

### 3.6 One yard only

Most people have one yard at first. The drawer is the same drawer (screen 7):
the head says "1 paired", the one yard's row is selected with its chevron,
"Pair another yard" is the row right under it, and the foot follows at the
bottom. Nothing is drawn for yards that are not there, and the count says
there is exactly one; whether a help line is wanted as well is question 6.

### 3.7 The demo yard

In a demo the drawer has the demo yard's row, selected, **with no chevron and
nothing to open**: it is nothing to rename or forget. In the place of "Pair
another yard" stands the way out each app has today, "Pair a real yard" on
iOS and "Leave the demo" on Android. The foot is the operator's, since the
demo's person is its operator: the demo's Shell cards switch already takes an
on as a yard does. iOS keeps `DemoBanner` above the header. Screen 9.

## 4. Left out

- **A dot on the burger** for another yard's waiting asks. The drawer's rows
  say it, and notifications already tell of them; a dot is a feature, which
  the bead leaves out.
- **Opening the drawer by a swipe from the edge.** On iOS the left edge swipe
  is the system's back on inside views, and the two would be told apart only
  by whether a view is top-level; Android's drawer today opens by its button
  alone. A button and a scrim are enough.
- **iOS Settings** (Android's gear page) and **Limits' usage windows on
  iOS.** Both are features iOS lacks today; the foot's row opens what iOS
  has.
- **Renaming Chat.** Android's section is "Chat", and `yardr chat` is the
  CLI's word for the same thing; the railway word "crew" stays on the crew
  sheet's head and its groups.
- **The tablet layouts** and **a new theme**, as the bead says.
- **The notification taps' targets.** A tap opens the same conversation or
  decision as today; a decision is inside, and whether a conversation is
  Chat or inside is question 8.

## 5. Open questions

For mckean. Each has its options, what each costs, and the one I would take.
The page draws the options where they differ on screen.

1. **Does iOS's Crew place become Chat, as Android's is?**
   - (a) Yes: the Crew tab's root becomes the last conversation of the yard
     (the coordinator on a first visit), titled with the crew member's name,
     with the crew list in the right sheet (3.4). This is what mckean's words
     describe and what the reference app, Android, does. Cost: iOS keeps a
     last correspondent per yard in its records (`Kept.lastWith` on Android)
     and the Crew stack's root changes; one build bead of its own, the
     largest on iOS (I3 below).
   - (b) No: iOS keeps Crew as a list titled "Crew", with no top-right
     button; a conversation stays pushed, inside, with a back arrow. Cost:
     none now; the two apps keep different first sections, and mckean's
     "the crew member" title and top-right switch never appear on iOS.
   - I would take (a).
2. **Where does the yard's name stand, now that the title is the view's?**
   - (a) A meta line under the title on every top-level view, "south · jo";
     where the yard is not up, its follow's word takes the user's place
     ("south · yard away"), in accent and tappable where it has an action.
     Cost: a two-line header. The lines fit (20/28 and 13/18 in 56), but
     yardr-design's layout rule says the header is "one line that never
     wraps at 340px" (`readme.md`, Layout rules): this option is an exception
     to the brand's rule, which mckean would be taking on and which the
     design system would either record as the phone's header or keep as a
     known departure. One rule for every count of yards.
   - (b) Only in the drawer; the header's right holds the follow's word
     where there is one. Cost: a person with several yards sees which one
     they are in only by opening the drawer, and on Chat the word competes
     with two buttons for the right.
   - (c) As (a), but only while two or more yards are paired. Cost: a
     special case, and the follow's word still needs (b)'s place with one
     yard.
   - I would take (a) and record it in yardr-design as the phone header's
     form; if the one-line rule must hold, (b). Screen 13 draws the three
     side by side.
3. **Where does Pages live?**
   - (a) The fourth section of the bottom bar (3.5). Cost: on iOS a fourth
     tab and its stack (I1 below); nothing on Android, which has it.
   - (b) A row in the drawer's foot, under Limits. Cost: Android's Pages
     section moves into the drawer; Pages is two taps deep on both apps
     again, behind the yard's settings, which is where the tester lost it.
   - I would take (a), the yardmaster's proposal. Screen 14 draws (b).
4. **What does a member who is no operator see in the foot?**
   - (a) Nothing but the yard's name (and Android's version line). Cost:
     none; a member does not learn that the yard has settings they cannot
     reach.
   - (b) Under the yard's name, one meta line: "Limits and Shell cards are
     the operator's", the first word being the operator's row as question 5
     names it ("Providers and Shell cards ..." on iOS under its option (b)).
     Cost: one string per app.
   - I would take (b): an empty foot reads as missing, and the line answers
     the question before it is asked.
5. **What is the operator's row called?**
   - (a) "Limits" on both; iOS's Providers screen is retitled Limits and
     keeps what it shows. Cost: a title and a label on iOS, and a name that
     misdescribes the screen until iOS has usage windows: iOS's Providers
     holds the provider sign-ins alone, with no limits on it, so a person
     who taps Limits on iOS finds sign-ins and no numbers. Android's Limits
     holds both, which is why the word fits there.
   - (b) Each app keeps its own word: Limits on Android, Providers on iOS.
     Cost: none now; the two apps differ in the row mckean named, and the
     iOS row says truly what it opens.
   - (c) "Limits" on both, and iOS's screen gains the usage windows
     Android's has. Cost: a feature, which the bead leaves out; it would be
     a bead of its own outside this design.
   - I would take (b) now, and (a) once (c) is built: a row should name
     what it opens.
6. **Does one yard alone get a help line?**
   - (a) No: the count in the head ("1 paired") and the Pair another yard
     row under the one yard say enough. Cost: none.
   - (b) Yes, while one yard is paired, one meta line under Pair another
     yard: "Pair another yard to switch between them here". Cost: a special
     case of the drawer and a string.
   - I would take (a).
7. **What does a tap on the current yard open?**
   - (a) A menu on the row (Android's `DropdownMenu`, iOS's `Menu`) with
     Rename this yard and Forget this yard. Cost: the least layout; the
     platform's own control.
   - (b) Two quiet rows that open under the current yard, and close on a
     second tap. Cost: the list moves under the person's finger; more to
     draw and test.
   - I would take (a).
8. **Is a conversation opened from elsewhere Chat, or inside?** A
   notification's tap, a bead card's Ask, a decision's ask preview.
   - (a) Chat, on that conversation: the burger, the crew button and the
     bottom bar, as Android does today (2, "Every conversation is Chat");
     the system Back still returns to the screen before. On iOS the first
     tab's root becomes that conversation (and it becomes the last one
     kept), in place of a push on the Crew stack. Cost: none on Android; on
     iOS part of bead I3. The header gives no back arrow, so the way back
     is the system's alone (Android's Back gesture; on iOS a tap on the
     section left), and opening an ask's conversation leaves the section the
     person was in.
   - (b) Inside: the back arrow, the conversation's own title, no burger and
     no bottom bar, as iOS does today. Cost on Android: a change of
     behaviour and code: a conversation screen that is not a place (a flag
     on `Screen.Conversation` or a screen of its own, `isPlace` reading
     it), `openTarget` and `askAbout` showing that one, `YardScreen`
     drawing it outside the drawer branch with `openCrew` null, and a
     decision about whether such a conversation is kept as `lastWith`;
     their tests change. On iOS it keeps today's push.
   - I would take (a): it is what the reference app does today, costs
     nothing there, and the person lands where the conversation lives;
     mckean's list of inside views (a page, decisions, line and bead
     details) does not name a conversation.

## 6. The beads it would become

None is filed until mckean picks. The two depots do not depend on each
other: each lands in its own order. Each bead that changes a screen is
labelled `eyes` and updates its app's screenshots (the iOS screenshot suites;
Android's numbered page of every screen).

### footplate-android, in landing order

1. **Move the yard switch out of InboxScreen.kt.** Goal: the yard switch's
   sheet, `YardSwitchRow`, `PairAgain`, `RenameDialog` and `ShellCardsRow`
   move to a file of their own (`ui/YardDrawer.kt`), with no change in what
   is drawn. Where to look: `ui/InboxScreen.kt` `YardScreen` (the sheet at
   the `if (sheet)` block), :796, :827. Done when: `InboxScreen.kt` holds the
   places and the crew list alone, the switch draws as before, and the tests
   pass unchanged.
2. **The header and the yard drawer on Decide, Lines and Pages.** Goal:
   `YardHeader` becomes the shared header of 3.2 (burger, the view's name,
   the yard line or word as question 2 decided), and the sheet becomes the
   left drawer of 3.3 (head with the count, the rows, the current yard's
   chevron and its menu, "Pair another yard" as the last row, the foot with
   the yard's name, Limits, Shell cards and the version line, the member's
   line as question 4 decided), in a demo as 3.7. Where to look:
   `ui/YardDrawer.kt` (from bead 1), `YardHeader`, `YardScreen`'s
   non-conversation branch. Depends on 1. Done when: Decide, Lines and Pages
   read their own names beside the burger; the burger opens the drawer; the
   sheet is gone; the screens page shows the drawer with two yards, one yard,
   a member and the demo.
3. **Chat's header: the burger left, the crew sheet right.** Goal: Chat's
   head has the burger (opening the yard drawer of bead 2), the crew member's
   name and state word, and at the right the crew button (with the unread
   dot moved from the menu icon) and the gear; the crew list opens as a side
   sheet from the right, without `YardHeader`. Where to look:
   `ui/ConversationScreen.kt` head row (`openCrew`), `YardScreen`'s
   conversation branch (`ModalNavigationDrawer`). Depends on 2. Done when:
   every place has the same header; the crew list opens from the right; a
   conversation opened from a notification or a bead card's Ask is Chat as
   today, or, if question 8 is answered (b), inside with the back arrow and
   no bar (that case is then this bead's largest part).

### footplate-ios, in landing order

1. **Pages becomes the fourth tab.** Goal: a Pages tab after Lines, with its
   own stack (`Place.pages`, a pages path in `Nav`): the pages list its root
   and a page pushed in it; `LinesRoute.pages` and `.page` leave the Lines
   stack; a conversation's page chip opens the page there; the Pages button
   leaves `YardSwitchView`. Where to look: `Footplate/UI/YardTabs.swift`,
   `Footplate/Model/Nav.swift` (`showPages`), `Footplate/UI/LineScreen.swift`
   (its `.pages` and `.page` destinations), `Footplate/UI/PagesScreen.swift`,
   `FootplateTests/` (the Nav tests). Done when: Pages is one tap from every
   top-level view; the tester's three-tap path is gone. It stands alone, so
   it may land before mckean has answered the other questions, if he wants
   the tester's problem gone first.
2. **The header and the yard drawer.** Goal: `YardPlace` draws the header of
   3.2 (burger, the place's name left-aligned, the yard line or word as
   question 2 decided) on Crew, Decide, Lines and Pages; a `SidePanel` view
   (edge, width, scrim) carries `YardSwitchView` as the drawer of 3.3 (head
   with the count, the rows, the current yard's chevron and its menu, "Pair
   another yard" as the last row, the foot with the yard's name, Limits or
   Providers as question 5 decided, Shell cards, the member's line as
   question 4 decided), in a demo as 3.7; the sheet is gone and
   `Nav.yardListShown` opens the drawer. Where to look:
   `Footplate/UI/YardPlace.swift`, `YardSwitchView.swift`, `YardTabs.swift`,
   `Footplate/Model/Nav.swift`, `Footplate/Model/InboxModel.swift`
   (`InboxState`). Depends on 1 (both change `YardSwitchView`). Done when:
   the four places read their own names beside the burger; the drawer opens
   and closes by burger, scrim and swipe; the screenshot suites show the
   drawer with two yards, one yard, a member and the demo; AGENTS.md's `UI/`
   entry names `SidePanel`.
3. **Crew becomes Chat** (only if question 1 is answered (a)). Goal: the
   first tab's root is the yard's last conversation, the coordinator on a
   first visit, kept per yard in the records as Android's `Kept.lastWith`;
   its header has the crew member's name and state word and, at the right,
   the crew button with the unread dot, which opens `CrewScreen`'s list in
   the `SidePanel` from the right; a conversation opened from a notification
   or a decision opens as Chat on it, or, if question 8 is answered (b),
   stays pushed inside with the back arrow. Where to look:
   `Footplate/UI/CrewScreen.swift`, `ConversationScreen.swift`,
   `Footplate/Model/Nav.swift` (`crewPath`, `openConversation`),
   `Footplate/Yard/` (the records), footplate-android's `Kept.chat()` and
   `ui/ConversationScreen.kt` head for the behaviour. Depends on 2. Done
   when: the first tab opens on a conversation; the crew sheet switches it;
   the tab is named as Android's section; the tests cover the last
   conversation kept per yard and the first visit.
