# footplate-ios

footplate for an iPhone: an iOS app onto a yardr yard. It pairs with a yard
by a code, puts the yard's decisions in front of you to answer where you
are, and carries the conversation with the crew, as the desktop
[footplate](https://github.com/yardr-dev/footplate) does on macOS and Linux
and [footplate-android](https://github.com/yardr-dev/footplate-android) does
on Android. The footplate is the cab floor a locomotive driver stands on:
the place a person drives their yard from without a terminal.

It speaks to the yard through the edge at `https://my.yardr.dev`, which
relays `/user/*` calls and the `/user/events` stream to the yard a device is
paired with. The protocol is yardr's `/user/*` API; the yard runs as it
does. No code is shared with the other footplates: this one is Swift drawn
with SwiftUI on the same protocol.

Chat, Decide, Lines and Pages each open on one header: a burger at the left,
the place's name beside it, and under the name one line, the yard and the
user (`south · jo`). Where the yard is not up, the word of where its follow
stands takes the user's place, in the accent; where signing in again or
pairing again would put it right, a tap on the word opens that screen. The
burger opens the yard drawer, which comes in over the place from the left, and is
shut by a tap outside it, by Back, by a swipe toward the left or by choosing a
yard; nothing opens it from the screen's edge, where the system's back is. The
drawer lists the paired yards under a head that counts them (`2 paired`; `1
demo` in the demo). A tap on another yard selects it, shuts the drawer and
leaves the person in the place they were in. The current yard's row is a menu
with Rename this yard and Forget this yard, and Pair another yard is the last
row. Under the list, on its own surface, stands what is the selected yard's: on
a device that is its operator's the Providers entry and the yard's switches
(Shell cards, General cards, Upgrade notices), and on a member's one line, that Providers and Shell cards are the
operator's.

Providers shows what each account of the yard has used of its allowance: a
section for each, such as `Anthropic · jo@example.com`, with the plan, how old
the yard's word is, the groups and crew that run on it, and its usage windows. A
window says how much is used, draws a bar with a tick where the yard would have
it by now, says `Used up` where nothing is left, and says when it resets. Usage
no account claims stands after them under its provider alone, as all of it does
on a yard that tells no accounts. Below, under Sign-ins, each harness has its
sign-in word and button, and an account of another way whose sign-in is lost
says so in its own section. The usage is drawn as soon as it is answered,
without waiting for the list of harnesses, and a refusal of either stands in its
own part.

At the right of the header of Decide, Lines and Pages a magnifier opens a search
of the selected yard: beads, depots, lines and crew members, asked 300 ms after
the typing stops, by titles and names, with the matches under their heads. The
last row looks inside the beads, and then inside older closed beads too. A bead
opens in a sheet over the results; a depot or a line shuts the search and stands
on Lines, and a crew member opens in Chat. A yard that is away keeps the words
and the rows and is asked again when it is back, and a yard too old to search
says so. The words typed are kept nowhere. Chat's header has no magnifier.

A phone held sideways has little height, so while its on-screen keyboard is up
the header is left out, and the demo's banner with it: the conversation and what
is being written keep the room. They come back when the keyboard shuts or the
phone is turned upright. A drag from a conversation's thread down into the
keyboard shuts it.

Chat, the first tab, is one conversation: the one the person last opened in
the selected yard, kept for each yard on the phone, and the yard's coordinator
on a first visit (the yardmaster, where the yard names none). Its header's name
is the crew member's, with their state word beside it (`waiting on you`, in the
accent), and at the right one icon, the crew button, dotted in the accent when
mail is unread in another conversation. It opens the crew sheet from the right,
over the tabs as the drawer comes from the left, and only one of the two stands
at a time. The sheet lists the crew, newest letter first, in groups
(`This yard's crew`, `Linked yards`, `People`), with the person's notes and the
yard's row on a foot. The linked yards stand behind one row that opens
and shuts them, shut each time the sheet opens and saying their unread while
shut. A row says a crew member's state word, though not `idle`, which the
header still says, and the unread as a number; one with no letter is a single
line. On the operator's device, Watch screen stands first in the list for the
crew member Chat is with. A tap on a row makes that conversation Chat's and
shuts the sheet, as does a notification's tap, a decision's Ask about this and
a bead card's Ask. Switching yards in the drawer shows that yard's own
conversation. Until a yard is read, and where none was opened in it, Chat says
so and opens none.

A person has one account, and a yard another person owns and made them a
member of pairs beside their own, signed in as themselves: from a scanned
pairing QR that names it `owner/yard`, or from the code the yard's pairing page
shows as text, typed with the yard's name as `owner/yard`. The header and
the yard drawer call it `lab — member of alice's yard`. When its owner removes
the membership, the yard leaves the phone with one sentence that says so. A
member's code came through the yard's web page, which the edge carries, so the
edge could read it: before Pair the phone says so, and that the pairing is as
private as that page.

A code typed or read aloud pairs through a PAKE (SPAKE2, RFC 9382). The phone
and the yard run it on the code and swap their channel keys under the key it
derives, so the edge that relays the run reads no code, token or key. It gets
one online guess at the code a run, and a recorded run gives it nothing to test
candidates against. That holds for a code that never crossed the edge, such as
one shown on the yard's own screen; a code that came through the yard's web
page, a member's for one, crossed it, and the run seals nothing against an edge
that read the code. A typed code is never redeemed plain at the edge. A yard
that takes no run (no channel key, or older than the PAKE) is said so with the
code unspent, and the person scans the QR its operator opens instead. A scanned
QR with no fourth field keeps its plain redemption, and so does a yard of your
own address. The PAKE is the yard's own `spake2-go`, bound the way `flynn/noise`
is (`ChannelBinding/`). It states it has had no formal audit, and nothing here
claims one.

The yard drawer says how each yard's calls go. A yard paired through its
channel key, or through a typed code's PAKE, reads `sealed (paired)`. A yard
paired before the channel gets a key made on this phone, registered under its
token by one call that crosses the edge plain; once the yard has taken it the
yard reads `sealed (in place)`, with a line under it: an edge that cheated when
this phone registered its key could read its calls, and Pair again by QR gives
full protection. A yard that refused the key reads `could not be sealed` for
that launch and is asked again at the next; its calls stay plain meanwhile, and
pairing it again by QR seals it. A yard whose calls go plain says nothing: one
of your own address, one paired with a QR that held no channel key, and one
whose key is still waiting to be registered.

A paired yard can be given a name of the person's own, since the name the
edge gives it, or its address's host and port, tells few yards apart. Rename
this yard, in the menu of the current yard's row in the drawer beside Forget
this yard, sets it for the selected yard, and clearing it brings the old name
back. The header, the drawer and the notifications that name a yard show it,
and a yard of another account keeps its `member of …'s yard` note beside it.
The name stays on the phone: no yard is told it.

The yard's operator can let the yardmaster file a card that runs one shell
command on the yard's machine. The Shell cards switch stands in the yard
drawer's foot, for the selected yard, on a device that is its
operator's and on no other (a member's has none), with the app's own sentence
under it: the yardmaster may ask you to run a shell command on this yard's
machine, you see the whole command before you approve it, and the yard cannot
check what it does. Turning it on is behind the unlock, Face ID, Touch ID or
the passcode, and goes to the yard with `weighed` only once it is passed; a
phone with no screen lock says so and turns nothing on, and a cancelled unlock
sends nothing. Turning it off goes at once. What the yard refuses is said under
the row in its words, and a yard from before the switch says that it is, with
the command that turns it on on its own machine. The row stands as the yard
tells it, here or on the yard's machine.

