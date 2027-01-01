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

/// The value a code card shows, as `LoginCode` answers it (docs/api.md):
/// a page link's address, or the code of a harness's device sign-in. The
/// yard holds it in memory while the ask waits and reads it to a device of
/// the operator, who copies or shares it from the card. Nothing prints it,
/// as nothing prints a `Pairing`'s code.
struct LoginCode: Equatable, Sendable {
    /// The value as the yard holds it, but for white space around it.
    var value: String
}

extension LoginCode {
    /// The `code` of a `LoginCode` answer's `result`, or nil where it holds
    /// none: no `code`, one that is no string, or white space alone.
    init?(result: [String: Any]?) {
        let code = (result?["code"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !code.isEmpty else { return nil }
        value = code
    }
}

extension LoginCode: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "LoginCode(<code>)" }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: [:])
    }
}

/// What an approval says of the follow-ons that went with it (`follows` of
/// docs/api.md's `ApproveAsk`), there on a card that carried any: how many
/// ran after the card's own command, the asks that still wait, each now a
/// card of its own, and why the first of them was refused, in the yard's
/// words. What the ones that ran answered is not read: the card showed each
/// command whole before it was approved.
struct FollowsRan: Equatable, Sendable {
    var ran: Int = 0
    var wait: [Int64] = []
    var refused: String = ""
}

extension FollowsRan {
    /// The `follows` of an approval's `result`, or nil where it holds none:
    /// a card with no follow-ons answers none.
    init?(result: [String: Any]?) {
        guard let wire = result?["follows"] as? [String: Any] else { return nil }
        self.init(
            ran: (wire["ran"] as? [Any])?.count ?? 0,
            wait: (wire["wait"] as? [Any])?.compactMap { ($0 as? NSNumber)?.int64Value } ?? [],
            refused: wire["refused"] as? String ?? ""
        )
    }
}

/// What an approval answers, all of it: the pairing a `user device pair`
/// card opened, which the yard answers once and reads back to no one, and
/// what the card's follow-ons did. Each is nil where the answer holds none.
/// The pairing prints as `Pairing` prints it, with no code and no QR.
struct Approved: Equatable, Sendable {
    var pairing: Pairing? = nil
    var follows: FollowsRan? = nil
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
    /// `true` or `false`: whether the yardmaster may file a shell card.
    /// Empty to a device that is no operator's, and on a yard from before
    /// the key, which the Shell cards row reads alike: off.
    var shellCards: String = ""
    /// `true` or `false`: whether the yardmaster may file a general card.
    /// Always there for an operator's device, so empty is a yard from before
    /// the switch, which has no row for it; empty to any other device.
    var generalCards: String = ""
    /// `notify` or `off`: whether the yard mails of a new release. Empty as
    /// `generalCards` is.
    var autoUpgrade: String = ""

    /// The value of the switch's setting, empty where the yard told none.
    func value(of setting: SettingSwitch) -> String {
        switch setting {
        case .shellCards: shellCards
        case .generalCards: generalCards
        case .upgradeNotices: autoUpgrade
        }
    }
}

/// A harness kind whose sign-in was lost, as `ProviderStatus` says it. The
/// providers list supplies the kind's label and whether it is installed and has
/// a sign-in way.
struct SignedOutKind: Equatable, Sendable, Codable {
    var kind: String = ""
    var at: String = ""
    var crew: String = ""
    var group: String = ""
}

/// What `ProviderStatus` answers: the usage windows the yard was last told of
/// each provider under each login, and the kinds whose sign-in was lost.
struct ProviderStatusBoard: Equatable, Sendable {
    var signedOut: [SignedOutKind] = []
    var limits: [ProviderLimits] = []

    init(signedOut: [SignedOutKind] = [], limits: [ProviderLimits] = []) {
        self.signedOut = signedOut
        self.limits = limits
    }
}

/// The latest answer of one of the yard's sources about one provider under one
/// login: its plan and usage windows, or why it gave none.
struct ProviderLimits: Equatable, Sendable {
    var source: String = ""
    var provider: String = ""
    /// `ambient` for the yard machine's login, else a digest; never drawn.
    var login: String = ""
    /// When the answer last changed.
    var at: String = ""
    var plan: String = ""
    var windows: [UsageWindow] = []
    /// Why the provider gave no answer; empty for one.
    var unknown: String = ""
}

