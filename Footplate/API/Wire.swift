import Foundation

// The answers of design 3.1's calls, as docs/api.md in yardr has them
// and footplate-android's Wire.kt reads them. A field the yard adds is
// passed over, a field it leaves out is its default, and null where a
// list is promised is the empty list.

extension KeyedDecodingContainer {
    func string(_ key: Key, _ fallback: String = "") -> String {
        do { return try decodeIfPresent(String.self, forKey: key) ?? fallback } catch { return fallback }
    }

    func int64(_ key: Key, _ fallback: Int64 = 0) -> Int64 {
        do { return try decodeIfPresent(Int64.self, forKey: key) ?? fallback } catch { return fallback }
    }

    func bool(_ key: Key, _ fallback: Bool = false) -> Bool {
        do { return try decodeIfPresent(Bool.self, forKey: key) ?? fallback } catch { return fallback }
    }

    func list<T: Decodable>(_ key: Key, of type: T.Type) -> [T] {
        do { return try decodeIfPresent([T].self, forKey: key) ?? [] } catch { return [] }
    }

    func optional<T: Decodable>(_ key: Key, of type: T.Type) -> T? {
        do { return try decodeIfPresent(T.self, forKey: key) ?? nil } catch { return nil }
    }
}

/// A JSON value of an event's `data`, whose fields depend on its kind and
/// which a client passes over when it does not know them.
enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

extension JSONValue: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    var text: String {
        if case .string(let value) = self { return value }
        return ""
    }

    var number: Int64 {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int64(exactly: value) ?? 0
        default: return 0
        }
    }
}

/// Who a device's token is, as `GET /user/me` answers.
struct Me: Equatable, Sendable {
    /// The user every call is made as: `actor` and `name` of the calls.
    var user: String
    /// The device's name.
    var saidBy: String = ""
    /// The yard's name.
    var yard: String = ""
    /// The yard's coordinator, whose conversation the bead card's Ask
    /// opens. A yard older than the field answers none, and the Ask
    /// goes to the yardmaster.
    var yardmaster: String = "yardmaster"
}

/// What a yard answers a pairing code with: the device token, the one
/// time it is anywhere, and what `/user/me` says of it from then on.
/// A pairing redeemed sealed holds a push registration voucher
/// beside the token (docs/api.md, "A registration voucher"), a
/// statement signed and not concealed; a plain answer holds none.
/// The phone asks afresh inside the channel when it registers, so
/// this one is named and not kept.
struct Paired: Equatable, Sendable {
    var token: String
    var user: String = ""
    var device: String = ""
    var yard: String = ""
    var voucher: String = ""
}

extension Paired: CustomStringConvertible {
    var description: String {
        "Paired(token=<token>, user=\(user), device=\(device), yard=\(yard))"
    }
}

/// The pairing an approval of a `user device pair` card opened, as that
/// approval answers it (`pairing` of docs/api.md's `ApproveAsk`): what a
/// new device scans or types, and when its code runs out. It is the
/// call's return and nothing else: the yard answers it once, to the
/// approver alone, and reads it back to no one, so whoever holds this
/// value holds the only copy. Nothing prints it: its description, its
/// debug description and its mirror leave the code and the QR out, as
/// `Paired` leaves out a token.
struct Pairing: Equatable, Sendable {
    var user: String
    var device: String
    /// As it is shown, `XXXX-XXXX`.
    var code: String
    /// Where the device reaches the yard.
    var address: String
    /// The yard's name at the edge, where the address is the edge's.
    var yard: String = ""
    /// When the code runs out.
    var expires: Date
    /// The yard's channel public key, base64url, where it has one.
    var channelKey: String = ""
    /// What the QR holds, drawn as it stands: the address, the code,
    /// the yard where the address is the edge's, then the channel key.
    var qr: String

    /// The pairing of an approval's `result`, or nil where it holds none
    /// that can be shown: no `pairing`, or one with no address, code or
    /// QR, an unreadable expiry, or a QR that does not carry those same
    /// address, code, yard and channel key. A code with no end would be
    /// drawn for longer than it is good; a mismatched QR would pair a
    /// different code or yard from the one this screen says.
    init?(result: [String: Any]?) {
        guard let wire = result?["pairing"] as? [String: Any] else { return nil }
        func text(_ name: String) -> String {
            (wire[name] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        let code = text("code")
        let address = text("address")
        let yard = text("yard")
        let channelKey = text("channel_key")
        let qr = text("qr")
        var expectedQR = "\(address)#\(code)"
        if !yard.isEmpty { expectedQR += "#\(yard)" }
        if !channelKey.isEmpty { expectedQR += yard.isEmpty ? "##\(channelKey)" : "#\(channelKey)" }
        guard !code.isEmpty, !address.isEmpty, !qr.isEmpty, qr == expectedQR,
              let ends = parseInstant(text("expires")) else { return nil }
        user = text("user")
        device = text("device")
        self.code = code
        self.address = address
        self.yard = yard
        expires = ends
        self.channelKey = channelKey
        self.qr = qr
    }

    init(user: String, device: String, code: String, address: String, yard: String = "", expires: Date, channelKey: String = "", qr: String) {
        self.user = user
        self.device = device
        self.code = code
        self.address = address
        self.yard = yard
        self.expires = expires
        self.channelKey = channelKey
        self.qr = qr
    }
}

extension Pairing: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String {
        "Pairing(user=\(user), device=\(device), code=<code>, qr=<qr>)"
    }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: ["user": user, "device": device])
    }
}