Two more switches stand under it. General cards lets the yardmaster file a card
that runs a yardr command with no card of its own, and turning it on is behind
the unlock as Shell cards is. Upgrade notices has the yard mail its operator
when a new release of yardr is out, installs nothing, and goes at once both
ways. A yard that tells neither is from before them, and the drawer has no row
for them.

The decision card links the sign-in page. The login's one-time code can be
given on any link. Any other secret, one field per asked name, is given
only where the yard is reached sealed. Both are behind the unlock;
elsewhere the card shows the command to run on the yard's machine.

A phone already paired can pair another device of its user. A `user device
pair` decision says under its weight which door its approval crosses: sealed
to this phone, where the yard's channel was pinned at its pairing, so that the
edge carries the answer unread; otherwise with the token in the clear, so that
the code is to be shown to the device and to nobody else, since whoever
carries the approval could spend it first. Approving it, behind the unlock,
answers the pairing it opened, once, and the card gives way to its QR screen:
the QR for the new device to scan, the code beside it for one with no camera,
the minutes it is good for, and End, which ends the pairing. The QR and the
code are held in that screen's memory alone, and leaving the screen, the end
of the ten minutes and End drop them. Nothing writes or logs them, the code
cannot be copied, and neither is drawn while the app is out of the front, so
the system's snapshot for the app switcher holds neither. End is the user's
own: the yard serves it to a device for its own user's pairing alone, so an
operator's approval of a member's pairing is told where to end it, on the
yard. The new device scans the QR as it scans any pairing's, pinning the
yard's channel key from its fourth field and redeeming the code sealed, or
types the code.