/// One usage window. Every field after the label may be left out: a provider
/// says a percent or a count, and not always when the window resets.
struct UsageWindow: Equatable, Sendable {
    var label: String = ""
    /// The one model the window counts for; empty for one all models draw from.
    var model: String = ""
    var usedPercent: Double? = nil
    /// The share of the window that has passed.
    var targetPercent: Double? = nil
    var resetsAt: String = ""
    var used: Double? = nil
    var limit: Double? = nil
}

/// One harness kind as `Providers` answers it.
struct ProviderKind: Equatable, Sendable, Codable {
    var kind: String = ""
    var label: String = ""
    var installed: Bool? = nil
    var ways: [String] = []
    var signedIn: String = ""

    enum CodingKeys: String, CodingKey {
        case kind, label, installed, ways
        case signedIn = "signed_in"
    }

    init(kind: String = "", label: String = "", installed: Bool? = nil, ways: [String] = [], signedIn: String = "") {
        self.kind = kind
        self.label = label
        self.installed = installed
        self.ways = ways
        self.signedIn = signedIn
    }
}

struct ProvidersBoard: Equatable, Sendable {
    var kinds: [ProviderKind] = []
    /// The yard's sign-ins, each with who runs on it; nil from a yard that
    /// tells none.
    var accounts: [ProviderAccount]? = nil

    init(kinds: [ProviderKind] = [], accounts: [ProviderAccount]? = nil) {
        self.kinds = kinds
        self.accounts = accounts
    }
}

/// One of the yard's accounts, as `Providers` says it: a provider, a harness
/// and a login together.
struct ProviderAccount: Equatable, Sendable {
    /// Who is paid, in the word the sources have for it, and as a person reads it.
    var provider: String = ""
    var label: String = ""
    var kind: String = ""
    /// `ambient`, a digest or `unknown:`, which joins the account to its limits
    /// and is never drawn.
    var login: String = ""
    /// What to call it: the login's address, or whose key or env file it is.
    var name: String = ""
    /// `env_file`, `env_command`, `key` or `program`.
    var way: String = ""
    /// `yes`, `lost`, or empty where the yard cannot tell.
    var signedIn: String = ""
    /// The sources that say its limits.
    var sources: [String] = []
    /// The groups that start agents on it, and the crew members with a session
    /// on it.
    var groups: [String] = []
    var crew: [String] = []
}

/// What `ProviderStep` answers: the bead and ask it filed or already holds.
struct ProviderStepResult: Equatable, Sendable, Codable {
    var bead: String = ""
    var ask: Int64 = 0
    var done: String = ""

    init(bead: String = "", ask: Int64 = 0, done: String = "") {
        self.bead = bead
        self.ask = ask
        self.done = done
    }
}

/// What `SetSwitch` answers: the switch, and whether it was on before the
/// call and is on now. The wire's `is` is `now` here, as `is` is a keyword.
struct SwitchChange: Equatable, Sendable {
    var key: String = ""
    var was: Bool = false
    var now: Bool = false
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
    /// What a page declares itself: `deck` or `board`; empty for a document
    /// and for a file that is no page.
    var pageKind: String = ""
    /// The slides of a deck or the frames of a board a comment can point at,
    /// in file order: the yard lists the first 200. Empty on every other
    /// file, and from a yard from before it listed them.
    var anchors: [PageAnchor] = []
    /// How many the file has where that is more than `anchors` lists; 0
    /// otherwise.
    var anchorsTotal: Int64 = 0
}

/// One slide or frame of a page file: its `id` and its first heading, empty
/// where it has none.
struct PageAnchor: Equatable, Sendable {
    var id: String = ""
    var heading: String = ""
}

/// Where a comment on a page points: a slide or a frame of one version, as
/// that version has it. `hash` is the version's file.
struct PageAt: Equatable, Sendable {
    var hash: String = ""
    var id: String = ""
    var heading: String = ""
    var version: Int64 = 0