/// What signing in at the edge answers: the session token, the account
/// it signed in as, and the account's handle, which the edge names its
/// own yard by (empty where the answer holds none).
struct SignedIn: Equatable, Sendable {
    var session: String
    var account: String
    var handle: String
}

extension SignedIn: CustomStringConvertible {
    var description: String {
        "SignedIn(session=<token>, account=\(account), handle=\(handle))"
    }
}

struct Settings: Equatable, Sendable {
    var `operator`: String = ""
    /// A whole number in a string; absent when the yard has set none.
    var blobMaxBytes: String = ""
    var filesMax: String = ""
}

struct User: Equatable, Sendable {
    var name: String
    /// The user's mail is read through this seq.
    var cursor: Int64 = 0
    /// The same for the user's notifications.
    var notificationCursor: Int64 = 0
}

struct CrewMember: Equatable, Sendable {
    var name: String
    var enabled: Bool = false
    /// `stopped`, `running` or `failed`.
    var state: String = ""
    /// `working`, `idle`, `blocked`, `unknown`, or empty when none runs.
    var status: String = ""
    /// Whether the running session sits at its harness's login screen.
    var loginScreen: Bool = false
}

/// A file a letter or a bead's note carries.
struct BlobRef: Equatable, Sendable {
    var hash: String = ""
    var kind: String = ""
    var bytes: Int64 = 0
    var name: String = ""
}

/// A file mail carries, by the hash `PutBlob` answered and the base name
/// the person gave it.
struct MailFile: Equatable, Sendable, Codable {
    var hash: String
    var name: String
}

struct Reaction: Equatable, Sendable {
    var from: String = ""
    var emoji: String = ""
}

/// One mail, of an inbox or a conversation.
struct Letter: Equatable, Sendable {
    var seq: Int64
    var at: String = ""
    var from: String = ""
    var to: String = ""
    var text: String = ""
    var read: Bool = false
    var reactions: [Reaction] = []
    var files: [BlobRef] = []
}

struct Inbox: Equatable, Sendable {
    var mail: [Letter] = []
    /// All the unread, shown or not.
    var unread: Int64 = 0
    /// The seq of the newest unread, 0 when none is.
    var last: Int64 = 0
    /// Who the unread are from, in the order they first wrote.
    var from: [String] = []
}

/// A part of a conversation, oldest first, and whether the yard has
/// older mail of it than this.
struct Page: Equatable, Sendable {
    var letters: [Letter]
    var more: Bool
}

/// One notice of the yard to a user, apart from every conversation.
struct Notification: Equatable, Sendable {
    var seq: Int64
    var at: String = ""
    var kind: String = ""
    var bead: String = ""
    var text: String = ""
    var read: Bool = false
}

struct Notifications: Equatable, Sendable {
    var notifications: [Notification] = []
    var unread: Int64 = 0
    var last: Int64 = 0
}

/// What a mapping ask maps: a pick writes a user's identity, so it goes
/// through the weighty gate with `weighed`.
struct Identity: Equatable, Sendable {
    var source: String = ""
    var sender: String = ""
    var channel: String = ""
}

/// One class of a card's weight, and the yard's line for it. A client
/// draws a class it does not know as weighty, with its line.
struct AskWeight: Equatable, Sendable {
    var kind: String = ""
    var line: String = ""
}

/// What a secret ask asks for. The phone gives what `offersSecrets` offers
/// on the phone: the login's code anywhere, any other where the yard is
/// reached sealed; every other secret is answered on the yard's machine.
struct Secret: Equatable, Sendable {
    var source: String = ""
    var env: [String] = []
    /// What is asked for, in the yard's words: shown as it is.
    var line: String = ""
    /// What the value reaches once it is given, in the yard's short lines:
    /// where it lands, which reads use it and which do not, shown as they
    /// are. Absent on a harness key and on a waiting login's input, whose
    /// line already says where the value goes, and from a yard that sends
    /// none.
    var reach: [String] = []
    /// The waiting harness login the value goes to: what its sign-in page
    /// gave. Empty on any other secret.
    var login: String = ""
    /// The harness kind whose API key is asked for. Empty on any other
    /// secret.
    var harness: String = ""
    /// The hook whose signing secret is asked for.
    var hook: String = ""
    /// The user whose own address in the source is asked for.
    var user: String = ""
    /// The crew member whose own credential, or at whose login screen the
    /// harness key, is asked for.
    var crew: String = ""
    /// The user whose own credential is asked for; with `login`, the user
    /// whose own login that is.
    var `as`: String = ""
}

/// A command file of a source a card adds: the program as the
/// declaration names it, its whole text and the SHA-256 of that text.
struct CarriedFile: Equatable, Sendable {
    var program: String = ""
    var text: String = ""
    var sha256: String = ""
}

/// A source a card adds, as the ask carries it: the declaration's whole
/// text and each command file it names.
struct CarriedSource: Equatable, Sendable {
    var name: String = ""
    var text: String = ""
    var files: [CarriedFile] = []
}

/// One object of a depot pack's plan, as far as a text is read from it.
/// Of a file: the SHA-256 of the copy that stands and of the one the
/// import writes, whole, then the new text and the unified diff old
/// against new.
struct PlanObject: Equatable, Sendable {
    var kind: String = ""
    var name: String = ""
    /// `create`, `change`, `unchanged` or `dropped` among others.
    var action: String = ""
    var oldSHA256: String = ""
    var newSHA256: String = ""
    var text: String = ""
    var diff: String = ""
}

struct PackPlan: Equatable, Sendable {
    var objects: [PlanObject] = []
}