On the device of the yard's operator, a session's Screen opens over the app:
from Watch screen, first in the crew sheet of a crew member's conversation, and
from the card of a bead that a session works. It shows what
the session's pane shows, read only and with no keyboard, and each change as it
happens. Its head has the session's name and how the screen stands to the
pane's now: `Watching live. Keys go nowhere`; `Read every 2 s`, where the yard
gives no stream, an older yard among them; `Not updating`, with the reason; or
`Ended`, with the yard's words and the last screen under it. A crew member's
Screen goes on by itself once their session has started again. The text has one
size and no row is wrapped: it opens at the pane's bottom left and scrolls both
ways, and a turned phone shows more columns. The stream is open only while the
Screen is and the app is in front. A member's device has neither entry.

A phone with no yard to pair can look around in a made-up one: the Pair
screen's Try a demo opens a demo yard with some crew, mail, a few beads, a
recorded Screen for each session that runs and one question to answer, under a banner that says it is made up and has Pair
a real yard to leave by. Its yardmaster answers each letter as it is written,
with the same words each time; in the middle of the first one it asks for a
command, and goes on after either pick. The demo lives in the app: no request leaves the
phone in it, what is sent or answered in it stays in memory, and leaving it
leaves nothing behind (no token in the Keychain, no yard in the saved list,
no push registration).

A phone signed in with no yard paired, because its pairing was refused or
left, holds a session and has no yard tabs to forget a yard in. Its Pair
screen says whom it is signed in as, and Sign out there ends the session at
the edge and deletes every record, as forgetting the last yard does. iOS
keeps a Keychain item when the app is deleted, so without it the session
would outlive the app. Where the edge does not answer the logout, the records
go all the same and the screen says the session was not ended.

A bead opened from the lines place shows what the yard holds of it, its
labels, description and notes, with its page in the web view one tap away
for the rest; a yard the account is only a member of has none, the edge's
web view being its owner's alone.
The Pages tab, after Lines, lists the pages published for you in the yard
shown; a conversation's chip for a page opens it there. So does a kept page's
address (`https://p-<n>.<domain>/`, with `v/<n>/` after it for version n)
tapped in a letter, in a bead's description or notes, in a decision's
question and context, or in a page's own comments and version note, where a
paired yard lists that page for you: the phone asks each yard's pages at the
tap, waiting three seconds at most, and opens the page of the yard that lists
it, switching to that yard and closing the sheet it was tapped in. Any other
address, a stranger's page on the same domain among them, and a yard that fails
or does not answer in time, open in the phone's browser as before, the sheet
staying up, as do the links in a page. The viewer draws
the shown version's HTML on iOS 18.6 and later, with network loads blocked, and
runs its scripts only where the yard sends the page a policy for them. A tap on
an HTTP or HTTPS link opens it in the phone's browser. A page with HTML fills
the screen, its comments, versions and information in sheets: each reads the
page again as it opens, and on a pull down, as the page does at its top.
A version's MP4 films play in the page's own players too: a tap on a player's
play button opens the system's full-screen player, and a page with its scripts
off fetches nothing of a film before that. A line above the page says how many
films there are, and a tap on it, or on a link of the page to one of them, opens
them in a sheet, each with its Play.

The page's originator or an operator finds Outside links in that menu: the
links that show the page to someone with no account, until each ends. Copy link
is another address, which asks for a sign-in. The sheet has a row for each link
that stands, with what it shows, the day it ends, who made it, Copy where the
yard tells its address (the row does not draw it) and Take back, and a form for
another: the current version and later ones, or one version alone, for 1, 7 or
30 days. It asks for no confirmation or unlock. A new link's address stands at
the sheet's head, whole, with Copy and Share; where the yard does not tell it
again, as a yard from before it kept addresses does not, the sheet says it is
shown this once. The app holds addresses in memory alone and drops them when you
leave the page. A yard that does not answer the call has no such item.