    /// As every view of the yard says it.
    var says: String { "on \(heading.isEmpty ? id : heading), version \(version)" }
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
    /// The seq of the mail this answers, 0 where it starts a conversation.
    var answered: Int64 = 0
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

/// The push a depot-push ask turns on or off, with the yard's words for it;
/// absent on any other ask.
struct DepotPush: Equatable, Sendable {
    var depot: String = ""
    var off: Bool = false
    var does: [String] = []
    var back: String = ""
    var backBy: String = ""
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

/// One text a run ask carries: `name` is `<source>.yaml`, a program's
/// name, `role`, `flow`, `test`, `hook table` or `address`, so it names no
/// file alone (two may be `role`), and `text` is the whole of it. Both are
/// the yard's bytes: a card shows them with their invisible characters
/// marked.
struct RunFile: Equatable, Sendable {
    var name: String = ""
    var text: String = ""
}

/// The command a run ask proposes: what a card says of it. The phone
/// sends no `ask` values; an approval the yard refuses for them shows
/// the yard command instead (design 3.5). A yard still sends the
/// sentences it used to tell the card by (`does`, `back`, `back_by`), a
/// source's `carried` declarations and a depot pack's plan: they are left
/// unread, and no card draws them.
struct Run: Equatable, Sendable {
    var argv: [String] = []
    /// The command whole, as it is typed in a terminal: never cut.
    var command: String = ""
    var description: String = ""
    /// The names the approval gives values for in the clear.
    var ask: [String] = []
    /// Every text the ask carries beside its command, in the yard's order:
    /// a source's declaration and its command files, a role, a flow, a
    /// test command, a hook table, an address. Absent where it carries
    /// none, and to a device that is no operator's.
    var files: [RunFile] = []
}

/// One command that follows a card's own: a run ask the yard filed to follow
/// its lead (`yardr bead ask --follows`), approved in the same call as the
/// lead, or run by the pick of the option it names. While its lead waits it
/// stands in `follows` beside `run` and is no card of its own; once the lead
/// is answered, one still open is a card of its own and carries no `follows`.
/// Its `does` lines are read, unlike the lead's, since a card draws them
/// under the command.
struct Follow: Equatable, Sendable {
    /// The follow-on's own ask number.
    var ask: Int64 = 0
    /// Under a question, the option whose pick runs it; 0 under a run ask,
    /// where the yard leaves it out.
    var option: Int64 = 0
    /// The command whole, as it is typed in a terminal: never cut.
    var command: String = ""
    var argv: [String] = []
    /// What the command changes, in the yard's own lines.
    var does: [String] = []
    /// Its own weight, one entry a class; empty on a routine command.
    var weight: [AskWeight] = []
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
    var identity: Identity? = nil
    var depotPush: DepotPush? = nil
    /// One entry a class; empty on a routine card. While the card waits it
    /// holds every class of its `follows` too.
    var weight: [AskWeight] = []
    /// The commands that follow the card's own, in the order they run: a run
    /// ask's, or those of an option of a question, each naming its option.
    /// Empty on a card that carries none, and on a yard from before them.
    var follows: [Follow] = []
    /// True on a code card whose code LoginCode reads.
    var showsCode: Bool = false
    /// The options, in card order, the yard takes if nobody answers by
    /// `defaultAt`, while it will take them. Absent on an ask that names none
    /// and on one whose default the yard dropped, which is a plain wait.
    var `default`: [Int64] = []
    /// When the yard takes `default`; present with it.
    var defaultAt: String = ""
    /// True when the ask takes one or more picks (`yardr bead ask --several`);
    /// absent on a plain one-pick ask.
    var several: Bool = false
    /// Every recommended option in card order when two or more are recommended;
    /// absent otherwise.
    var recommended: [Int64] = []
    /// The options, with one file each where the yard sent one.
    var options: [AskOption] = []
    /// Context files shown above the options; absent on an ask with none.
    var files: [BlobRef] = []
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
    var identity: Identity? = nil
    var depotPush: DepotPush? = nil
    var weight: [AskWeight] = []
    var showsCode: Bool = false
    /// Every option picked, in card order, where there are two or more
    /// (`option` is the first); absent for one pick.
    var picks: [Int64] = []
    /// The labels of `picks`, in the same order, since a decided row carries
    /// no options; absent with `picks`.
    var pickLabels: [String] = []
    /// What the asker named for the yard to take, as on `OpenAsk`: the ask's
    /// own, whether the yard took it or a person answered first.
    var `default`: [Int64] = []
    var defaultAt: String = ""
    /// The answer that stands is the yard's, taken by default at
    /// `answeredAt` and no person's: a person's later pick takes it away.
    var byDefault: Bool = false
    /// When the yard took it; present with `byDefault`.
    var answeredAt: String = ""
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
    /// A pick of this option needs words with it (a move back, an answer, a
    /// question). False where the yard says nothing, as one from before the
    /// field does.
    var noteRequired: Bool = false
    /// One file shown inside this option's row, where the yard sent one.
    var file: BlobRef? = nil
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
    /// True when the ask takes one or more picks (`yardr bead ask --several`);
    /// absent on a plain one-pick ask.
    var several: Bool = false
    /// Every recommended option in card order when two or more are recommended
    /// (`recommend` stays the first); absent otherwise.
    var recommended: [Int64] = []
    var why: String = ""
    var about: [AboutBead] = []
    /// `open`, `answered`, `put aside`, `declined` or `taken back`.
    var state: String = ""
    var option: Int64 = 0
    var words: String = ""
    /// Who took the ask back; empty on any other state.
    var by: String = ""
    /// When a put-aside ask comes back; empty otherwise.
    var returnAt: String = ""
    var secret: Secret? = nil
    var run: Run? = nil
    var identity: Identity? = nil
    var depotPush: DepotPush? = nil
    var weight: [AskWeight] = []
    /// The commands that follow the card's own while it waits, as `OpenAsk`
    /// has them; empty once the ask is answered.
    var follows: [Follow] = []
    /// True on a code card whose code LoginCode reads.
    var showsCode: Bool = false
    /// Every option picked, in card order, where there are two or more
    /// (`option` is the first); absent for one pick and for no answer.
    var picks: [Int64] = []
    /// What the asker named for the yard to take if nobody answers by
    /// `defaultAt`, as `OpenAsk` has it. Once the ask is answered it is the
    /// ask's own, whether the yard took it or a person answered first.
    var `default`: [Int64] = []
    var defaultAt: String = ""
    /// The answer that stands (`option`, `picks`) is the yard's, taken by
    /// default at `answeredAt` and no person's.
    var byDefault: Bool = false
    var answeredAt: String = ""
    /// Context files shown above the options; absent on an ask with none.
    var files: [BlobRef] = []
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
    /// The slide or frame a comment on a page points at; nil on every other
    /// note. The yard's `at` of a note is its time, so this is `on`.
    var on: PageAt? = nil
}

struct PageRow: Equatable, Sendable {
    var id: String = ""
    var title: String = ""
    var originator: String = ""
    var version: Int64 = 0
    var publishedAt: String = ""
    var author: String = ""
    var shared: Bool = false
    var host: String = ""
}

/// What `Search` found in the yard: a list of each kind, best first, at
/// most 12 beads and 5 of each other. A kind with nothing is empty, and
/// a yard fills `lines` for its operator alone.
struct Found: Equatable, Sendable {
    var beads: [FoundBead] = []
    var depots: [FoundName] = []
    var lines: [FoundLine] = []
    var crew: [FoundName] = []
    /// The beads that matched past those sent.
    var more: Int64 = 0
    /// The yard stopped early, so there may be others.
    var cut: Bool = false