/// A file of a summary card tied to its line, so a client opens the text
/// from the line and never parses the sentences: `name` is the plan
/// object of kind file that holds the text and the hashes, `line` the
/// index of the file's line in the run's `does`, or -1 for a file the
/// closing count folded in.
struct PackFile: Equatable, Sendable {
    var name: String = ""
    var line: Int = -1
}

/// The pack a pack apply card names. A whole card has no `summary` and
/// no `files`; a summary card is one too large to read whole, whose
/// `does` names the pack by its digest and each file by its hash, with
/// the texts behind it in `plan` and in the run's `carried`. Both are an
/// operator's alone: a device that is no operator's is told the name,
/// the depot and the label.
struct RunPack: Equatable, Sendable {
    var name: String = ""
    var kind: String = ""
    var depot: String = ""
    var label: String = ""
    var digest: String = ""
    var summary: Bool = false
    var files: [PackFile] = []
    var plan: PackPlan? = nil
}

/// The command a run ask proposes: what a card says of it. The phone
/// sends no `ask` values; an approval the yard refuses for them shows
/// the yard command instead (design 3.5).
struct Run: Equatable, Sendable {
    var argv: [String] = []
    /// The command whole, as it is typed in a terminal: never cut.
    var command: String = ""
    var description: String = ""
    var does: [String] = []
    var back: String = ""
    var backBy: String = ""
    /// The names the approval gives values for in the clear.
    var ask: [String] = []
    /// The declarations and command files a card that adds a source
    /// brings, for the texts behind the sentences.
    var carried: [CarriedSource] = []
    /// The pack a pack apply card names; nil on any other command.
    var pack: RunPack? = nil
}

/// A yard source whose account a setup card offers to reuse.
struct SetupCandidate: Equatable, Sendable {
    var source: String = ""
    var file: String = ""
    var values: [String: String] = [:]
}

struct SetupGrant: Equatable, Sendable {
    var source: String = ""
    var calls: [String] = []
}

struct SetupPreset: Equatable, Sendable {
    var name: String = ""
    var grants: [SetupGrant] = []
}

/// The setup a setup ask proposes: its presets, sign-in choices and
/// account names or candidates. Typed accounts travel only sealed.
struct Setup: Equatable, Sendable {
    var pack: String = ""
    var label: String = ""
    var account: [String] = []
    var accountFile: String = ""
    /// On an update whose file holds every name: true. Absent otherwise.
    var given: Bool? = nil
    var missing: [String] = []
    var candidates: [SetupCandidate] = []
    var does: [String] = []
    var back: String = ""
    var backBy: String = ""
    var presets: [SetupPreset] = []
    var signIn: [String] = []
}

/// One open question addressed to the user, as the queue lists it.
struct OpenAsk: Equatable, Sendable {
    var bead: String
    var beadTitle: String = ""
    var topic: String = ""
    /// The ask note's seq: what an answer names.
    var ask: Int64 = 0
    var question: String = ""
    var asker: String = ""
    var since: String = ""
    var secret: Secret? = nil
    var run: Run? = nil
    var setup: Setup? = nil
    var identity: Identity? = nil
    /// One entry a class; empty on a routine card.
    var weight: [AskWeight] = []
}

/// One that is open no more, newest first.
struct DecidedAsk: Equatable, Sendable {
    var bead: String
    var beadTitle: String = ""
    var topic: String = ""
    var ask: Int64 = 0
    var question: String = ""
    var asker: String = ""
    var since: String = ""
    /// `answered`, `put aside`, `declined` or `taken back`.
    var state: String = ""
    var option: Int64 = 0
    var optionLabel: String = ""
    var words: String = ""
    var by: String = ""
    var returnAt: String = ""
    var secret: Secret? = nil
    var run: Run? = nil
    var setup: Setup? = nil
    var identity: Identity? = nil
    var weight: [AskWeight] = []
}

/// The person's decisions: the open asks, oldest first, and the decided.
struct Asks: Equatable, Sendable {
    var open: [OpenAsk] = []
    var decided: [DecidedAsk] = []
}

/// The queue as `userOpenAsks` read it: the open asks always, oldest
/// first, and the decided only where the yard sent them. `decided` is nil
/// on the open-only path, which says nothing of the history (an empty
/// history and an unread one are not the same), and set where the yard
/// answered the whole queue instead (one from before `UserOpenAsks`), so a
/// caller applies exactly what the yard sent.
struct OpenQueue: Equatable, Sendable {
    var open: [OpenAsk] = []
    var decided: [DecidedAsk]? = nil
}

/// One option of an ask, in order, `you decide` last.
struct AskOption: Equatable, Sendable {
    var label: String = ""
    var consequence: String = ""
}

/// One bead a decision is about, as its id, title and stage.
struct AboutBead: Equatable, Sendable {
    var id: String = ""
    var title: String = ""
    var stage: String = ""
}

/// One of the bead's asks with its options, recommendation and state.
struct BeadAsk: Equatable, Sendable {
    var ask: Int64 = 0
    var to: String = ""
    var asker: String = ""
    var since: String = ""
    var question: String = ""
    var context: [String] = []
    var options: [AskOption] = []
    /// The recommended option's number; 0 when nothing is recommended.
    var recommend: Int64 = 0
    var why: String = ""
    var about: [AboutBead] = []
    /// `open`, `answered`, `put aside`, `declined` or `taken back`.
    var state: String = ""
    var option: Int64 = 0
    var words: String = ""
    var secret: Secret? = nil
    var run: Run? = nil
    var setup: Setup? = nil
    var identity: Identity? = nil
    var weight: [AskWeight] = []
}

struct BeadNote: Equatable, Sendable {
    var seq: Int64 = 0
    var kind: String = ""
    var author: String = ""
    var text: String = ""
    var at: String = ""
    /// The files the note carries, as a letter's `files`; absent on a
    /// note without any.
    var files: [BlobRef] = []
}