A page the yard names a deck stands above a bar instead: previous, which slide
of how many, next, and Present. With the page's scripts running the page draws
the number itself. Present shows the slides alone, in landscape with the screen
kept lit: a tap on the left or right third of it, or a swipe either way, steps
one slide, and a tap on the middle shows previous, next and Close. A deck's menu
has Save as PDF, which hands the share sheet a slide, and each slide's notes, a
page each.

A note that carries pictures draws them under its words, on the
bead's card and in a decision's Activity and About alike, and a tap opens one full
screen, with who wrote the note and when; its MP4 films are rows with a Play, and
its pages and other files are told by name. A bead's card whose notes
carry any picture has a Media row under its labels, Media · 3 for three, which
opens all of them in one grid, the newest note's first; a tap opens one full
size, to swipe to the next and the previous, with who attached it and when. A decision's card says over its
question which ask it is, who asks and how long ago (`yd-links · ask 3 ·
yardmaster · asked 2h`), shows the ask's context, and under it two buttons that
open its own bead in sheets, as the desktop's card has them under it: About, the
bead's description whole, then one row for each bead the ask is about, whose tap
opens that bead's description and notes; and Activity · 3, the bead's notes,
the newest first, each with the time it was written. A button is left out where
its sheet would be empty, and a bead named in the context opens About at that
bead. An ask's own films and pictures stand over its question, the films first:
a film as a box the card's width with a large Play, its name, size and Save under
it, which opens the player as a letter's Play does; one picture as wide as the
card, two or more in one row that scrolls sideways, where a tap opens the one
tapped and a swipe goes on to the others. Its texts and other files stand under
the context. The question and the context can be selected by the system's own hold,
and the icon at the right of the line over the question copies the whole card:
the question, each context line as written, and each option with what it costs,
or what the card proposes where it is approved and not picked. A code card's
value is never in it. The recommended option says why under its own row; a
recommendation none of the options holds stands past them. Where the yard says a
pick needs words
(a move back, an answer, a question), the words field says `Words needed with
this pick` once it is chosen, and Pick waits for them. Ask about this stands
under Later and Decline, which opens the coordinator's conversation with the
bead's id first in its draft. A run card shows the command, its description
and each file it carries, each opened whole.

While something is read for the first time, the system's loading indicator
stands in its place, with no words: in Chat, Decide and the crew list until
the selected yard is read (a yard that is away says why instead), in a
conversation until its first page is in, on a decision's card until its bead
is, and on a session's Screen until the pane is. A pull down reads again the
Decide list (the decided history with it), a decision's card (what you chose
and typed stays), the crew list (the yard is tried now too) and the Pages list,
which keeps its rows meanwhile. A page is pulled at its top, a deck or a board
like any other, except while a deck is presented.