    var isEmpty: Bool { beads.isEmpty && depots.isEmpty && lines.isEmpty && crew.isEmpty }
}

struct FoundBead: Equatable, Sendable {
    var id: String
    var title: String = ""
    var depot: String = ""
    var stage: String = ""
    var type: String = ""
    /// `open` or `closed`.
    var status: String = ""
    /// Where the words matched, where not the title alone: `text` or
    /// `note`. The yard's word for it is `in`.
    var inside: String = ""
}

/// A depot or a crew member found.
struct FoundName: Equatable, Sendable {
    var name: String
}

struct FoundLine: Equatable, Sendable {
    var name: String
    var depot: String = ""
}

/// A link that shows one published page to whoever holds its address, with no
/// account, as `LinksOfPage` lists it (docs/api.md). Whoever holds the address
/// reads the page, so nothing prints it, as nothing prints a `LoginCode`. Not
/// `PageLinks`, which opens a page's own address as it is tapped.
struct OutsideLink: Equatable, Sendable, Identifiable {
    var id: String = ""
    /// The page's bead.
    var page: String = ""
    /// The version it shows, from 1; 0 for a link that follows the page's
    /// current version (the yard sends none then).
    var version: Int64 = 0
    var expires: String = ""
    /// Who made it, and when.
    var by: String = ""
    var at: String = ""
    /// The whole address, where the yard tells it: not for a link made before it
    /// kept addresses, nor while the edge gave the page's links no host, and
    /// never from an older yard.
    var address: String?
}

extension OutsideLink {
    /// An `address` as a yard told it, but for white space around it, or nil
    /// where it holds none.
    static func address(_ told: String?) -> String? {
        let address = told?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return address.isEmpty ? nil : address
    }
}

extension OutsideLink: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String {
        "OutsideLink(\(id), page=\(page), version=\(version), expires=\(expires), by=\(by), at=\(at), "
            + "address=\(address == nil ? "none" : "<address>"))"
    }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: ["id": id, "page": page, "version": version, "expires": expires, "by": by, "at": at])
    }
}