/// One bead whole: body, stage, labels, notes and its asks.
struct Bead: Equatable, Sendable {
    var id: String = ""
    var title: String = ""
    var body: String = ""
    var stage: String = ""
    var labels: [String] = []
    var notes: [BeadNote] = []
    var asks: [BeadAsk] = []
}

/// The flows view: the yard's depots as lines with the open beads on
/// each, the beads travelling with no line, and the travelling total.
struct Flows: Equatable, Sendable {
    /// The yard's open beads outside the backlog: the depots' totals
    /// plus the unassigned count. Complete, not capped.
    var travelling: Int64 = 0
    var depots: [FlowDepot] = []
    /// The open beads outside the backlog with no depot, newest first.
    var unassigned: [FlowBead] = []
}

struct FlowDepot: Equatable, Sendable {
    var name: String
    /// `git` or `dir`, as the depot is.
    var kind: String = ""
    /// The depot's open beads outside the backlog.
    var travelling: Int64 = 0
    var flows: [DepotFlow] = []
    /// The depot's open beads in no stage of the flows above.
    var elsewhere: [FlowBead] = []
    /// Why the depot's flows could not be read. Absent when they read.
    var error: String = ""
}

struct DepotFlow: Equatable, Sendable {
    var name: String
    /// The bead type it governs, `""` for the depot's own.
    var type: String = ""
    /// Where the flow comes from: `store`, `repo@<sha>`, `repo (directory)`.
    var source: String = ""
    /// The flow's stages in travel order.
    var stages: [FlowStage] = []
    /// The beads that entered merged in the trailing 24 hours, newest
    /// first, at most 30: what landed under its landed station.
    var landings: [FlowLanding] = []
}

/// One bead landed in the trailing 24 hours, as a flow serves it.
struct FlowLanding: Equatable, Sendable {
    var bead: String
    var title: String = ""
    /// When the bead entered merged, as an RFC 3339 time.
    var landedAt: String = ""
}

struct FlowStage: Equatable, Sendable {
    var stage: String
    /// The group a bead of the flow's type would be routed to here.
    var group: String = ""
    /// The group is a manual one.
    var human: Bool = false
    /// `fault`, `turn` or `none`.
    var lamp: String = "none"
    /// The stage closes the bead entering it.
    var terminal: Bool = false
    /// The routed group's seat limit; nil where no route matches.
    var limit: Int64? = nil
    /// Seats live sessions hold; nil where no route matches.
    var taken: Int64? = nil
    var beads: [FlowBead] = []
}

struct FlowBead: Equatable, Sendable {
    var bead: String
    var title: String = ""
    /// The expected arrival as the yard prints it.
    var expected: String = ""
    /// Held, stalled, blocked, waits, late; `""` when there is none.
    var remark: String = ""
    /// `red`, `amber` or `none`.
    var tone: String = "none"
    /// Who holds a held bead. Absent where the bead is not held.
    var heldBy: String = ""
    /// A session claimed it; a manual group's claim is no work.
    var working: Bool = false
    /// Who works it. Absent where no session claimed it.
    var worker: String = ""
    /// The group working it. Absent wherever no worker can be named.
    var group: String = ""
    /// The harness kind the claiming session started with.
    var kind: String = ""
    /// The model the claiming session started with.
    var model: String = ""
    /// When the bead entered its stage, as an RFC 3339 time.
    var enteredStageAt: String = ""
}

/// One depot's line, whole, as `Line` answers it: its flows with
/// their stages, who serves each stage, the stage files and the
/// prompts (after Android's `Line`, field for field).
struct DepotLine: Equatable, Sendable {
    var depot: String
    /// `git` or `dir`, as the depot is.
    var kind: String = ""
    var flows: [DepotLineFlow] = []
    /// The crew members' prompts, which no stage carries.
    var crew: [DepotLineCrew] = []
}

/// One flow of a depot's line: the depot's own (an empty type) or a
/// bead type's, with where it comes from.
struct DepotLineFlow: Equatable, Sendable {
    var name: String
    /// The bead type it governs, `""` for the depot's own.
    var type: String = ""
    /// `repo@<commit>`, `repo (directory)`, `pack <name>` or `store`.
    var source: String = ""
    /// The directory a dir depot's directory flow was read from; empty
    /// on any other flow.
    var directory: String = ""
    var stages: [DepotLineStage] = []
    /// The flow's stranded beads, as `flow show` prints them.
    var warnings: [String] = []
}

/// One stage of a line flow: where a bead in it may move, who serves
/// it, and its stage file where it has one.
struct DepotLineStage: Equatable, Sendable {
    var stage: String
    /// The stages a bead here may move to, in the flow's order.
    var next: [String] = []
    /// How work here can end, as the flow offers it.
    var outcomes: [DepotLineOutcome] = []
    /// Entering the stage closes the bead.
    var terminal: Bool = false
    /// The stage's representative route, whole; nil where no route
    /// serves the stage, which `warnings` then says.
    var route: DepotLineRoute? = nil
    /// Every other effective route serving the stage.
    var otherRoutes: [DepotLineOtherRoute] = []
    /// The open beads in the stage that this flow governs.
    var open: Int = 0
    /// Why beads in the stage wait: no route serves it.
    var warnings: [String] = []
    var stageFile: DepotLineStageFile? = nil
}

