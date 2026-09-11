import SwiftUI

/// Shared card chrome for every widget: title row in the widget's accent color,
/// consistent padding, and a surface that depends on the appearance:
/// - light / dark: pressed into the ground (inner shadows, same colour as background)
/// - darkColor: the widget's tinted surface, no border
struct WidgetCard<Content: View, Accessory: View>: View {
    let title: String
    let tint: Theme.Tint
    @ViewBuilder var content: Content
    @ViewBuilder var accessory: Accessory

    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String,
         tint: Theme.Tint = Theme.tintNeutral,
         @ViewBuilder content: () -> Content,
         @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.title = title
        self.tint = tint
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .kerning(0.6)
                    .foregroundStyle(tint.accent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 6)
                accessory
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    @ViewBuilder private var surface: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        let mode = Theme.mode(for: colorScheme)
        switch mode {
        case .light, .dark:
            shape.fill(
                Theme.card
                    .shadow(.inner(color: Theme.insetShade(for: mode), radius: 6, x: 3, y: 3))
                    .shadow(.inner(color: Theme.insetLight(for: mode), radius: 6, x: -3, y: -3))
            )
        case .darkColor:
            shape.fill(tint.surface)
        }
    }
}

/// Manual refresh affordance for the card's accessory slot. Spins while the
/// caller reports work in flight; widgets keep the spinner up for a moment so
/// a fast round-trip still registers visually.
struct WidgetRefreshButton: View {
    let isRefreshing: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.muted)
                .rotationEffect(.degrees(isRefreshing ? 360 : 0))
                .animation(
                    isRefreshing
                        ? .linear(duration: 0.8).repeatForever(autoreverses: false)
                        : .default,
                    value: isRefreshing)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Small uniform "no data / error" line used by widgets.
struct WidgetPlaceholder: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.caption)
            .foregroundStyle(Theme.faint)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