/// What `MakePageLink` answers: the link and its whole address, which the
/// answer always holds. Whoever holds it reads the page, so nothing prints it.
struct MadeOutsideLink: Equatable, Sendable {
    var link: OutsideLink
    var address: String
}

extension MadeOutsideLink {
    /// The `address` of a `MakePageLink` answer's `result`, but for white
    /// space around it, or nil where it holds none: no `address`, one that is
    /// no string, or white space alone.
    static func address(in result: [String: Any]?) -> String? {
        OutsideLink.address(result?["address"] as? String)
    }
}

extension MadeOutsideLink: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "MadeOutsideLink(\(link.id), address=<address>)" }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: ["link": link])
    }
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
    var scriptedPolicy: String = ""
    /// `open` or `closed`. A yard that does not say (yardr-zkec) leaves it
    /// empty, and an empty one is an open bead.
    var status: String = ""
    var pageFrom: String = ""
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

/// One line of a session's screen stream (docs/api.md, "A session's pane,
/// live"): a frame, the beat, which is `at` alone, or `ended`, alone too.
struct ScreenLine: Equatable, Sendable {
    /// Milliseconds since the stream's first line.
    var at: Int64? = nil
    /// The bytes for a terminal; nil on a line that draws nothing.
    var frame: Data? = nil
    /// The frame draws the whole screen, of `cols` by `rows`.
    var full: Bool = false
    var cols: Int = 0
    var rows: Int = 0
    /// Why the stream ended, in words for a person.
    var ended: String? = nil
}

/// One line of the stream of what a crew member writes (docs/api.md, "A crew
/// member's text, live"): what changed, the beat, which is `at` alone, or
/// `ended`, alone too. What they write is mail, so nothing prints it.
struct WritingLine: Equatable, Sendable {
    /// Milliseconds since the stream's first line.
    var at: Int64? = nil
    /// `writing`, `working` (a tool runs), `asking` (it waits for a yes) or
    /// `ready`; empty where it is as it was.
    var state: String = ""
    /// Beside `state`: the tool that runs.
    var tool: String = ""
    /// Beside `state`: the seq of the card it waits for, 0 where none is named.
    /// It is the program's word, so what is shown of a card is the yard's.
    var ask: Int64 = 0
    /// Beside `text`: the seq of the mail the message answers, 0 where none.
    var answers: Int64 = 0
    /// The whole message, in place of what was told before, empty for one just
    /// begun; nil on a line that replaces nothing.
    var text: String? = nil
    /// What was added to the end of the message.
    var more: String = ""
    /// Why the stream ended, in words for a person.
    var ended: String? = nil
}

extension WritingLine: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "WritingLine(state: \(state), ask: \(ask), answers: \(answers))" }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: [:])
    }
}

/// What a session shows now, as `SessionScreen` reads it: text with the
/// terminal's ANSI styling.
struct SessionScreen: Equatable, Sendable {
    var screen: String = ""
}

/// What the agent of a session did last, as `SessionAction` answers: a line in
/// the agent's own words, and when, by the yard's clock. Both are empty where
/// the yard has nothing to say.
struct SessionAction: Equatable, Sendable {
    var text: String = ""
    var at: String = ""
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

extension ScreenLine: Decodable {
    enum CodingKeys: String, CodingKey {
        case at, frame, full, cols, rows, ended
    }

    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        at = box.optional(.at, of: Int64.self)
        // One that is no base64 is an error: with a frame lost, what stands
        // is no longer the pane's.
        frame = try box.decodeIfPresent(Data.self, forKey: .frame)
        full = box.bool(.full)
        cols = Int(box.int64(.cols))
        rows = Int(box.int64(.rows))
        ended = box.optional(.ended, of: String.self)
    }
}