/// One way work in a stage can end, and the stage it leads to.
struct DepotLineOutcome: Equatable, Sendable {
    var name: String
    var to: String
    /// How many rounds back to `to` this outcome allows; nil where
    /// there is no limit.
    var max: Int64? = nil
    /// Where the outcome sends the bead once `max` rounds are used;
    /// empty where there is no limit.
    var then: String = ""
}

/// A stage's representative route, whole: the route a probe bead of
/// the depot, of the flow's type at the default priority with no
/// labels reading as the operator's, would take.
struct DepotLineRoute: Equatable, Sendable {
    var id: String
    /// `this depot's own` or `yard-wide`, as the yard words it.
    var scope: String = ""
    var filters: DepotLineFilters = DepotLineFilters()
    /// The route's groups in order, each with its quota condition.
    var chain: [DepotLineGroup] = []
    /// The first group's seat limit, `0` pausing the group; nil where
    /// the first group is not in the yard's groups.
    var limit: Int64? = nil
}

/// One further effective route serving a stage, behind the
/// representative: its id, scope, filters and first group.
struct DepotLineOtherRoute: Equatable, Sendable {
    var id: String
    var scope: String = ""
    var filters: DepotLineFilters = DepotLineFilters()
    /// The chain's first group.
    var group: String = ""
}

/// The filters a route sets, each shown as unset where it is unset:
/// an empty type takes any type, empty labels no label, an empty
/// priority any priority and an empty originator the operator's beads
/// alone.
struct DepotLineFilters: Equatable, Sendable {
    var type: String = ""
    var labels: [String] = []
    /// `"P0-P1"`, `"P0"`, `""` for any.
    var priority: String = ""
    var originator: String = ""
}

/// One group of a route's chain, with what a session of it runs: its
/// runner, and for a herdr group its kind and model, for an exec group
/// its cmd whole, for a manual group its members, for a peer group its
/// yard.
struct DepotLineGroup: Equatable, Sendable {
    var name: String
    /// The group's quota condition in the chain, `""` always holds.
    var condition: String = ""
    /// `herdr`, `exec`, `manual` or `peer`.
    var runner: String = ""
    /// A herdr group's kind; empty on any other runner.
    var kind: String = ""
    /// A herdr group's model; empty on any other runner.
    var model: String = ""
    /// An exec group's command, whole; empty on any other runner.
    var cmd: String = ""
    /// A manual group's members; none means anyone.
    var members: [String] = []
    /// A peer group's linked yard; empty on any other runner.
    var yard: String = ""
    /// The group's prompt where its config names one and the group
    /// starts agents; nil otherwise.
    var prompt: DepotLinePrompt? = nil
}

/// A stage's file where it has one: its path as `flow show` names
/// it, and its text whole.
struct DepotLineStageFile: Equatable, Sendable {
    var path: String
    var text: String = ""
}

/// One prompt as the Line read answers it: the path the config
/// names, where the lookup found the text, the text whole, and
/// whether a card can carry it. One that cannot be read carries
/// `tried` and `error` instead of `text`.
struct DepotLinePrompt: Equatable, Sendable {
    /// As the config names it.
    var path: String
    /// Where the lookup found the text: `depot`, `home`,
    /// `pack <name>` or `file`. Empty where not found.
    var source: String = ""
    /// Where the text was found: relative to the depot's root for a
    /// file of the depot, else absolute. Empty where none was.
    var found: String = ""
    /// The base commit a depot's file was read at.
    var commit: String = ""
    var text: String = ""
    /// The digest a yard-written prompt file is named by, in hex.
    var digest: String = ""
    /// A card can carry the prompt whole; `why` says why not where
    /// it cannot.
    var carriable: Bool = false
    var why: String = ""
    var tried: [String] = []
    var error: String = ""
}

/// One crew member of the line, with its prompt where its config
/// names one; a member with none carries its name alone.
struct DepotLineCrew: Equatable, Sendable {
    var name: String
    var prompt: DepotLinePrompt? = nil
}

/// One event of the stream. `data` depends on the kind, and a client
/// passes over a kind or a field it does not know.
struct Event: Equatable, Sendable {
    var seq: Int64
    var kind: String = ""
    var actor: String = ""
    var at: String = ""
    /// The bead the event is about, when it is about one.
    var bead: String = ""
    var data: [String: JSONValue] = [:]

    /// A text of the event's data, empty when it has none of that name.
    func text(_ field: String) -> String {
        data[field]?.text ?? ""
    }

    /// A number of the event's data, 0 when it has none of that name.
    func number(_ field: String) -> Int64 {
        data[field]?.number ?? 0
    }
}

extension Me: Codable {
    enum CodingKeys: String, CodingKey {
        case user, yard, yardmaster
        case saidBy = "said_by"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        user = box.string(.user)
        saidBy = box.string(.saidBy)
        yard = box.string(.yard)
        yardmaster = box.string(.yardmaster, "yardmaster")
    }
}

extension Paired: Codable {
    enum CodingKeys: String, CodingKey { case token, user, device, yard, voucher }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        token = box.string(.token)
        user = box.string(.user)
        device = box.string(.device)
        yard = box.string(.yard)
        voucher = box.string(.voucher)
    }
}

extension Settings: Codable {
    enum CodingKeys: String, CodingKey {
        case `operator`
        case blobMaxBytes = "blob_max_bytes"
        case filesMax = "files_max"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        `operator` = box.string(.operator)
        blobMaxBytes = box.string(.blobMaxBytes)
        filesMax = box.string(.filesMax)
    }
}

extension User: Codable {
    enum CodingKeys: String, CodingKey {
        case name, cursor
        case notificationCursor = "notification_cursor"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        cursor = box.int64(.cursor)
        notificationCursor = box.int64(.notificationCursor)
    }
}

