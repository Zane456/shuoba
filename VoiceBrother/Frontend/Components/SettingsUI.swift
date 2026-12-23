import SwiftUI

// Shared building blocks for every page. Titles, navigation and big numbers are
// serif (`vbSong`, `vbNumber`); text to read or operate stays in the system font.
// Only the sizes below; icons may size themselves.

extension Font {
    /// Songti ships with every Mac, unlike the rounded and Kai faces.
    static func vbSong(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "STSongti-SC-Bold" : "STSongti-SC-Regular", fixedSize: size)
    }
    static func vbNumber(_ size: CGFloat) -> Font { .system(size: size, design: .serif) }

    static let vbTitle = vbSong(27)
    static let vbHeadline = Font.system(size: 17, weight: .semibold)
    static let vbBody = Font.system(size: 13)
    static let vbBodyStrong = Font.system(size: 13, weight: .medium)
    static let vbCaption = Font.system(size: 12)
    static let vbSmall = Font.system(size: 11)
}

enum PageMetrics {
    static let horizontal: CGFloat = 36
    static let top: CGFloat = 36
    /// Strip of sky above every page but 首页.
    static let header: CGFloat = 98
    static let bottom: CGFloat = 36
    /// Longest comfortable line; wider windows get margins instead.
    static let columnWidth: CGFloat = 680
}

extension View {
    /// The one content column: page titles and cards share its edges.
    func pageColumn() -> some View {
        frame(maxWidth: PageMetrics.columnWidth, alignment: .leading)
            .padding(.horizontal, PageMetrics.horizontal)
            .frame(maxWidth: .infinity)
    }
}

/// Plain button that gives a little when pressed.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

// MARK: - Page

struct PageHeader<Accessory: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    let title: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack {
            Text(title)
                .font(.vbTitle)
                .foregroundColor(theme.sky.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            accessory
        }
        .pageColumn()
        .padding(.top, 24) // level with the app name in the sidebar
        .frame(height: PageMetrics.header)
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// Title + one scrolling column of groups.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: title)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { content }
                    .pageColumn()
                    .padding(.top, 24)
                    .padding(.bottom, PageMetrics.bottom)
                    .installOverlayScroller()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Group and rows

/// Heading above one card; an empty title leaves the card alone. Rows inside supply
/// their own padding.
struct SettingsGroup<Trailing: View, Content: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.vbSong(15, bold: true))
                        .foregroundColor(theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    trailing
                }
            }

            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
        }
    }
}

extension SettingsGroup where Trailing == EmptyView {
    init(title: String = "", @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct SettingsRow<Trailing: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.vbBody)
                    .foregroundColor(theme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.vbCaption)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
    }
}

/// Row whose right side is a plain value.
struct ValueRow: View {
    @EnvironmentObject private var theme: ThemeManager
    let title: String
    var subtitle: String? = nil
    let value: String
    var isProblem = false

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle) {
            Text(value)
                .font(.vbCaption)
                .foregroundColor(isProblem ? theme.statusFail : theme.textSecondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(CustomToggleStyle())
                .labelsHidden()
                .accessibilityLabel(title)
        }
    }
}

struct RowDivider: View {
    @EnvironmentObject private var theme: ThemeManager
    var body: some View {
        Rectangle()
            .fill(theme.border)
            .frame(height: 1)
            .padding(.horizontal, 16)
    }
}

/// Everything a first-time user can ignore. Remembers whether it was opened.
struct MoreSettings<Content: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    @AppStorage private var isOpen: Bool
    private let content: Content

    init(page: String, @ViewBuilder content: () -> Content) {
        _isOpen = AppStorage(wrappedValue: false, "moreSettings.\(page)")
        self.content = content()
    }

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.35, bounce: 0.1)) { isOpen.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(isOpen ? "收起更多设置" : "更多设置")
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .font(.vbBodyStrong)
            .foregroundColor(theme.textSecondary)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())

        if isOpen {
            VStack(alignment: .leading, spacing: 24) { content }
                .transition(.opacity.combined(with: .offset(y: -8)))
        }
    }
}

/// Dot + short state text, optionally followed by a retry link.
struct StatusLine: View {
    @EnvironmentObject private var theme: ThemeManager
    let color: Color
    let text: String
    var retry: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.vbCaption).foregroundColor(theme.textSecondary)
            if let retry { LinkButton("重试", action: retry) }
        }
    }
}

/// Red inline note for "this won't work until you fix it".
struct ProblemNote: View {
    @EnvironmentObject private var theme: ThemeManager
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11))
            Text(text).font(.vbCaption).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(theme.stop)
    }
}

struct LinkButton: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isEnabled ? theme.accent : theme.textTertiary)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

/// Neutral pill: key names, current model.
struct Chip: View {
    @EnvironmentObject private var theme: ThemeManager
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(theme.textPrimary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.tagBackground))
    }
}

/// Label column + control, for API settings.
struct FieldRow<Content: View>: View {
    @EnvironmentObject private var theme: ThemeManager
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.vbBody)
                .foregroundColor(theme.textSecondary)
                .frame(width: 88, alignment: .leading)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    /// The app's one text-field look.
    func fieldStyle() -> some View { modifier(FieldStyle()) }
}

private struct FieldStyle: ViewModifier {
    @EnvironmentObject private var theme: ThemeManager
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.vbBody)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(theme.border, lineWidth: 1))
    }
}

extension String {
    /// "/Users/me/Documents" → "~/Documents", for showing paths.
    var abbreviatingHome: String { (self as NSString).abbreviatingWithTildeInPath }
}