extension WritingLine: Codable {
    enum CodingKeys: String, CodingKey {
        case at, state, tool, ask, answers, text, more, ended
    }

    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        at = box.optional(.at, of: Int64.self)
        state = box.string(.state)
        tool = box.string(.tool)
        ask = box.int64(.ask)
        answers = box.int64(.answers)
        text = box.optional(.text, of: String.self)
        more = box.string(.more)
        ended = box.optional(.ended, of: String.self)
    }
}

extension SessionScreen: Decodable {
    enum CodingKeys: String, CodingKey { case screen }

    init(from decoder: any Decoder) throws {
        screen = try decoder.container(keyedBy: CodingKeys.self).string(.screen)
    }
}

extension SessionAction: Decodable {
    enum CodingKeys: String, CodingKey { case text, at }

    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        text = box.string(.text)
        at = box.string(.at)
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
        case shellCards = "shell_cards"
        case generalCards = "general_cards"
        case autoUpgrade = "auto_upgrade"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        `operator` = box.string(.operator)
        blobMaxBytes = box.string(.blobMaxBytes)
        filesMax = box.string(.filesMax)
        shellCards = box.string(.shellCards)
        generalCards = box.string(.generalCards)
        autoUpgrade = box.string(.autoUpgrade)
    }
}

extension SwitchChange: Codable {
    enum CodingKeys: String, CodingKey {
        case key, was
        case now = "is"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        key = box.string(.key)
        was = box.bool(.was)
        now = box.bool(.now)
    }
}

extension ProviderStatusBoard: Codable {
    enum CodingKeys: String, CodingKey {
        case limits
        case signedOut = "signed_out"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        // A kind that cannot be read is an error, as it always was, not none lost.
        signedOut = try box.decodeIfPresent([SignedOutKind].self, forKey: .signedOut) ?? []
        limits = box.list(.limits, of: ProviderLimits.self)
    }
}

extension ProviderLimits: Codable {
    enum CodingKeys: String, CodingKey { case source, provider, login, at, plan, windows, unknown }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        source = box.string(.source)
        provider = box.string(.provider)
        login = box.string(.login)
        at = box.string(.at)
        plan = box.string(.plan)
        windows = box.list(.windows, of: UsageWindow.self)
        unknown = box.string(.unknown)
    }
}

extension UsageWindow: Codable {
    enum CodingKeys: String, CodingKey {
        case label, model, used, limit
        case usedPercent = "used_percent"
        case targetPercent = "target_percent"
        case resetsAt = "resets_at"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        label = box.string(.label)
        model = box.string(.model)
        usedPercent = box.optional(.usedPercent, of: Double.self)
        targetPercent = box.optional(.targetPercent, of: Double.self)
        resetsAt = box.string(.resetsAt)
        used = box.optional(.used, of: Double.self)
        limit = box.optional(.limit, of: Double.self)
    }
}

extension ProvidersBoard: Codable {
    enum CodingKeys: String, CodingKey { case kinds, accounts }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        // As `ProviderStatusBoard`'s: a kind that cannot be read is an error.
        kinds = try box.decodeIfPresent([ProviderKind].self, forKey: .kinds) ?? []
        accounts = box.optional(.accounts, of: [ProviderAccount].self)
    }
}

extension ProviderAccount: Codable {
    enum CodingKeys: String, CodingKey {
        case provider, label, kind, login, name, way, sources, groups, crew
        case signedIn = "signed_in"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        provider = box.string(.provider)
        label = box.string(.label)
        kind = box.string(.kind)
        login = box.string(.login)
        name = box.string(.name)
        way = box.string(.way)
        signedIn = box.string(.signedIn)
        sources = box.list(.sources, of: String.self)
        groups = box.list(.groups, of: String.self)
        crew = box.list(.crew, of: String.self)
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
        case hash, bytes, name, anchors
        case kind = "type"
        case pageKind = "page_kind"
        case anchorsTotal = "anchors_total"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        hash = box.string(.hash)
        kind = box.string(.kind)
        bytes = box.int64(.bytes)
        name = box.string(.name)
        pageKind = box.string(.pageKind)
        anchors = box.list(.anchors, of: PageAnchor.self)
        anchorsTotal = box.int64(.anchorsTotal)
    }
}