extension CrewMember: Codable {
    enum CodingKeys: String, CodingKey {
        case name, enabled, state, status
        case loginScreen = "login_screen"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        enabled = box.bool(.enabled)
        state = box.string(.state)
        status = box.string(.status)
        loginScreen = box.bool(.loginScreen)
    }
}

extension BlobRef: Codable {
    enum CodingKeys: String, CodingKey {
        case hash, bytes, name
        case kind = "type"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        hash = box.string(.hash)
        kind = box.string(.kind)
        bytes = box.int64(.bytes)
        name = box.string(.name)
    }
}

extension Reaction: Codable {
    enum CodingKeys: String, CodingKey { case from, emoji }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        from = box.string(.from)
        emoji = box.string(.emoji)
    }
}

extension Letter: Codable {
    enum CodingKeys: String, CodingKey { case seq, at, from, to, text, read, reactions, files }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        seq = box.int64(.seq)
        at = box.string(.at)
        from = box.string(.from)
        to = box.string(.to)
        text = box.string(.text)
        read = box.bool(.read)
        reactions = box.list(.reactions, of: Reaction.self)
        files = box.list(.files, of: BlobRef.self)
    }
}

extension Inbox: Codable {
    enum CodingKeys: String, CodingKey { case mail, unread, last, from }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        mail = box.list(.mail, of: Letter.self)
        unread = box.int64(.unread)
        last = box.int64(.last)
        from = box.list(.from, of: String.self)
    }
}

extension Notification: Codable {
    enum CodingKeys: String, CodingKey { case seq, at, kind, bead, text, read }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        seq = box.int64(.seq)
        at = box.string(.at)
        kind = box.string(.kind)
        bead = box.string(.bead)
        text = box.string(.text)
        read = box.bool(.read)
    }
}

extension Notifications: Codable {
    enum CodingKeys: String, CodingKey { case notifications, unread, last }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        notifications = box.list(.notifications, of: Notification.self)
        unread = box.int64(.unread)
        last = box.int64(.last)
    }
}

extension Identity: Codable {
    enum CodingKeys: String, CodingKey { case source, sender, channel }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        source = box.string(.source)
        sender = box.string(.sender)
        channel = box.string(.channel)
    }
}

extension AskWeight: Codable {
    enum CodingKeys: String, CodingKey {
        case line
        case kind = "class"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        kind = box.string(.kind)
        line = box.string(.line)
    }
}

extension Secret: Codable {
    enum CodingKeys: String, CodingKey { case source, env, line, reach, login, harness, hook, user, crew, `as` }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        source = box.string(.source)
        env = box.list(.env, of: String.self)
        line = box.string(.line)
        reach = box.list(.reach, of: String.self)
        login = box.string(.login)
        harness = box.string(.harness)
        hook = box.string(.hook)
        user = box.string(.user)
        crew = box.string(.crew)
        `as` = box.string(.as)
    }
}

extension CarriedFile: Codable {
    enum CodingKeys: String, CodingKey { case program, text, sha256 }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        program = box.string(.program)
        text = box.string(.text)
        sha256 = box.string(.sha256)
    }
}

extension CarriedSource: Codable {
    enum CodingKeys: String, CodingKey { case name, text, files }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        text = box.string(.text)
        files = box.list(.files, of: CarriedFile.self)
    }
}

extension PlanObject: Codable {
    enum CodingKeys: String, CodingKey {
        case kind, name, action, text, diff
        case oldSHA256 = "file_old_sha256"
        case newSHA256 = "file_new_sha256"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        kind = box.string(.kind)
        name = box.string(.name)
        action = box.string(.action)
        oldSHA256 = box.string(.oldSHA256)
        newSHA256 = box.string(.newSHA256)
        text = box.string(.text)
        diff = box.string(.diff)
    }
}

extension PackPlan: Codable {
    enum CodingKeys: String, CodingKey { case objects }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        objects = box.list(.objects, of: PlanObject.self)
    }
}

extension PackFile: Codable {
    enum CodingKeys: String, CodingKey { case name, line }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        // A line the yard left out is no line: 0 would tie the file to the
        // card's first sentence.
        line = Int(box.int64(.line, -1))
    }
}

extension RunPack: Codable {
    enum CodingKeys: String, CodingKey { case name, kind, depot, label, digest, summary, files, plan }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        kind = box.string(.kind)
        depot = box.string(.depot)
        label = box.string(.label)
        digest = box.string(.digest)
        summary = box.bool(.summary)
        files = box.list(.files, of: PackFile.self)
        plan = box.optional(.plan, of: PackPlan.self)
    }
}

extension Run: Codable {
    enum CodingKeys: String, CodingKey {
        case argv, command, description, does, back, ask, carried, pack
        case backBy = "back_by"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        argv = box.list(.argv, of: String.self)
        command = box.string(.command)
        description = box.string(.description)
        does = box.list(.does, of: String.self)
        back = box.string(.back)
        backBy = box.string(.backBy)
        ask = box.list(.ask, of: String.self)
        carried = box.list(.carried, of: CarriedSource.self)
        pack = box.optional(.pack, of: RunPack.self)
    }
}

extension SetupCandidate: Codable {
    enum CodingKeys: String, CodingKey { case source, file, values }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        source = box.string(.source)
        file = box.string(.file)
        values = box.optional(.values, of: [String: String].self) ?? [:]
    }
}

extension SetupGrant: Codable {
    enum CodingKeys: String, CodingKey { case source, calls }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        source = box.string(.source)
        calls = box.list(.calls, of: String.self)
    }
}

extension SetupPreset: Codable {
    enum CodingKeys: String, CodingKey { case name, grants }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        grants = box.list(.grants, of: SetupGrant.self)
    }
}