A code card is an ask with a value only you are to see: a page link's address,
or the code of a harness's device sign-in. The card draws it under its context,
after `Only you are shown this. Copy it now.`, whole and selectable, with Copy
and Share, and is then answered with its own option, Done; sharing answers
nothing. The phone asks the yard for the value each time the card is opened,
keeps it nowhere else and drops it as you leave the card, and does not draw it
while the app is not in front. The loading indicator stands while it asks, the
yard's own sentence where the yard refuses, and `The yard did not answer. Open
this card again to ask again.` where no answer came.

The Decide list shows what waits and nothing else. It stands the asks that wait
newest first, the beads by their newest ask and each bead's own asks in the
order they were asked, and where none waits, a mark over `Nothing waits for
you.` Under them come the two groups of the asks that name a default (below),
and last one row, `Decided` with its count, which opens the decided ones in
place, one line each. The row is shut each time Decide comes into front. While
it is shut, the ask you decided last on this phone stands under it, with what
the yard recorded, until you leave Decide, select another yard or decide the
next one. A yard not read yet says so in place of the list, with no mark.

A tap on a decided line, the one under the shut row among them, opens its card,
and Back returns to the list as it was. The card shows what was asked, the
options with every picked one marked, the words that went with it and the bead's
About and Activity. It offers nothing to answer with, but for a card the yard
took by default, which has its Change (below). An ask declined, put aside or
taken back marks no option.

A card may carry follow-on commands: run asks the yard filed to follow it, which
run with it, in order. The card draws each under its own, after `then, on
approval:`, numbered in the order they run, the command whole with what it does
and, where it is weighty, its weight (the card's own weight holds theirs, so a
pick of a question whose option carries a weighty one passes the unlock first).
On a question each stands under the option whose pick runs it, as `When option 1
is picked:`. An approval or a pick tells the yard how many it drew, and the yard
refuses one that did not draw them all, in its own words, which the card shows
as it shows any refusal. After an approval the card stays and says how many ran
after it and how many wait, `Ran it, then 2 more` or `Ran it; 2 wait:` with the
yard's reason; the ones that wait are cards of their own in the Decide list.

An ask may name a default and a time: if nobody answers by then, the yard takes
that option as its own answer, and the agent that asked goes on with it. Such
an ask is no wait. It is not a card among the ones that wait, it is in no count
that calls you (the Decide tab's, a yard's `N to decide` in the drawer, a crew
member's `waiting on you`) and it makes no notification; a default the yard
drops, which leaves a plain wait, is all of those again. The Decide list keeps
these asks in two quiet groups of rows between the waiting ones and `Decided`.
`Will take their default` holds the open ones, soonest first, each with what the
yard takes and when. `Taken by default` holds the ones the yard took in the
last three days, newest first, until a pick of yours replaces the yard's; those
stand among the decided too. A default the yard takes while the list is in
front moves its row from the first group to the second at once. An open card of
such an ask says under its options `No answer by 15:04: takes 2 · After Friday`, with
the day first where the time is not today, and marks the option `default`,
quietly, beside `recommended`. Nothing is preselected. An open card of an ask
that takes several picks starts with its recommended options ticked. A card the
yard took says `Taken by default at 15:04: 2 · After Friday`, the time being
when the yard took it, and has Change. On a plain ask, Change opens the
options with the standing pick chosen and sends it as Pick does; the yard
records it as yours.
On a closed bead a pick is refused, so the card says `The bead is closed, so the
default stands.` and has no Change. An ask that takes several picks has a box on
each option, where ticking `You decide` clears the others and ticking another
clears it. Pick sends every ticked option, and Change opens with every standing
pick ticked. A yard that sends none of these fields is drawn as before.

A letter's words are selected by the system's own hold, as a card's are. Under
each letter stands a small copy icon, always shown, with the time beside it: it
copies the whole letter as it was written, its marks and code fences with it. A
letter with no words has no copy icon.

Under another's letter a thumb up and a thumb down stand after the copy icon. A
tap gives the yard's 👍 or 👎, a second tap takes it back, and the one you gave
is filled, on a quiet ground. The emoji others gave stand after the time, as
does one of yours that no thumb shows; your own letters show the others' alone.
Where the time and the emoji do not fit beside the icons, they go on to a line
of their own. The phone draws a reaction when the yard's event comes back. The
yard's notices have no thumbs, and a yard without the `React` call loses them at
the first tap, with nothing said. Any other refusal is said under the field of
the conversation the thumb was tapped in.

The plus under the field adds pictures to the letter being written, up to ten:
from the camera, where the phone has one, from Photos, or, while the phone's
clipboard holds a picture, with Paste picture, which takes the pictures copied
there, a screenshot or one from another app. iOS asks whether footplate may
paste, and where you say no, nothing is attached. Each stands in a row over the
field with a cross that takes it back, and is made smaller before it goes, which
drops its location.

A letter's pictures are drawn under its words and open full size on a tap. The
phone draws each tile from a small preview, made in the background and kept in
memory, so that opening and scrolling a thread does not wait for large pictures
to decode; an opened picture shows its preview until the whole one is decoded.

An opened picture is a screen of its own, from a conversation, a note, the Media
grid or a Decision card alike. Close or a tap shuts it, and a pinch zooms. From a
conversation a swipe goes to the next and the previous picture of the letters on
screen, oldest first, with its place (`2 of 3`) above and the sender and the
letter's time under it. Your own says the time alone. It reads no older letters,
so the swipe stops at the oldest one read. Share, at the right of the screen's
head, opens the system's sheet on the picture as a file, which has Save Image,
Copy and the apps that share it. Saving asks once to add to Photos, and the app
never reads the library.

Each of a letter's other files is a row of the file's name and size with a Save. Save
asks the yard for the file, checks it against the hash it is named by and
offers it to the system's Files dialog, which asks where it goes; one save
goes at a time, a row shows its progress, and a file the yard no longer holds,
bytes that are not the file or a place that would not take it are said under
the row (`not saved: …`). The phone opens and previews none of them.

A video that is an MP4 plays inside footplate: its row has a Play beside the
Save, and so has its row on a note, on a bead's card or in a decision's Activity
and About, where there is no Save. Play fetches the file and checks it as Save
does, and opens the system's player over the screen, playing at once and
sounding with the ring switch off; a recording in the composer ends first, and
its words stay. Close comes back to where the row was, and the file is taken off
the phone. The row says why a film did not come (`not played: …`), or `The film
does not play on this phone.` There is no picture-in-picture, and nothing plays
on in the back. Any other video is a file like the rest.

While a crew member writes an answer to a letter of yours, the answer grows
under the last letter as it is written, and becomes the letter when that comes,
in the same place. Under the words stands what they are doing: `Writing`, or
`Working` while a tool runs. Where they wait on a question, it is `Waiting on
you` when the ask is yours to answer in Decide, `Waits for the operator` when it
is the operator's, and `Asks at its own chat` when it stands only on their own
screen. The line that says how long they have been working is not drawn
meanwhile. Only an answer to a letter in this conversation is shown, and only
while the conversation is on the screen. One that no letter follows goes 20
seconds after it was finished. At the foot of the thread you stay at the foot as
it grows; scrolled up, you stay where you are. VoiceOver reads the words once,
in the letter. A yard that does not send the text as it is written shows the
conversation as before.

Where the card they wait for asks for nothing but one of two things, such as a
permission (`Allow once` or `No`), it stands under the words: the question, the
card's lines and the two options as buttons. A button takes a tap once it has
stood still for half a second, so that a tap meant for something else allows
nothing, and one tap answers, as a pick in Decide does. A tap beside the buttons
opens the card in Decide, which has `You decide` too. The card has no row in the
conversation while it stands there. Any other card, one with a file or a weight
among them, stands as its row. On the operator's phone, `Stop` at the end of the
words that say what they are doing cancels their turn at once, with no second
question; it is off until what they are doing changes. A yard from before the
call shows no `Stop`.

An ask stands in the conversation of the agent that asked it, once, open or
decided: under the first letter that names it, as `ask 3` or `ask 3 on
yd-links`, or, where no letter does, by itself between the letters at the time
it was asked. While older letters wait to be read, so do the asks older than
the ones on the screen. As on the desktop, a number two beads share and an ask
the yard does not list stay plain words. The yard's notices carry none.

It is a card with a chevron, and a tap anywhere on it opens the ask in Decide,
where it is answered; back from there goes to the Decide list, and the
conversation waits in Chat. The conversation answers nothing and reads no bead,
ask text or picture for an ask: a card is drawn from the queue's own line. Under
a letter it stands between the letter's words, or your own bubble, and the
icons and time under them.

The card leads with the question's first line, over `Waiting on you · ask 3 ·
asked 2h`, with `secret ask` for a secret, which shows no value, and `run ask`
for a command. One the yard will take the default of does not say it waits:
under the question stands `ask 3 · No answer by 15:04: takes 2`, with the
numbers of the picks alone. A decided one has no surface and leads with the
answer behind a tick (`Land it today`; a default the yard took keeps its line,
`Taken by default at 21:40: 2`), or with what became of it (`declined`), over
`ask 3` and its question. The card you opened last in a conversation is marked
with the accent while its ask is open, until you open another card or another
conversation. Both lines are one line each, cut at the end, so the cards are one
height; with a text size of 1.3 times the default or more, the first line wraps
to three. At the two largest text sizes the second line of a card that waits on
you shrinks before it is cut, to 0.7 of its size at the least, so that its
`Waiting on you` stands whole.

Tracked in the yard as the `footplate-ios` depot. `.yardr/` holds its flow,
roles and merge gate. Every change is reviewed twice before it lands:
against its bead, then for security alone.

## Build and test

Open `Footplate.xcodeproj` in Xcode 26.3 and run the shared `Footplate`
scheme. The app supports iOS 18 and later on iPhone and iPad. It pairs
with a yard by a scanned or typed code and signs in at the edge; after
pairing it opens Chat, which waits for the yard to be read.
The chat, decide, lines and pages places are built.
The project uses platform frameworks only and needs no generator or package
installation. For a physical device, select your signing team in Xcode.

Run the depot gate from the worktree:

```sh
sh .yardr/test
```

It first runs the script tests (below), then builds the app and runs
`FootplateTests` on iPhone 17 Pro simulator
`7EC91353-EDF5-4E93-B644-46A44BA6CFCB`. A missing simulator fails the gate.
Where only documents changed since the merge base with `origin/main`
(`docs/`, `.yardr/` but for its `test` and `ui-test`, and a `*.md` file at
the root), a run with no suite name stops after the script tests and passes;
a landing always runs the simulator.
xcodebuild passes environment to the test process only with the
`TEST_RUNNER_` prefix, so the screenshot suites take their output
directory that way:

```sh
TEST_RUNNER_LINE_SHOTS_DIR=$(mktemp -d) sh .yardr/test LineScreenshotTests
```

Every gate run, a named suite's too, first runs the script tests,
`scripts/test-*.py`, none of which touches a simulator or signs anything; the
gate stops at the first that fails and names it. `scripts/test-testflight.py`
exercises the TestFlight snapshot and cleanup with a throwaway repository and
a fake `xcodebuild`; it does not sign or upload a build.
`scripts/test-gate.py` exercises the gate's failure diagnosis (a mute failure
prints the result bundle's summary and path) and this script step, with fake
`xcodebuild` and `xcrun`. `scripts/test-simulator-needed.py` covers which
changes leave the simulator out, in a throwaway repository.
`scripts/test-ui-test.py` does the same for
`.yardr/ui-test` and the helper that names its attachments,
`scripts/ui-test-report`. `scripts/test-fake-edge.py` is the stand-in edge's,
below. For a focused run, run one alone: `python3 scripts/test-gate.py`.

The theme test compares the catalogue's dark and light appearances and the
phone type roles with vendored yardr-design tokens, and checks the bundled
fonts are registered. `FootplateUITests` runs separately by hand, against the
stand-in edge below.

## The by-hand UI tests

`scripts/fake-edge` stands in for the edge on loopback: Kratos's sign-in
and logout, one account's pairing, `/user/me`, every `/user/call/<Method>`
answered from `FootplateTests/FakeYard/Canned.swift`'s board, the
`/user/events` stream with a heartbeat every 25 seconds, and a page per
bead. It checks no credentials and serves `127.0.0.1` alone. A typed code
pairs through the PAKE and a paired device calls sealed, as through a
yard: that half is the Go yard-helper (`ChannelBinding/fakeedge/`, over
the channel binding), which the script starts with `go run` and routes
`/user/pair` PAKE bodies and all of `/user/e2e` to; the board stays in
Python, which the helper forwards opened inner calls back to, with the
yard the outer call names in `X-Edge-Yard`. A yard the app names
`owner/yard`, which the same code pairs when typed as `alice/lab`, answers
Settings with that owner as its operator, so the phone is a member there and
its drawer's foot is the member's line. Go must be
on `PATH` (`brew install go`); without it the stand-in refuses to run.
It prints its URL, for the build's `EDGE_URL`, and every request to
standard error:

The gate runs `scripts/test-fake-edge.py` (`python3 scripts/test-fake-edge.py`
runs it alone), so a change to `Canned.swift` that the stand-in cannot read
fails the gate. It checks that values in its JSON responses and bead pages
stay data, that the asks queue is answered whole (`UserAsks`) and open-only
(`UserOpenAsks`) as `Canned.swift` names them, and that PAKE bodies and the
channel route to the yard half. The gate does not run the yard half's own
test, which needs Go on the runner: run `go test ./fakeedge/` from
`ChannelBinding/` by hand to check the yard half pairs a typed code, serves
a sealed call and tells the upstream which yard asked.

```sh
edge_dir=$(mktemp -d)
scripts/fake-edge >"$edge_dir/url" 2>"$edge_dir/edge.log" &
edge_pid=$!
cleanup_edge() {
  kill "$edge_pid" 2>/dev/null || true
  wait "$edge_pid" 2>/dev/null || true
  rm -rf "$edge_dir"
}
trap cleanup_edge EXIT
```

`.yardr/ui-test` runs the UI tests, never an `xcodebuild` typed by hand,
which takes no lock and can kill a gate run's test host. It takes one or
more names, each a `<Suite>` or a `<Suite>/<test>`, and runs them in one
`xcodebuild` on the gate's simulator, under the gate's lock and a `yardr
compute` ticket, building for `EDGE_URL` where that is set. A name that
runs no test fails the call, and is named. `FootplateUITests/AAPairForHand`
pairs the simulator with the stand-in before the class under test runs
(XCTest runs classes alphabetically, so it goes first) and leaves the app
on the Chat tab. A run goes:

```sh
EDGE_URL="$(cat "$edge_dir/url")" .yardr/ui-test AAPairForHand LineScreenTests
```

The stand-in speaks the PAKE and the channel through its yard half,
so `AAPairForHand`, which types a code, pairs against it; the classes
after it start from a paired simulator. The screenshots, and what XCTest
attaches itself, are exported to the directory the script prints as
`attachments:`, each as `<Suite>-<test>-<attachment name>`, numbered where
two are equal, with `manifest.json` naming them.

`LineScreenTests` checks that the app reads the canned line board from
the stand-in edge. `MediaScreenTests` opens `yd-gate`, whose notes carry
three pictures that the stand-in makes and serves by their hash, to its
Media grid, and swipes through them full size. Its test of a
conversation's picture, its swipes, its Share and Save Image, enters the
demo instead, so it wants an app with no yard paired, and skips where one
is: run it by itself,
`.yardr/ui-test MediaScreenTests/testADemoConversationsPicturesSwipeShareAndShut`.
`CrewSheetScreenTests` opens and shuts the crew sheet's Linked yards row, for
which the demo has no linked yard, so it runs after `AAPairForHand`.

The shell trap stops the edge by its pid and removes its files when the
shell exits, including after an interrupted test run.

Every call boots the simulator anew, since a crash of its SpringBoard under
an earlier run can leave it unable to turn. It also uninstalls the build
it is about to install and resets its privacy first, so it starts unpaired
and unanswered: a class that needs a pairing runs in one call with
`AAPairForHand`. A restarted
stand-in, whose yard half mints a new channel keypair every run, is then
no trouble, as no call keeps the last one's pairing. The run leaves the
simulator in dark appearance, as the gate sets it.

`PairScreenTests` walks the unpaired journey, so it runs without
`AAPairForHand`. So does `DemoScreenTests`, which walks the demo from the
first screen and out again, and needs no stand-in edge: the demo answers
in the app (`.yardr/ui-test DemoScreenTests`). `SessionScreenTests` opens a
session's Screen in the demo the same way, `SearchScreenTests` searches the
demo, and `LiveAnswerScreenTests` writes to its yardmaster and reads the answer
as it grows, at the foot and scrolled up. `ComposerScreenTests` taps the demo's
software keyboard, takes a word from its suggestion bar and types a comma while
the demo holds the letter's answer (`DEMO_MAIL_HELD`), so it wants a simulator
with no hardware keyboard connected; one that has only seen one, as the gate's
has, will do. Nothing runs the stand-in from the gate: the UI tests stay by
hand.

The build settings live in `Config/`. The default edge is
`https://my.yardr.dev`; overriding `EDGE_URL` automatically changes the app's
bundle identifier to `dev.yardr.footplate.edge`, so a test build installs
beside the production app. Its Pair screen shows the test edge's host.
The display name stays **yardr footplate**. For example:

```sh
xcodebuild build -project Footplate.xcodeproj -scheme Footplate \
  -destination 'generic/platform=iOS Simulator' \
  EDGE_URL=https://test.yardr.dev
```

The exact default URL maps to `dev.yardr.footplate`; every other value gets
`.edge`. In an xcconfig URL use `https:/$()/host` to avoid its `//` comment
syntax. Tokens in `FootplateTests/Tokens/` and the theme assets are copied
from yardr-design; update both together when that design changes. The Plex
font licence ships with the app in `Footplate/UI/Resources/Fonts/OFL.txt`.