extension PageAnchor: Codable {
    enum CodingKeys: String, CodingKey { case id, heading }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        heading = box.string(.heading)
    }
}

extension PageAt: Codable {
    enum CodingKeys: String, CodingKey { case hash, id, heading, version }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        hash = box.string(.hash)
        id = box.string(.id)
        heading = box.string(.heading)
        version = box.int64(.version)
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
    enum CodingKeys: String, CodingKey { case seq, at, from, to, text, read, reactions, files, answered }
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
        answered = box.int64(.answered)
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

extension DepotPush: Codable {
    enum CodingKeys: String, CodingKey {
        case depot, off, does, back
        case backBy = "back_by"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        depot = box.string(.depot)
        off = box.bool(.off)
        does = box.list(.does, of: String.self)
        back = box.string(.back)
        backBy = box.string(.backBy)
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

extension RunFile: Codable {
    enum CodingKeys: String, CodingKey { case name, text }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        text = box.string(.text)
    }
}

extension Run: Codable {
    enum CodingKeys: String, CodingKey { case argv, command, description, ask, files }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        argv = box.list(.argv, of: String.self)
        command = box.string(.command)
        description = box.string(.description)
        ask = box.list(.ask, of: String.self)
        files = box.list(.files, of: RunFile.self)
    }
}

extension Follow: Codable {
    enum CodingKeys: String, CodingKey { case ask, option, command, argv, does, weight }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        ask = box.int64(.ask)
        option = box.int64(.option)
        command = box.string(.command)
        argv = box.list(.argv, of: String.self)
        does = box.list(.does, of: String.self)
        weight = box.list(.weight, of: AskWeight.self)
    }
}

extension OpenAsk: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, topic, ask, question, asker, since, secret, run, identity, weight, follows, several, recommended, options, files
        case `default`
        case beadTitle = "bead_title"
        case depotPush = "depot_push"
        case showsCode = "shows_code"
        case defaultAt = "default_at"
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
        identity = box.optional(.identity, of: Identity.self)
        depotPush = box.optional(.depotPush, of: DepotPush.self)
        weight = box.list(.weight, of: AskWeight.self)
        follows = box.list(.follows, of: Follow.self)
        showsCode = box.bool(.showsCode)
        `default` = box.list(.default, of: Int64.self)
        defaultAt = box.string(.defaultAt)
        several = box.bool(.several)
        recommended = box.list(.recommended, of: Int64.self)
        options = box.list(.options, of: AskOption.self)
        files = box.list(.files, of: BlobRef.self)
    }
}

extension DecidedAsk: Codable {
    enum CodingKeys: String, CodingKey {
        case bead, topic, ask, question, asker, since, state, option, words, by, secret, run, identity, weight, picks
        case `default`
        case beadTitle = "bead_title"
        case optionLabel = "option_label"
        case returnAt = "return_at"
        case depotPush = "depot_push"
        case showsCode = "shows_code"
        case pickLabels = "pick_labels"
        case defaultAt = "default_at"
        case byDefault = "by_default"
        case answeredAt = "answered_at"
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
        identity = box.optional(.identity, of: Identity.self)
        depotPush = box.optional(.depotPush, of: DepotPush.self)
        weight = box.list(.weight, of: AskWeight.self)
        showsCode = box.bool(.showsCode)
        picks = box.list(.picks, of: Int64.self)
        pickLabels = box.list(.pickLabels, of: String.self)
        `default` = box.list(.default, of: Int64.self)
        defaultAt = box.string(.defaultAt)
        byDefault = box.bool(.byDefault)
        answeredAt = box.string(.answeredAt)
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
    enum CodingKeys: String, CodingKey {
        case label, consequence, file
        case noteRequired = "note_required"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        label = box.string(.label)
        consequence = box.string(.consequence)
        noteRequired = box.bool(.noteRequired)
        file = box.optional(.file, of: BlobRef.self)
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
        case ask, to, asker, since, question, context, options, files, recommend, several, recommended, why, about, state, option, words, by, secret, run, identity, weight, follows, picks
        case `default`
        case returnAt = "return_at"
        case depotPush = "depot_push"
        case showsCode = "shows_code"
        case defaultAt = "default_at"
        case byDefault = "by_default"
        case answeredAt = "answered_at"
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
        files = box.list(.files, of: BlobRef.self)
        recommend = box.int64(.recommend)
        several = box.bool(.several)
        recommended = box.list(.recommended, of: Int64.self)
        why = box.string(.why)
        about = box.list(.about, of: AboutBead.self)
        state = box.string(.state)
        option = box.int64(.option)
        words = box.string(.words)
        by = box.string(.by)
        returnAt = box.string(.returnAt)
        secret = box.optional(.secret, of: Secret.self)
        run = box.optional(.run, of: Run.self)
        identity = box.optional(.identity, of: Identity.self)
        depotPush = box.optional(.depotPush, of: DepotPush.self)
        weight = box.list(.weight, of: AskWeight.self)
        follows = box.list(.follows, of: Follow.self)
        showsCode = box.bool(.showsCode)
        picks = box.list(.picks, of: Int64.self)
        `default` = box.list(.default, of: Int64.self)
        defaultAt = box.string(.defaultAt)
        byDefault = box.bool(.byDefault)
        answeredAt = box.string(.answeredAt)
    }
}

extension BeadNote: Codable {
    enum CodingKeys: String, CodingKey { case seq, kind, author, text, at, files, on }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        seq = box.int64(.seq)
        kind = box.string(.kind)
        author = box.string(.author)
        text = box.string(.text)
        at = box.string(.at)
        files = box.list(.files, of: BlobRef.self)
        on = box.optional(.on, of: PageAt.self)
    }
}