extension Setup: Codable {
    enum CodingKeys: String, CodingKey {
        case pack, label, account, given, missing, candidates, does, back, presets
        case signIn = "sign_in"
        case accountFile = "account_file"
        case backBy = "back_by"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        pack = box.string(.pack)
        label = box.string(.label)
        account = box.list(.account, of: String.self)
        accountFile = box.string(.accountFile)
        given = box.optional(.given, of: Bool.self)
        missing = box.list(.missing, of: String.self)
        candidates = box.list(.candidates, of: SetupCandidate.self)
        does = box.list(.does, of: String.self)
        back = box.string(.back)
        backBy = box.string(.backBy)
        presets = box.list(.presets, of: SetupPreset.self)
        signIn = box.list(.signIn, of: String.self)
    }
}

extension OpenAsk: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, topic, ask, question, asker, since, secret, run, setup, identity, weight
        case beadTitle = "bead_title"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        bead = box.string(.bead)
        beadTitle = box.string(.beadTitle)
        topic = box.string(.topic)
        ask = box.int64(.ask)
        question = box.string(.question)
        asker = box.string(.asker)
        since = box.string(.since)
        secret = box.optional(.secret, of: Secret.self)
        run = box.optional(.run, of: Run.self)
        setup = box.optional(.setup, of: Setup.self)
        identity = box.optional(.identity, of: Identity.self)
        weight = box.list(.weight, of: AskWeight.self)
    }
}

extension DecidedAsk: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, topic, ask, question, asker, since, state, option, words, by, secret, run, setup, identity, weight
        case beadTitle = "bead_title"
        case optionLabel = "option_label"
        case returnAt = "return_at"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        bead = box.string(.bead)
        beadTitle = box.string(.beadTitle)
        topic = box.string(.topic)
        ask = box.int64(.ask)
        question = box.string(.question)
        asker = box.string(.asker)
        since = box.string(.since)
        state = box.string(.state)
        option = box.int64(.option)
        optionLabel = box.string(.optionLabel)
        words = box.string(.words)
        by = box.string(.by)
        returnAt = box.string(.returnAt)
        secret = box.optional(.secret, of: Secret.self)
        run = box.optional(.run, of: Run.self)
        setup = box.optional(.setup, of: Setup.self)
        identity = box.optional(.identity, of: Identity.self)
        weight = box.list(.weight, of: AskWeight.self)
    }
}

extension Asks: Codable {
    enum CodingKeys: String, CodingKey { case open, decided }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        open = box.list(.open, of: OpenAsk.self)
        decided = box.list(.decided, of: DecidedAsk.self)
    }
}

extension AskOption: Codable {
    enum CodingKeys: String, CodingKey { case label, consequence }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        label = box.string(.label)
        consequence = box.string(.consequence)
    }
}

extension AboutBead: Codable {
    enum CodingKeys: String, CodingKey { case id, title, stage }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        title = box.string(.title)
        stage = box.string(.stage)
    }
}

extension BeadAsk: Codable {
    enum CodingKeys: String, CodingKey {
        case ask, to, asker, since, question, context, options, recommend, why, about, state, option, words, secret, run, setup, identity, weight
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        ask = box.int64(.ask)
        to = box.string(.to)
        asker = box.string(.asker)
        since = box.string(.since)
        question = box.string(.question)
        context = box.list(.context, of: String.self)
        options = box.list(.options, of: AskOption.self)
        recommend = box.int64(.recommend)
        why = box.string(.why)
        about = box.list(.about, of: AboutBead.self)
        state = box.string(.state)
        option = box.int64(.option)
        words = box.string(.words)
        secret = box.optional(.secret, of: Secret.self)
        run = box.optional(.run, of: Run.self)
        setup = box.optional(.setup, of: Setup.self)
        identity = box.optional(.identity, of: Identity.self)
        weight = box.list(.weight, of: AskWeight.self)
    }
}

extension BeadNote: Codable {
    enum CodingKeys: String, CodingKey { case seq, kind, author, text, at, files }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        seq = box.int64(.seq)
        kind = box.string(.kind)
        author = box.string(.author)
        text = box.string(.text)
        at = box.string(.at)
        files = box.list(.files, of: BlobRef.self)
    }
}

extension Bead: Codable {
    enum CodingKeys: String, CodingKey { case id, title, body, stage, labels, notes, asks }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        title = box.string(.title)
        body = box.string(.body)
        stage = box.string(.stage)
        labels = box.list(.labels, of: String.self)
        notes = box.list(.notes, of: BeadNote.self)
        asks = box.list(.asks, of: BeadAsk.self)
    }
}

extension Flows: Codable {
    enum CodingKeys: String, CodingKey { case travelling, depots, unassigned }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        travelling = box.int64(.travelling)
        depots = box.list(.depots, of: FlowDepot.self)
        unassigned = box.list(.unassigned, of: FlowBead.self)
    }
}

extension FlowDepot: Codable {
    enum CodingKeys: String, CodingKey { case name, kind, travelling, flows, elsewhere, error }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        kind = box.string(.kind)
        travelling = box.int64(.travelling)
        flows = box.list(.flows, of: DepotFlow.self)
        elsewhere = box.list(.elsewhere, of: FlowBead.self)
        error = box.string(.error)
    }
}

extension DepotFlow: Codable {
    enum CodingKeys: String, CodingKey { case name, type, source, stages, landings }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        type = box.string(.type)
        source = box.string(.source)
        stages = box.list(.stages, of: FlowStage.self)
        landings = box.list(.landings, of: FlowLanding.self)
    }
}

