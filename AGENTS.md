# footplate-ios

footplate for iOS (Swift, SwiftUI). Product behaviour: `README.md`. Design
notes: `docs/design/`. The yard's side of the protocol (`docs/api.md`, the
`/user/*` calls and the `/user/events` stream) and the edge that relays it
(`docs/design/2026-10-20-yardr-hosted-050n-one-edge.md`) live in the yardr
repository, not here. footplate-android is the reference for behaviour.
`.yardr/depot.md` holds the yard's rules for builders.

## Layout

One sentence or one file's entry a line, not wrapped, with a blank line between, so that two beads can add here without a conflict.

A new thing is an entry of its own beside what it belongs to, never a clause inside another entry.

`Footplate.xcodeproj` is hand-kept, with filesystem-synchronised source folders and no external dependencies.

`Config/Debug.xcconfig`, `Config/Release.xcconfig` and `Config/Edge.xcconfig` hold build settings.

Targets: `Footplate` (SwiftUI app, iOS 18+, iPhone and iPad), `FootplateTests` (unit tests, run by `.yardr/test` on the named iPhone simulator), `FootplateUITests` (UI/instrumentation, run by hand through `.yardr/ui-test`, never by the gate: it takes several `<Suite>` or `<Suite>/<test>` names in one run, passes `EDGE_URL` on for `scripts/fake-edge`, and names the exported attachments with `scripts/ui-test-report`), and `NotifyService` (the notification service extension that fills a closed phone's wakes in, over the shared core in `Push/` and its neighbours listed in the project).

`FootplateTests/Tokens/` vendors the design tokens for the theme test.

The iPad layout is a readable single column; its simulator run is by hand.

The app has one window (`UIApplicationSupportsMultipleScenes` is false in `Footplate/Info.plist`, and a test reads the built app's): several would share one `AppServices`, so one going to the back would stop the stream the other reads, and a letter sent and its reply would not show.

`.yardr/test` first runs the hermetic `scripts/test-*.py`, named-suite runs too: `scripts/fake-edge` parses `FootplateTests/FakeYard/Canned.swift`'s answer table line by line, and `scripts/test-fake-edge.py` fails a reshaping it cannot read.

A run with no suite name then leaves the simulator out where only documents changed since the merge base with `origin/main` (`scripts/simulator-needed` names the paths); a landing always runs it.

A builder who must kill a simulator process scopes the match to their own run's UDID or container, never a bare name match: the gate simulator is shared.

Under `Footplate/`:

- `App/`: app entry point and shared scene composition.

- `API/`:

  - the edge (Kratos sign-in, logout and session identity lookup, pairing).

  - one paired yard's client and events stream.

  - the wire types:

    - `Approved`: what an approval answers, the pairing of a pairing card, which it answers once and nothing prints, and what the card's follow-on commands did.

    - `Follow` is one of those commands, which ride with a card in its `follows`.

    - `Settings` reads the yard's three switches, `shell_cards`, `general_cards` and `auto_upgrade`, each empty where the yard tells none.

    - `SwitchChange` is what `SetSwitch` answers, which `YardClient.setSwitch` sends with `weighed` only for on.

    - `ScreenLine` is a line of a session's screen stream, `YardClient.screen`, which `openLines` opens plain or sealed as it does the events stream.

    - `WritingLine` is a line of a crew member's text as they write it, `YardClient.writing`: the screen's path and stream under another query, and nothing prints its text.

    - `Found` is what `Search` answers, `YardClient.search`.

  - the refusal reading.

  Over a transport seam that `URLSession` implements.

  `FootplateTests/FakeYard/` implements the same seam in the tests.

  `Demo/` serves a made-up yard on it.

  `Channel.swift` and the bound `NoiseChannel.xcframework` beside it are the device's channel to a yard that pinned its key, and the PAKE a typed code is redeemed through (`Edge.pairPAKE`, never plain at the edge): `ChannelBinding/` at the root holds the Go binding over `flynn/noise` v1.1.0 and the yard's own `spake2-go` v0.0.1 (see its README; the bound versions and the binding have not been independently reviewed); `fakeedge/` under it is the by-hand stand-in's yard half (PAKE and `/user/e2e` over the binding), spawned by `scripts/fake-edge`.

- `Session/`: one follower per paired yard, with `load`, the stream after the head, the retries, the clock and the network watch, and the `Followed` seam the screen models read a followed yard through; `FootplateTests/Session/` follows the fake yard.

- `Model/`: screen models and navigation (`Nav`, `PairModel`, `SignInModel`, `InboxModel`, `ConversationModel`, `DecisionsModel`, `DecisionModel`, `LineModel`, `SearchModel`), the inbox board (`Board`) and the boards' keeping (`Mailroom`, which reads each yard's queue open-only, and whole only where the Decide place shows the decided history).

  The crew sheet draws `Board.sections` (`CrewSections`): this yard's crew, linked yards' parties and this yard's people, newest letter first, each group under a head but the linked yards' (`CrewGroup.folds`), and under the list, on a foot, the person's notes and the yard's row.

  The linked yards stand behind one row that opens and shuts them, shut at each opening of the sheet (a `@State` of `CrewScreen`), which says their unread together while shut (`CrewGroup.unread`), so that the crew button's dot does not lead to a list that shows none.

  A row of the list says `Row.listWord`, its state word less `idle`, which Chat's header still says, and `Row.unread` as a number; one with no letter is at least 48 points high, and one line below the accessibility text sizes.

  From `.accessibility1` up a row of the list stands as one column (name, state word, the letter's first line, then the time with the unread at its right), the name and the state word on as many lines as they need; the foot's two rows keep their two columns at every size, since the foot stands outside the list's scroll.

  A linked yard's party has a row only once a letter names it: the phone reads no `Peers`.

  A pull on the list is `Mailroom.refresh`: the follower's `retry`, and the crew, the notices and the open asks read again.

  The first tab is Chat (`Place.chat`), whose root is one conversation, the last one opened in the selected yard (`Kept.lastWith`, kept per yard on the plain shelf by `Records.rememberConversation`, which publishes nothing, and dropped with the yard), else the yard's coordinator once its board is read (`InboxModel.chatRoute`, Android's `Kept.chat`; a first visit keeps nothing, so a launch asks the yard again), else none, when `InboxState.nothing` says the yard is not read.

  Where no word says why (`InboxState.loading`), Chat, Decide and Crew draw `Loading` in that sentence's place.

  `InboxState.chat` (`ChatHead`) is the route with the crew member's state word and whether it is `waiting on you` for the header, and `InboxState.otherUnread` is the crew button's dot (`hasOtherUnread`: unread in any row but Chat's).

  `Nav.openConversation(yard:with:)` is the one way a conversation is opened: from a row of the crew sheet (`InboxModel.open`), a notification's or wake's tap, a decision's Ask about this or a bead card's Ask.

  It selects the yard, keeps the conversation as Chat's, selects the Chat tab and shuts both panels (`yardListShown`, `crewShown`, of which `showYards` and `showCrew` open one and shut the other); Chat has no path to push onto.

  `shownOf` takes `InboxModel.chat` for the conversation on screen, and `AppServices` tells the notifier again when the kept one or a board changes.

  `ConversationScreen` hands `open` that same conversation (`standing`), and one Chat does not stand on is refused: the old conversation's screen can appear once more after the new one did.

  An open ask whose `default` the yard sends is no wait (`OpenAsk.waitsOnPerson`): a count, a badge, a state word or a notification that calls the person reads `Board.waitingAsks`, never `Board.open`; `DecisionsModel` draws such asks, and the ones the yard took, as two quiet groups, and `DecisionModel` says a default on a card.

  The yard drawer's rows of the yard's three switches, Shell cards, General cards and Upgrade notices (`InboxState.switches`, a `SwitchRow` each), stand for the device that is its yard's operator's.

  `SettingSwitch` is the one type of a switch: its key, label, sentence, on and off values (Upgrade notices is `auto_upgrade`, `notify` or `off`) and whether on takes the unlock.

  `Board.switches` keeps the ones the yard told, by switch: none for any other device, a member's among them; Shell cards always for an operator's (`Board.isOperators`), off where the yard tells none; and the other two only where the yard tells them, since a yard that does not is from before them and has no row for them.

  The yard's `setting_changed`, which has the setting's own value, and its answer (`Mailroom.told`) move them.

  `InboxModel.turn(_:on:)` turns one, the change underway kept by yard and switch: off at once, and Upgrade notices on too; Shell cards and General cards on only after the phone's unlock and then with `weighed`, which a cancelled unlock never sends and a phone with no screen lock cannot give.

  A yard that refuses the call as one it does not have says footplate's old-yard sentence (`SettingSwitch.refusal`).

  The drawer's foot is the selected yard's: an operator's has the Providers entry (`InboxState.providers`) and those rows; a yard that is read and has this device no operator's (`InboxState.notOperator`) has one line in their place, and a yard not yet read neither, since until then the two cannot be told apart.

  `ProvidersModel` is the Providers sheet the entry opens: it reads `ProviderStatus` and `Providers` (with `skip_models`, which a yard from before it refuses and is asked without) side by side, each drawn as it answers, and `usageSections` puts each account's windows under it (the `limits` rows of its `sources` with its provider and login) and the rows no account claims after them; no login is in any text.

  The rules of a window (used up, over pace, its amount, name and time words) are `Model/Limits.swift`, after footplate-android's `Limits.kt`; a Sign-ins row's word comes from the kind's accounts where the yard tells them, else from `signed_out` and `signed_in` as before.

  The header's yard line and the drawer's count read `InboxState.headYard`, `headUser` and `yardsCount`.

  `CardAnswers` holds Pick, Approve, Give, End and the confirm in front of each (`passingTheGate`: the unlock, or the ask's number typed back) for the `AnswerCard` it is passed, Decide's: `DecisionModel` is its `CardKeeper`, told what became of the answer.

  A conversation answers nothing but the question under a live letter (`LiveTurn`).

  One `DecisionModel` serves every card, each in a screen of its own (`.id(route)`: a screen SwiftUI keeps for a changed route does not appear again, so its card would not be opened).

  A replaced card's screen can go, or appear once more and go, after its successor's opened, so a screen leaves only its own card (`leave(yard:bead:ask:)`) and `open` refuses one the decide path does not end on.

  A pull on a card is `refresh`, the bead read again with what is chosen and typed left alone; a read that a later one cancels says nothing on the card.

  A conversation's asks stand each once (`ConversationState.rows`), each as a card that opens the ask in Decide (`AskRow`: `AskPreview.lead` over `about`, drawn selected where it is the one last opened, `ConversationState.openedAsk`): under the first letter shown that names the ask, else, in its asker's conversation, at its `since` between the letters (`put`).

  A card is an `AskPreview` made from the queue's row alone, open or decided (`askPreview(of:)`, `became`), so no bead is read for an ask; the whole queue is read only where a card needs it (`readWholeQueueIfNeeded`: an ask shown here left the open list, or a letter names one the board does not list).

  `Mailroom.work` holds which crew member works (and since when the app first saw it) or is blocked, none for a yard not up or after the app was in the back (`forgetWork`), and the conversation says it on a line under its last letter, a view of its own that ticks by itself.

  On the operator's device the working line of a crew member of the yard ends with what their session did last (`SessionAction`): `ConversationModel.followAct`, a task that lives as long as the line is visible, asks at once and 10 seconds after each answer, and stops when it is scrolled away or covered by a panel, sheet or the session's Screen.

  It writes `crewAct`, which `thread` does not read.

  An act done more than 30 seconds before the spell of work began is not said (`actWords`; `Board.workingFrom`, the `at` of the event that began the spell, which a yard read anew keeps), and a yard that says no is not asked again until it is read anew.

  The answer a crew member writes stands last in their conversation, in that line's place, until its letter comes: `Model/Writing.swift`, after footplate-android's `Writing.kt`.

  `WritingFollower` holds the stream while `ConversationModel.followWriting` runs, which the screen does while it is shown and the app is not in the back; a yard's no is asked again only by a letter sent or another visit.

  `ConversationModel.growing(under:)` is what of it stands under the letters drawn: an answer to a letter of the person's in this conversation that no letter's `answered` names yet; the view hands it the letters, so that no line of the stream reads `thread`.

  `ConversationScreen` draws letters and rows from `ConversationModel.thread`, and the composer, a view of its own, from `composing`.

  A letter that went leaves the front of the draft, and the composer's field takes the same off its own text (`ComposerShown.went`), which may hold a key the draft has not heard of yet.

  `Model/LiveTurn.swift`, after footplate-android's `LiveTurn.kt`, is what the person may do about the turn on show: answer the card the member waits for, where two buttons say all that is asked, and Stop the turn (`InterruptSession`, the operator's alone).

  `quickQuestion` says which card that is: the bead says `open`, two options stand beside "You decide", neither needs words, one pick, and there is no file, weight, run, secret, follow-on, identity, depot push or code, in the queue's row and on the bead; any other card is today's row.

  `LiveTurn` reads a card's bead once however often the conversation is opened (a failed read again at the next visit), sends one pick with no words, `weighed` false and `shown` 0 and then reads the queue whole, and remembers a yard with no `InterruptSession` as `noReact` does.

  While the question stands the ask has no row: `thread` takes it out after `placement`, so that `readWholeQueueIfNeeded` still sees it, and reads `WritingFollower.askedCard`, set only where it changes, never `written`.

  Once the card is decided the state reads Working whatever the stream still says.

  Neither `thread` nor the screen's `body` reads anything a keystroke writes, else each keystroke redraws every row (`testReadingALongConversationStateStaysCheap`).

  A letter the person sends from the thread as it stands comes up from the composer when its event brings it (`ConversationModel.sentLetters`; the yard answers a send with no seq), unless less motion is asked for; no other letter moves.

  A scroll to the foot goes no further than the top of a letter the person sent while an answer was being written, so that the answer under it, which can be taller than the room, does not take the letter off the screen; every scroll to the foot asks `footScroll` as it runs.

  A thumb's tap (`ConversationModel.react`) sends `React`, with an empty emoji to take the person's own back, and draws nothing before the `reaction` event.

  `letterRow` says what stands under a letter.

  `mergedLetters` puts the board's reaction changes on every letter shown, the pages' too, since the board holds no letter of the person's own from before it was read.

  A yard that answers `React` as no such method is remembered while the app runs, and its letters show no thumbs.

  An ask's films and then its pictures stand over its question (`DecisionState.filesOverQuestion`), its texts and other files under the context (`filesUnderContext`), whatever its bead; `pictures(openedAt:)` is what the viewer swipes through.

  A card's `follows` are commands that run with it: `DecisionModel` draws each, numbered, below the card's command or under the option whose pick runs it, and an approval or a pick says how many it drew as `shown`, which the yard holds it to; the count is taken from the rows drawn, at the press, and never read again after the unlock.

  A code card (`shows_code`) shows a value: `DecisionModel` reads it with `LoginCode` once a visit and holds it on the `AnswerCard` alone (`ShownCode`; `LoginCode` prints no value), and `AskCodeView` draws it, with `ShownValue`.

  `DecisionsModel` stands the asks that wait as the desktop's Decide column does (`decideOrder`): the beads newest first by their newest ask, each bead's asks in the order they were asked; `Board.open` keeps the yard's order for the counts and the notifications.

  A card says over its question which ask it is (`askLine`), and at the right of that line `CopyIcon` copies the whole card (`cardText`: the question, the context as written, the options, or what it proposes where it is approved; never a code card's value or what is typed).

  Its question and context are selectable, with no menu of the app's on a hold.

  Its recommended option says why under its own row (`Choice.why`; `recommendedLine` where no option holds the recommendation).

  A card's bead opens in two sheets, one `DecisionSheet` value of `DecisionModel` (a button, or a chip in the context, sets it; `open` and `leave` clear it): About, the description whole and a page for each bead the ask is about, read once by `readAbout`, and Activity, the own bead's notes newest first (`activityNotes`, the desktop's `feed_order`); a button is left out where its sheet would be empty (`DecisionState.hasAbout`, `.activity`).

  `PairingSitting` holds the types and words of the QR screen of a pairing an approval opened (the door a pairing card says, the minutes left, why none is shown), and `DecisionModel` holds that pairing in memory alone.

  `LineModel` holds the Lines place: the overview, a line's route map and a bead's card with the bead's details (the pictures of its notes among them, for the Media grid) and its web view link.

  Beside them stand:

  - the conversation's pictures:

    - `Images` shrinks one for a letter and reads the clipboard's for Paste picture.

    - `Pictures` keeps the ones shown, by hash.

    - `NotePictures` asks for the ones a bead's notes carry, for the bead card and a decision's sheets.

    - `ConversationState.pictures` lists those of the letters shown for the viewer, each a `ViewedPicture` keyed by its letter and place, since one file may stand twice, and `openPicture` takes that key.

  - its other files (`Files`): a row's words and size, the name a saved file goes under, and `stageFile`, which fetches a file, checks it and writes it as `<hash>/<name>` under `tmp/saves`, which the app empties at launch: for the Files dialog to move, as `ConversationModel.saveFile` has it, or for `Films`, one for every Play of an MP4 on a letter, a note or a card, handed down by the environment: it ends a recording before the player opens and takes the file away after.

  - `Links`: the web addresses in a card's words, and the asks a letter names, of which `ConversationModel` puts each under the first letter that names it.

  - `Markdown`, which reads a letter's words into the blocks they are drawn as, as the desktop's `markdown.rs` does and over Unicode scalars as it does.

  `SearchModel` is the search of the selected yard, made anew for each sheet (`Nav.searchShown`): it asks `Search` 300 ms after the words last change, drops an answer to older words, looks further only by the last row, waits for a follower that is not there yet, asks a yard that was away once more when it is back, and holds the words in memory alone.

  A found depot or line shuts the sheet, empties the lines stack and goes to `LineModel.openFound`, which opens a line as its route map only where the board holds one flow of that name in the depot, at the first read where none is read yet; a crew member's goes to `Nav.openConversation`; a bead's opens in `BeadSheet` over the results.

  Every `Nav` method that takes the person elsewhere shuts the search.

  `PageLinks` opens a kept page's address, tapped in the app's own words (a letter, a note, a card's question or description, a page's comments and version note), in the page view where a paired yard lists that page for this phone's user:

  - `pageAddress` reads the two shapes a page's host serves (`https://p-<n>.<domain>/`, the current version, and `/v/<n>/`, version n).

  - `resolve` asks each paired yard's `pages()` at the tap, no list kept and 3 seconds at most, for the row whose `host` is the address's (case ignored, an empty host never).

  - a hit closes the open sheets, runs the tap's `closing`, selects that yard and pushes the page (`Nav.showPage`; its `PageRoute.version` is taken by `PagesModel.open` at a visit's first read).

  `closing` shuts what the tapping screen holds in its own state, out of the open sheets' reach: `PageView`'s sheet, for the words of its comments and information.

  Any other address, and a miss, a failed yard or a wait that ran out, goes to Safari as before, the sheet staying up, as do a page's own links inside `PageWebView`.

  A page's outside links are `PagesModel`'s: `open` asks `LinksOfPage` after the page and the rows, and the menu's Outside links (`PageOutsideLinks`) stands where the yard answered (a later read takes it away on the yard's no alone).

  A link's address (`OutsideLink.address`, where the yard tells it, and `MadeOutsideLink`, neither of which prints it) is in the model alone, dropped with the page (`leave`); the one just made goes with another link and with taking it back too.

  A row's Copy takes its own without drawing it; `ShownValue` draws the one just made with Copy and Share, as a code card's value, under "It is shown this once" only where the list read after making holds none (`PagesModel.madeShownOnce`).

  A session's Screen, the operator's alone (`Board.opensScreen` for a crew member's conversation, `BeadCard.session` for a bead's), is `ScreenModel`: one task that follows the pane's stream, or reads the pane every 2 seconds where the stream is not answered 200, with the head's words in `ScreenStanding`; `AppServices.wentToBack` ends it and `setForeground` starts it again.

  What it shows is a `PaneScreen`, rows of styled cells: `Pane` has the cells, the escape reader and the read of a `SessionScreen` answer (`paneSnapshot`), and `PaneGrid` the screen as the stream's frames change it, after footplate's `ansi.rs` and `grid.rs` and held to the same recordings (`FootplateTests/Panes/`).

  `ConversationModel` also holds the composer's dictation: the microphone's gate, a recording's state machine and the words it writes into the draft, over the `Speech/` seam.

- `UI/`:

  - SwiftUI screens:

    - Pair.

    - Sign in.

    - Chat (`ChatScreen`): the first tab's root, the conversation under the header with the crew member's state word and, as its one icon, the crew button, `CrewButton`, which has the accent's dot for unread mail elsewhere.

    - Crew (`CrewScreen`): the crew list, the body of the crew sheet, over its own head.

      Its list's first row is Watch screen, which opens the Screen of the crew member Chat stands on, on the operator's device alone (`ChatHead.screen`); `TabsView` hands the sheet the act, since the sheet stands outside what the tabs set in the environment.

    - Decide.

    - Decision and its About and Activity sheets (`DecisionSheets`).

    - Conversation.

    - Providers (`ProvidersScreen`): each account's usage, a bar for each window with its pace tick, over the Sign-ins rows.

    - Search (`SearchScreen`), the sheet the magnifier, `SearchButton`, at the end of the header of Decide, Lines and Pages opens.

    - `BeadSheet`, a bead's card in a sheet, which a conversation's chip and a found bead open.

    - the Lines place's Lines, Route map, Bead card and Media, the grid of a bead's note pictures.

    - `MediaScreen.swift` also has `PictureViewer`, which shows every opened picture, a conversation's, the grid's, a note's and a Decision card's, one swipe apart, and draws a `FullPicture` only for the one shown and those next to it, so that no other holds a whole decoded image.

      Its pager is a scroll view snapped picture by picture, since `.paging` rests off centre where there are safe areas at the sides.

      It is made anew at each width with its offset at the page shown, since `scrollPosition` alone neither opens there nor keeps it on a turn.

      A paged `TabView` would leave a page it turned from as it was drawn, decoded picture and all.

      Its Share, and a deck's Save as PDF, open the system's sheet through `ShareSheet.swift`.

  - the tabs:

    - `YardTabs`.

    - `DemoTabs` with the demo's banner.

  - the chrome the places share:

    - `YardPlace` stands the one header (`PlaceHeader`, with the `BurgerShape` burger, a word beside the title where Chat has one, and one icon button at the end: Chat's crew button, the magnifier on the others) over each place's root and hides that root's navigation bar, since a system bar cannot hold the title over the yard line (a view pushed on a place keeps its own bar and back button), and whose `LeftOutWhileTypingSideways` leaves that header, and the demo's banner, out while a phone held sideways has its on-screen keyboard up.

    - `SidePanel`, one overlay over the tabs that takes the edge it comes from (leading for the yard drawer, trailing for the crew sheet Chat's crew button opens, `CrewScreen`), at 85 per cent of the width and at most 360 points over a scrim, which a scrim tap, Back (Escape or the accessibility escape) or a swipe toward its edge shuts and nothing opens from the screen's edge, where the system's back is.

      The swipe that shuts it presses nothing, since every row, button and switch in it takes its press through `PanelPress`, which acts once the touch is over and only where the panel still stands.

    - `YardSwitchView`, the yard drawer `YardTabs` puts in it (the file keeps the name of the sheet it replaced): the yards, the current one's row a menu with Rename this yard and Forget this yard, Pair another yard last, and a foot with the Providers entry and the yard's switches, pinned under the list where that leaves the list room for two yards and its last row, and after the rows, in their scroll, elsewhere (a small phone, a large text size).

  A row of the app's own at a screen's top-left, with no system bar over it, takes `clearOfWindowControls` (`PlaceHeader.swift`), else an iPad window's red, yellow and green controls lie over it and take its taps.

  `Loading` is the control for a read under way, the system's indicator with its words said to a screen reader alone.

  - The shared controls:

    - `NoteFiles`: a note's pictures, films and files under its words.

    - `FileRow`, a letter's file or a note's film with its Save and Play, or a card's film with its Play as a box over the row (`boxed`), whose player `presentFilm` in `FilmPlayer.swift` presents by UIKit over whatever stands, for the system's own Close.

    - a letter's foot is `ConversationScreen`'s, `LetterFoot` (what `letterRow` says: `CopyIcon` and, under another's letter, two thumbs, then the time and the emoji).

    - its pictures, equal square tiles in a wrapping row (`FlowLayout`).

    - the composer's picked pictures the same tiles smaller, each with its cross until a send carries it, `ComposerShown.tiles`.

    - a tile draws a preview its own size, which `PicturePreview` makes by ImageIO off the main actor and `PicturePreviews` keeps in memory alone (16 MB, by the picture's hash or the pick's id), so that the main actor decodes no original for a tile.

      `FullPicture` stands that preview where the whole one will, until `byPreparingForDisplay` has decoded it.

    - `ConversationScreen`'s `ConversationTail` is what stands under the last letter, the live answer or the line of work, and alone reads what the stream writes.

    - `LiveLetterView` draws the live answer as the letter it becomes, its state's words in the room of a hidden `LetterFoot`, so that nothing moves as the letter takes its place.

    - It also draws the question of the card waited for, in the box of a decision, and Stop at the end of the state's words, in the foot's room, so that it adds no height.

    - A button of the question takes a tap only once it has stood still on the screen for half a second (`StillGate`).

    - `KeepingPlace`, in `ConversationScreen`, keeps the reader's place on the scroll view itself, in the pass that lays the new height out: over an older page, and at the foot while the live answer grows or is replaced, where an animated scroll would trail it.

  - `PagesScreen`: the Pages place, the fourth tab: the selected yard's pages list as the root of its own stack, and the page viewer pushed over it, its versions and comments.

    A version's films are counted on a line over the page that opens them in a Films sheet, and a tapped link of the page to one opens it (`PagesModel.films`, `PageNavigation.file`).

    A comment may point at one slide or frame of a version (`CommentPage`; `PagesModel` holds the "Comment on" choice and marks the place by appending `pageMarkStyle` to the page after its hash check, read at the element's fragment).

    A conversation’s page chip opens the page there, and so does a kept page's address tapped in any screen's words (`proseLinks` reaches `PageLinks` through the `\.pageLinks` value `TabsView` sets from its `links`, which `DemoTabs` gives the demo's own), and the yard drawer has no Pages button.

  - `PageWebView`: the shown version's HTML, in WebKit with a data-only content rule, and scripts off unless the yard sends the page a scripted policy; a tapped HTTP(S) link opens in the browser; a pull at its top opens the page again, `PageHTML.pull` on a `UIRefreshControl`, none while a deck is presented.

    The page's own players play the version's films.

    `PageSchemeHandler` answers a film's name at the page's address with the range asked, from a file `PagesModel.pageFilms` fetches once a view and `dismantleUIView` removes.

    A page with films is served `media-src 'self'`, and the inert one's sandbox then has `allow-scripts`, which WebKit's player needs: `script-src 'none'`, `allowsContentJavaScript` and the delegate still hold the page.

  - `BoardFit`: a page the yard names a board: it opens zoomed out to its width, and pans and zooms natively.

  - `SessionScreenView`: a session's Screen, dark in both looks, hung by `screenCover` on the tabs and on a conversation's bead sheet, never on the button that opens it, which goes when the session ends.

    - in it `PaneView`, a scroll view that draws only the cells in sight, each character at its own column.

  - `DeckBar`: a page the yard names a deck, `BlobRef.pageKind`: the bar under it, Present over it, in landscape by `PushAppDelegate`'s one flag, and Save as PDF through the web view's print formatter.

    `Deck` scrolls that web view a band, its height, a slide, and puts the slide back once a new size is laid out.

  - `PairingQR`: the QR screen of an approved pairing, its QR drawn by CoreImage from the yard's string as it stands.

  - `MessageText`: a letter's words drawn by their `Markdown` blocks, a code block with its Copy.

  - the scanner.

  - theme.

  - resources (catalogue, Plex fonts and licence).

- `Unlock/`: which picks pass the gate and its reasons as plain functions (turning Shell cards or General cards on passes it too), and the `LAContext` prompt behind its protocol.

  The prompt's usage string, `NSFaceIDUsageDescription`, is in `Info.plist`.

- `Notify/`: what is told of as plain functions with the 3-second burst, the local notifications threaded per yard and row through `UNUserNotificationCenter`, and the tap opening the app on that yard and there; `FootplateTests/Notify/` drives the rules and the bursts.

- `Push/`: waking a closed phone — the content-free wake and its link, the per-yard checkpoints and wake landings the app group shares with the extension, the wake engine that fills a wake in through `Notify`'s rules, and the registrar that keeps the relay's rows through the edge while the system lets the app notify, and undoes them at a launch where it does not; `FootplateTests/Push/` drives them against the fake yard.

- `Speech/`: dictation in the composer, heard on the device and nowhere else:

  - the plain gate, words and event types and the `Dictation` seam the recording is made through (`Dictation.swift`).

  - the phone's recognizer over it (`SpeechDictation.swift`: `SFSpeechRecognizer` for the system's current locale, every request made by `dictationRequest()` with `requiresOnDeviceRecognition` set, and an `AVAudioEngine` microphone that is open only while a recording stands; the on-device recognizer can return only the stretch since a pause, so `Transcript` and `fold` keep the whole recording together across results).

  Its two usage strings, `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`, are in `Info.plist`, and a missing one crashes the app at its prompt.

  `FootplateTests/Speech/` holds the fake recognizer and the plain pieces' tests; the recording's state machine is tested in `FootplateTests/Model/` through the fake.

  The recognizer's own prompts and engine are walked by hand in a simulator (`FootplateUITests/DictationScreenTests`, on a fresh install: a simulator's microphone is the Mac's, which may have none), and its words checked on an iPhone.

- `Yard/`: the account and per-yard records in the Keychain, and on the plain shelf the yard's name for itself and the last conversation opened there, the QR read, and the pairer (sign-in, pairing, forgetting).

- `Demo/`: the demo yard behind Try a demo on the Pair screen, for a person with no yard (and for App Review):

  - `DemoYard` is a made-up yard's state and writes:

    - its three switches, of which Shell cards and General cards take an on only with `weighed` as a yard's do.

    - `DEMO_ASKS=1` in a UI test's launch environment adds a run, a weighty, a secret, a sign-in code, an identity and a mapping ask.

    - `DEMO_ASKS=many` fills the yardmaster's thread with asks, thirty its letters name and a hundred decided ones they do not, and `DEMO_PICTURES=large` puts a phone screenshot that `DemoPicture` draws on each of six letters near its foot, both for `ConversationPerfTests`.

    - `DEMO_FILM`, an MP4 in base64, stands on a letter, a note and an ask for `FilmScreenTests`.

  - `DemoTransport` the `HTTPTransport` that serves it in memory (no `URLSession`, no request leaves the phone).

  - `DEMO_MAIL_HELD`, a UI test's, is how many milliseconds `DemoTransport` takes to answer each letter, so that the app is typed on while one goes (`ComposerScreenTests`).

  - `DemoScreen` the recorded screen its running sessions show.

  - `DemoWriter` the answer its yardmaster writes live to each letter, with a tool run in the middle, which `DemoTransport` streams and then posts.

  - In the middle of the first one the yardmaster asks once for a command (`DemoYard.askPermission`), goes on after either pick, and can be stopped, when what was written is posted saying so.

  - `Demo` the app's models over it, on records in memory, with no registrar, so leaving it leaves no token, saved yard or push registration.

  `FootplateTests/Demo/` drives them.

`NotifyService/` holds the extension itself: a thin `UNNotificationServiceExtension` over the shared core, with its own `Info.plist` and entitlements beside it.

`ChannelBinding/` holds the Go module the channel is bound from (`flynn/noise` v1.1.0 under the design's framing, and `spake2-go` v0.0.1 under the yard's pinned suite for a typed code's PAKE), its tests held against the yard's half and the yard's recorded run, and the README that says how the committed `Footplate/API/NoiseChannel.xcframework` is rebuilt.

`.yardr/` holds the flow, roles and simulator gate; `docs/design/` holds design decisions; `docs/appstore/` holds the App Store listing: five texts, the iPhone and iPad shots that `FootplateTests/Demo/StoreShotsTests` makes by hand, and a README that maps each to its App Store Connect field.

A change moving or adding a target, module, package or folder updates this section in the same commit.

## TestFlight

`scripts/testflight` archives the Release configuration and uploads the
build to App Store Connect, for mckean's iPhone and iPad. A per-build run
is the yardmaster's or mckean's, never a builder's: on a clean checkout of
`main`, with the API key's IDs in the environment,
`ASC_KEY_ID=<key id> ASC_ISSUER_ID=<issuer id> scripts/testflight`. The
script builds a snapshot of `main`'s commit, exported to a temporary
directory, so a landing mid-build cannot change the source; the build
number is that commit's count, set by the script and never committed.
`scripts/testflight --no-upload` archives and exports locally without
uploading. The `.p8` stays in `~/.appstoreconnect/private_keys/` and is
never copied, committed, printed or noted.