extension PageRow: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, originator, version, author, shared, host
        case publishedAt = "published_at"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        title = box.string(.title)
        originator = box.string(.originator)
        version = box.int64(.version)
        publishedAt = box.string(.publishedAt)
        author = box.string(.author)
        shared = box.bool(.shared)
        host = box.string(.host)
    }
}

extension Found: Codable {
    enum CodingKeys: String, CodingKey { case beads, depots, lines, crew, more, cut }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        beads = box.list(.beads, of: FoundBead.self)
        depots = box.list(.depots, of: FoundName.self)
        lines = box.list(.lines, of: FoundLine.self)
        crew = box.list(.crew, of: FoundName.self)
        more = box.int64(.more)
        cut = box.bool(.cut)
    }
}

extension FoundBead: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, depot, stage, type, status
        case inside = "in"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        title = box.string(.title)
        depot = box.string(.depot)
        stage = box.string(.stage)
        type = box.string(.type)
        status = box.string(.status)
        inside = box.string(.inside)
    }
}

extension FoundName: Codable {
    enum CodingKeys: String, CodingKey { case name }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
    }
}

extension FoundLine: Codable {
    enum CodingKeys: String, CodingKey { case name, depot }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        name = box.string(.name)
        depot = box.string(.depot)
    }
}

extension OutsideLink: Codable {
    enum CodingKeys: String, CodingKey { case id, page, version, expires, by, at, address }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        page = box.string(.page)
        version = box.int64(.version)
        expires = box.string(.expires)
        by = box.string(.by)
        at = box.string(.at)
        address = OutsideLink.address(box.optional(.address, of: String.self))
    }
}

extension Bead: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, body, stage, labels, notes, asks, status
        case pageFrom = "page_from"
        case scriptedPolicy = "scripted_policy"
        case scriptedPolicyCamel = "scriptedPolicy"
    }
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = box.string(.id)
        title = box.string(.title)
        body = box.string(.body)
        stage = box.string(.stage)
        labels = box.list(.labels, of: String.self)
        notes = box.list(.notes, of: BeadNote.self)
        asks = box.list(.asks, of: BeadAsk.self)
        scriptedPolicy = box.string(.scriptedPolicy)
        if scriptedPolicy.isEmpty {
            scriptedPolicy = box.string(.scriptedPolicyCamel)
        }
        status = box.string(.status)
        pageFrom = box.string(.pageFrom)
    }
    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(id, forKey: .id)
        try box.encode(title, forKey: .title)
        try box.encode(body, forKey: .body)
        try box.encode(stage, forKey: .stage)
        try box.encode(labels, forKey: .labels)
        try box.encode(notes, forKey: .notes)
        try box.encode(asks, forKey: .asks)
        try box.encode(scriptedPolicy, forKey: .scriptedPolicy)
        try box.encode(status, forKey: .status)
        try box.encode(pageFrom, forKey: .pageFrom)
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