extension FlowLanding: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, title
        case landedAt = "landed_at"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        bead = box.string(.bead)
        title = box.string(.title)
        landedAt = box.string(.landedAt)
    }
}

extension FlowStage: Codable {
    enum CodingKeys: String, CodingKey { case stage, group, human, lamp, terminal, limit, taken, beads }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        stage = box.string(.stage)
        group = box.string(.group)
        human = box.bool(.human)
        lamp = box.string(.lamp, "none")
        terminal = box.bool(.terminal)
        limit = box.optional(.limit, of: Int64.self)
        taken = box.optional(.taken, of: Int64.self)
        beads = box.list(.beads, of: FlowBead.self)
    }
}

extension FlowBead: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, title, expected, remark, tone, working, worker, group, kind, model
        case heldBy = "held_by"
        case enteredStageAt = "entered_stage_at"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        bead = box.string(.bead)
        title = box.string(.title)
        expected = box.string(.expected)
        remark = box.string(.remark)
        tone = box.string(.tone, "none")
        heldBy = box.string(.heldBy)
        working = box.bool(.working)
        worker = box.string(.worker)
        group = box.string(.group)
        kind = box.string(.kind)
        model = box.string(.model)
        enteredStageAt = box.string(.enteredStageAt)
    }
}

extension DepotLine: Codable {
    enum CodingKeys: String, CodingKey { case depot, kind, flows, crew }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        depot = box.string(.depot)
        kind = box.string(.kind)
        flows = box.list(.flows, of: DepotLineFlow.self)
        crew = box.list(.crew, of: DepotLineCrew.self)
    }
}

extension DepotLineFlow: Codable {
    enum CodingKeys: String, CodingKey { case name, type, source, directory, stages, warnings }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        type = box.string(.type)
        source = box.string(.source)
        directory = box.string(.directory)
        stages = box.list(.stages, of: DepotLineStage.self)
        warnings = box.list(.warnings, of: String.self)
    }
}

extension DepotLineStage: Codable {
    enum CodingKeys: String, CodingKey {
        case stage, next, outcomes, terminal, route, open, warnings
        case otherRoutes = "other_routes"
        case stageFile = "stage_file"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        stage = box.string(.stage)
        next = box.list(.next, of: String.self)
        outcomes = box.list(.outcomes, of: DepotLineOutcome.self)
        terminal = box.bool(.terminal)
        route = box.optional(.route, of: DepotLineRoute.self)
        otherRoutes = box.list(.otherRoutes, of: DepotLineOtherRoute.self)
        open = Int(box.int64(.open))
        warnings = box.list(.warnings, of: String.self)
        stageFile = box.optional(.stageFile, of: DepotLineStageFile.self)
    }
}

extension DepotLineOutcome: Codable {
    enum CodingKeys: String, CodingKey { case name, to, max, then }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        to = box.string(.to)
        max = box.optional(.max, of: Int64.self)
        then = box.string(.then)
    }
}

extension DepotLineRoute: Codable {
    enum CodingKeys: String, CodingKey { case id, scope, filters, chain, limit }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        scope = box.string(.scope)
        filters = box.optional(.filters, of: DepotLineFilters.self) ?? DepotLineFilters()
        chain = box.list(.chain, of: DepotLineGroup.self)
        limit = box.optional(.limit, of: Int64.self)
    }
}

extension DepotLineOtherRoute: Codable {
    enum CodingKeys: String, CodingKey { case id, scope, filters, group }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        scope = box.string(.scope)
        filters = box.optional(.filters, of: DepotLineFilters.self) ?? DepotLineFilters()
        group = box.string(.group)
    }
}

extension DepotLineFilters: Codable {
    enum CodingKeys: String, CodingKey { case type, labels, priority, originator }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        type = box.string(.type)
        labels = box.list(.labels, of: String.self)
        priority = box.string(.priority)
        originator = box.string(.originator)
    }
}

extension DepotLineGroup: Codable {
    enum CodingKeys: String, CodingKey {
        case name, runner, kind, model, cmd, members, yard, prompt
        case condition = "when"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        condition = box.string(.condition)
        runner = box.string(.runner)
        kind = box.string(.kind)
        model = box.string(.model)
        cmd = box.string(.cmd)
        members = box.list(.members, of: String.self)
        yard = box.string(.yard)
        prompt = box.optional(.prompt, of: DepotLinePrompt.self)
    }
}

extension DepotLineStageFile: Codable {
    enum CodingKeys: String, CodingKey { case path, text }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        path = box.string(.path)
        text = box.string(.text)
    }
}

extension DepotLinePrompt: Codable {
    enum CodingKeys: String, CodingKey {
        case path, source, found, commit, text, digest, carriable, why, tried, error
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        path = box.string(.path)
        source = box.string(.source)
        found = box.string(.found)
        commit = box.string(.commit)
        text = box.string(.text)
        digest = box.string(.digest)
        carriable = box.bool(.carriable)
        why = box.string(.why)
        tried = box.list(.tried, of: String.self)
        error = box.string(.error)
    }
}

extension DepotLineCrew: Codable {
    enum CodingKeys: String, CodingKey { case name, prompt }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        prompt = box.optional(.prompt, of: DepotLinePrompt.self)
    }
}

extension Event: Codable {
    enum CodingKeys: String, CodingKey { case seq, kind, actor, at, bead, data }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        seq = box.int64(.seq)
        kind = box.string(.kind)
        actor = box.string(.actor)
        at = box.string(.at)
        bead = box.string(.bead)
        data = box.optional(.data, of: [String: JSONValue].self) ?? [:]
    }
}
