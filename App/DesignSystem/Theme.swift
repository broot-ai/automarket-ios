import SwiftUI
import UIKit
import CoreHaptics

// MARK: - Цвета и типографика

enum Theme {
    static let accent = Color(red: 0.93, green: 0.16, blue: 0.20)           // фирменный красный (как свет на иконке)
    static let accentDeep = Color(red: 0.60, green: 0.05, blue: 0.09)
    static let graphite = Color(red: 0.043, green: 0.047, blue: 0.059)
    static let success = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let warning = Color(red: 1.0, green: 0.78, blue: 0.2)
    static let danger = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let verified = Color(red: 0.2, green: 0.6, blue: 1.0)

    static let accentGradient = LinearGradient(colors: [accent, accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let cardRadius: CGFloat = 24
    static let smallRadius: CGFloat = 16
}

/// Фон приложения: глубокий графит с мягким свечением акцента (в светлой теме — системный фон)
struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            (scheme == .dark ? Theme.graphite : Color(uiColor: .systemGroupedBackground))
            RadialGradient(colors: [Theme.accent.opacity(scheme == .dark ? 0.18 : 0.10), .clear], center: .topTrailing, startRadius: 10, endRadius: 520)
            RadialGradient(colors: [Color(white: 1).opacity(scheme == .dark ? 0.04 : 0.0), .clear], center: .bottomLeading, startRadius: 10, endRadius: 600)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Тактильная отдача

enum Haptics {
    enum Kind { case light, medium, success, warning, error, select }
    static func tap(_ k: Kind = .light) {
        switch k {
        case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .select: UISelectionFeedbackGenerator().selectionChanged()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private static var engine: CHHapticEngine?
    /// «Двойной пульс» Core Haptics — для публикации объявления и успешной сделки
    static func celebrate() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { tap(.success); return }
        do {
            if engine == nil { engine = try CHHapticEngine(); try engine?.start() }
            let events = [0.0, 0.12, 0.3].enumerated().map { i, t in
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: i == 2 ? 1.0 : 0.6),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5),
                ], relativeTime: t)
            }
            let player = try engine?.makePlayer(with: try CHHapticPattern(events: events, parameters: []))
            try player?.start(atTime: 0)
        } catch { tap(.success) }
    }
}

// MARK: - Стеклянные поверхности

extension View {
    /// Стеклянная карточка (Liquid Glass iOS 26)
    func glassCard(_ radius: CGFloat = Theme.cardRadius, interactive: Bool = false) -> some View {
        self.glassEffect(interactive ? .regular.interactive() : .regular, in: .rect(cornerRadius: radius))
    }
    /// Плотная карточка для контента, где важна читаемость (стекло не везде)
    func solidCard(_ radius: CGFloat = Theme.cardRadius) -> some View {
        self.background(.background.secondary, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.06)))
    }
    func appBackground() -> some View { self.background(AppBackground()) }
}

/// Карточка-контейнер со стеклом
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = Theme.cardRadius
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius)
    }
}

// MARK: - Кнопки

/// Кнопка со стеклом и состояниями: обычная, загрузка, недоступна
struct GlassButton: View {
    enum Style { case glass, prominent, danger }
    var title: String
    var icon: String? = nil
    var style: Style = .glass
    var isLoading = false
    var fullWidth = true
    var action: () -> Void

    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button {
            Haptics.tap(.light)
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading { ProgressView().tint(style == .glass ? .primary : .white) }
                else if let icon { Image(systemName: icon).font(.body.weight(.semibold)) }
                Text(title).font(.body.weight(.semibold)).lineLimit(1)
            }
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, 6)
        }
        .disabled(isLoading)
        .modifier(GlassButtonStyleMod(style: style))
        .controlSize(.large)
        .opacity(enabled ? 1 : 0.5)
        .animation(.snappy, value: isLoading)
    }
}
private struct GlassButtonStyleMod: ViewModifier {
    let style: GlassButton.Style
    @ViewBuilder func body(content: Content) -> some View {
        switch style {
        case .glass: content.buttonStyle(.glass)
        case .prominent: content.buttonStyle(.glassProminent).tint(Theme.accent)
        case .danger: content.buttonStyle(.glassProminent).tint(Theme.danger)
        }
    }
}

/// Круглая стеклянная кнопка-иконка
struct GlassIconButton: View {
    var icon: String
    var tint: Color? = nil
    var size: CGFloat = 44
    var action: () -> Void
    var body: some View {
        Button { Haptics.tap(.light); action() } label: {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(tint ?? .primary)
                .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// Плавающая кнопка действия (например, «Показать на карте»)
struct GlassFloatingActionButton: View {
    var title: String
    var icon: String
    var action: () -> Void
    var body: some View {
        Button { Haptics.tap(.medium); action() } label: {
            Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).padding(.horizontal, 18).padding(.vertical, 13)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Theme.accent.opacity(0.35)).interactive(), in: .capsule)
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}

// MARK: - Чипы, бейджи, заголовки

struct Chip: View {
    var title: String
    var icon: String? = nil
    var selected = false
    var action: () -> Void
    var body: some View {
        Button { Haptics.tap(.select); action() } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(selected ? .white : .primary)
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .glassEffect(selected ? .regular.tint(Theme.accent).interactive() : .regular.interactive(), in: .capsule)
        .animation(.snappy, value: selected)
    }
}

struct Badge: View {
    var text: String
    var color: Color = Theme.accent
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(color.gradient, in: .capsule)
    }
}

struct VerifiedMark: View {
    var body: some View {
        Image(systemName: "checkmark.seal.fill").foregroundStyle(.white, Theme.verified).font(.subheadline)
            .accessibilityLabel("Проверенный продавец")
    }
}

struct SectionHeader: View {
    var title: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.bold())
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer()
            if let action {
                Button("Все", action: action).font(.subheadline.weight(.semibold)).tint(Theme.accent)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct StatTile: View {
    var title: String
    var value: String
    var icon: String
    var tint: Color = Theme.accent
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.headline).foregroundStyle(tint)
            Text(value).font(.title2.bold()).contentTransition(.numericText()).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(20)
        .accessibilityElement(children: .combine)
    }
}

struct InfoRow: View {
    var title: String
    var value: String
    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
