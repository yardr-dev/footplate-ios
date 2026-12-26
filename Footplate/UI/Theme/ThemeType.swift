import SwiftUI
import UIKit

// Phone roles from yardr-design/tokens/typography.css. Keep the bundled face
// while allowing the system's Dynamic Type size to scale both type and leading.
// `lead` has no token: it is the first line of an ask's card in a conversation,
// the body's size and line in the label's weight (footplate-ios-712j).
enum ThemeType: String, CaseIterable {
    case title, section, label, body, lead, meta, code

    var face: String {
        switch self {
        case .title, .section: "IBMPlexSans-SemiBold"
        case .label, .lead: "IBMPlexSans-Medium"
        case .body, .meta: "IBMPlexSans-Regular"
        case .code: "IBMPlexMono-Regular"
        }
    }

    var size: CGFloat {
        switch self {
        case .title: 20
        case .section, .body, .lead: 16
        case .label, .code: 14
        case .meta: 13
        }
    }

    var leading: CGFloat {
        switch self {
        case .title: 28
        case .section, .body, .lead: 24
        case .label, .code: 20
        case .meta: 18
        }
    }

    var extraLeading: CGFloat {
        max(0, leading - (UIFont(name: face, size: size)?.lineHeight ?? size))
    }

    var weight: Int {
        switch self {
        case .title, .section: 600
        case .label, .lead: 500
        default: 400
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .title: .title3
        case .section: .headline
        case .label: .subheadline
        case .body, .lead: .body
        case .meta: .caption
        case .code: .callout
        }
    }

    var font: Font { .custom(face, size: size, relativeTo: textStyle) }
}

private struct ThemeTypeModifier: ViewModifier {
    let role: ThemeType
    @ScaledMetric private var extraLeading: CGFloat

    init(role: ThemeType) {
        self.role = role
        _extraLeading = ScaledMetric(wrappedValue: role.extraLeading, relativeTo: role.textStyle)
    }

    func body(content: Content) -> some View {
        content.font(role.font).lineSpacing(extraLeading)
    }
}

extension View {
    func themeType(_ role: ThemeType) -> some View {
        modifier(ThemeTypeModifier(role: role))
    }
}
