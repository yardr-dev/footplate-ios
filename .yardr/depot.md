A bead labelled `eyes` (its change shows: a screen, a sheet, a notification) reads the yardr design system first, before it draws anything: `readme.md` in the repository yardr-dev/yardr-design, cloned beside this one on this yard at /Users/mckean/projects/repos/yardr-design. Its tokens, type, marks and the railway vocabulary rule are the brand; copy tokens from `tokens/`, never invent colours or words. SwiftUI and the platform give the shapes and the motion; the colours and the words are yardr's.
A change that moves or adds a module, a target or a package updates AGENTS.md in the same commit.
The phone speaks to a yard through the edge's `/user/*` API alone (docs/api.md and docs/design/2026-10-20-yardr-hosted-050n-one-edge.md in the yardr repository, cloned at /Users/mckean/projects/repos/yardr). Nothing of footplate's Rust or footplate-android's Kotlin is shared or wrapped: a new client on the same protocol. footplate-android (cloned at /Users/mckean/projects/repos/footplate-android) is the reference for behaviour: what a screen does and how it reads the yard; this app follows it unless its bead says otherwise.
The device token is kept in the Keychain, never in UserDefaults, logs or a bead note.
The depot's test command needs no device: it builds and runs the unit tests on the iOS simulator with xcodebuild.
To run one FootplateTests suite while you iterate, use `sh .yardr/test <Suite>` (for example `sh .yardr/test PushRegisterTests`), never an xcodebuild typed by hand on the simulator: only a run through the script holds the lock that keeps two runs from killing each other's test host.
UI tests run through `.yardr/ui-test <Suite>[/<test>]...`, which holds the same lock and a compute ticket and runs every name in one xcodebuild (for example `.yardr/ui-test ChatScreenTests/testAskAboutThisLandsOnChatWithTheDraft`).
A class that needs a paired simulator runs in one call with `AAPairForHand`, against `scripts/fake-edge` with its URL in `EDGE_URL` (README, the by-hand UI tests).
Several FootplateTests suites are several runs of `.yardr/test`.
A run outside the lock shows up as "Test crashed with signal kill" in whatever test the other run was at.
A screenshot suite takes its output directory as `TEST_RUNNER_<X>_SHOTS_DIR` (xcodebuild strips `TEST_RUNNER_` for the test host and drops an unprefixed `<X>_SHOTS_DIR`, which the script refuses before it runs anything), for example `TEST_RUNNER_CREW_SHOTS_DIR=$(mktemp -d) sh .yardr/test CrewScreenshotTests`.
The gate boots the simulator anew and sets it to dark appearance at each run, so a turn or an appearance left by an earlier run or a walk by hand doesn't carry over.
The gate's simulator (the iOS 26.3 runtime) draws every emoji as a boxed question mark, wider than the emoji is: the runtime lacks the font file, and the app is not at fault. A shot with emoji from it shows neither the emoji nor the width of its line, so say so beside the shot (footplate-ios-rg1b).
A targeted run that executes no tests fails, naming the suite: a name that matches nothing is a typo, not a pass, and a skipped test is not an executed one, so a suite that skips every test fails too.
A test that needs a real iPhone is run by hand and named in the bead's note as not run by the gate.
A session that needs a simulator uses the gate's (`sim=` in `.yardr/test`), which a run of either script boots, and leaves it running.
A session that needs another device boots one that is shut down.
It never uses a simulator it finds booted other than the gate's: `xcrun simctl list devices booted` shows every depot's.
Before your last step (advance, note or give up), run `scripts/sims-down <your bead id>`.
It shuts down the gate's simulator and any UDID you name after the bead id, unless another footplate-ios session is running or a gate run holds the simulator lock.
A session that booted another simulator itself names it there (`scripts/sims-down <your bead id> <udid>`); other booted simulators belong to other depots and stay up.
Put its output line on the note.
A session that finds the gate's simulator booted while no footplate-ios session is running runs it too, before it starts its own.
