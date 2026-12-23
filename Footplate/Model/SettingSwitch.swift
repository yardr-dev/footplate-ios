/// A switch of the yard the drawer offers its operator's device, in the
/// order it is drawn. The raw value is the setting's key, as the yard's
/// `Settings`, `setting_changed` and `SetSwitch` have it. The label and the
/// sentence are the app's own words, as footplate and the designs (yardr-dstz
/// 3.1, yardr-06wz pick 3b) have them, never a word an agent wrote. The
/// notification extension builds it too, since `Settings` and `Board` read it.
enum SettingSwitch: String, CaseIterable, Sendable {
    /// Whether the yardmaster may file a card that runs one shell command on
    /// the yard's machine.
    case shellCards = "shell_cards"
    /// Whether the yardmaster may file a card that runs a yardr command with
    /// no card of its own.
    case generalCards = "general_cards"
    /// Whether the yard mails of a new release of yardr.
    case upgradeNotices = "auto_upgrade"

    var key: String { rawValue }

    var label: String {
        switch self {
        case .shellCards: "Shell cards"
        case .generalCards: "General cards"
        case .upgradeNotices: "Upgrade notices"
        }
    }

    /// What the row says under the label.
    var sentence: String {
        switch self {
        case .shellCards:
            "The yardmaster may ask you to run a shell command on this yard's machine. You see the whole command before you approve it. The yard cannot check what it does."
        case .generalCards:
            "The yardmaster may ask you to run a yardr command that has no card of its own. You see the whole command before you approve it. The yard cannot check what it does."
        case .upgradeNotices:
            "The yard mails you when a new release of yardr is out. It installs nothing."
        }
    }

    /// The setting's value where the switch stands `on`, or off: the setting
    /// keeps its own words, and only `SetSwitch` speaks in on and off.
    func value(_ on: Bool) -> String {
        switch self {
        case .shellCards, .generalCards: on ? "true" : "false"
        case .upgradeNotices: on ? "notify" : "off"
        }
    }

    /// Whether the setting's `value` is the switch standing on. Anything but
    /// its on value is off, an empty one among them.
    func isOn(_ value: String) -> Bool { value == self.value(true) }

    /// Whether turning it on lets a command a card shows run as typed on the
    /// yard's machine: the yard takes such an on only with `weighed`, which
    /// the phone's unlock gives. Off never takes it.
    var onTakesUnlock: Bool {
        switch self {
        case .shellCards, .generalCards: true
        case .upgradeNotices: false
        }
    }

    /// What the row says of a yard from before `SetSwitch`, as footplate says
    /// it: the switch is read, but the call to turn it from a device is not
    /// there, so it is turned on the yard's machine.
    var tooOld: String {
        "this yard is from before the switch: turn it on on the yard's machine with yardr settings set \(key) \(value(true))"
    }

    /// What the row says where the phone has no screen lock to pass: turning
    /// the switch on takes the unlock, and a phone with none cannot give it.
    var noLock: String {
        "This phone has no screen lock, and turning \(label.lowercased()) on takes its unlock: set a passcode in Settings first."
    }
}
