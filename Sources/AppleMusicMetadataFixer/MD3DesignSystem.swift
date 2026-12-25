import AppKit
import SwiftUI

// MARK: - Material Design 3 Color Scheme (HCT Tonal System)

struct MD3ColorScheme: Equatable {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color

    let secondaryContainer: Color
    let onSecondaryContainer: Color

    let tertiaryContainer: Color
    let onTertiaryContainer: Color

    let error: Color
    let onError: Color
    let errorContainer: Color
    let onErrorContainer: Color

    let surface: Color
    let surfaceContainerLowest: Color
    let surfaceContainerLow: Color
    let surfaceContainer: Color
    let surfaceContainerHigh: Color
    let surfaceContainerHighest: Color

    let onSurface: Color
    let onSurfaceVariant: Color
    let outline: Color
    let outlineVariant: Color

    let inverseSurface: Color
    let inverseOnSurface: Color
    let inversePrimary: Color

    let scrim: Color
    let shadow: Color
    let isDark: Bool

    static func resolve(for scheme: ColorScheme) -> MD3ColorScheme {
        if scheme == .dark {
            return MD3ColorScheme(
                primary: Color(hex: 0xA8C7FA),
                onPrimary: Color(hex: 0x062E6F),
                primaryContainer: Color(hex: 0x0842A0),
                onPrimaryContainer: Color(hex: 0xD3E3FD),
                secondaryContainer: Color(hex: 0x283B54),
                onSecondaryContainer: Color(hex: 0xD3E3FD),
                tertiaryContainer: Color(hex: 0x0F5223),
                onTertiaryContainer: Color(hex: 0xC4EED0),
                error: Color(hex: 0xF2B8B5),
                onError: Color(hex: 0x601410),
                errorContainer: Color(hex: 0x8C1D18),
                onErrorContainer: Color(hex: 0xF9DEDC),
                surface: Color(hex: 0x131314),
                surfaceContainerLowest: Color(hex: 0x0E0E0F),
                surfaceContainerLow: Color(hex: 0x1B1C1E),
                surfaceContainer: Color(hex: 0x1E1F22),
                surfaceContainerHigh: Color(hex: 0x282A2E),
                surfaceContainerHighest: Color(hex: 0x33353A),
                onSurface: Color(hex: 0xE3E3E6),
                onSurfaceVariant: Color(hex: 0xC4C7C5),
                outline: Color(hex: 0x8E918F),
                outlineVariant: Color(hex: 0x444746),
                inverseSurface: Color(hex: 0xE3E3E6),
                inverseOnSurface: Color(hex: 0x2F3033),
                inversePrimary: Color(hex: 0x0B57D0),
                scrim: Color.black.opacity(0.42),
                shadow: Color.black.opacity(0.42),
                isDark: true
            )
        } else {
            return MD3ColorScheme(
                primary: Color(hex: 0x0B57D0),
                onPrimary: Color(hex: 0xFFFFFF),
                primaryContainer: Color(hex: 0xD3E3FD),
                onPrimaryContainer: Color(hex: 0x041E49),
                secondaryContainer: Color(hex: 0xD7E3F7),
                onSecondaryContainer: Color(hex: 0x101D2D),
                tertiaryContainer: Color(hex: 0xC4EED0),
                onTertiaryContainer: Color(hex: 0x072711),
                error: Color(hex: 0xB3261E),
                onError: Color(hex: 0xFFFFFF),
                errorContainer: Color(hex: 0xF9DEDC),
                onErrorContainer: Color(hex: 0x410E0B),
                surface: Color(hex: 0xF8FAFD),
                surfaceContainerLowest: Color(hex: 0xFFFFFF),
                surfaceContainerLow: Color(hex: 0xF3F6FC),
                surfaceContainer: Color(hex: 0xEDF2FA),
                surfaceContainerHigh: Color(hex: 0xE7ECF6),
                surfaceContainerHighest: Color(hex: 0xE1E6F0),
                onSurface: Color(hex: 0x1F1F1F),
                onSurfaceVariant: Color(hex: 0x444746),
                outline: Color(hex: 0x747775),
                outlineVariant: Color(hex: 0xC4C7C5),
                inverseSurface: Color(hex: 0x303030),
                inverseOnSurface: Color(hex: 0xF2F2F2),
                inversePrimary: Color(hex: 0xA8C7FA),
                scrim: Color.black.opacity(0.28),
                shadow: Color.black.opacity(0.12),
                isDark: false
            )
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Shape, Motion, Typography & State Tokens

enum MD3Shape {
    static let extraSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let largeIncreased: CGFloat = 20
    static let extraLarge: CGFloat = 28

    static func segmentedListShape(
        index: Int,
        count: Int,
        isSelected: Bool = false
    ) -> UnevenRoundedRectangle {
        if isSelected || count <= 1 {
            return UnevenRoundedRectangle(
                topLeadingRadius: large,
                bottomLeadingRadius: large,
                bottomTrailingRadius: large,
                topTrailingRadius: large,
                style: .continuous
            )
        }
        let topR: CGFloat = index == 0 ? large : extraSmall
        let bottomR: CGFloat = index == count - 1 ? large : extraSmall
        return UnevenRoundedRectangle(
            topLeadingRadius: topR,
            bottomLeadingRadius: bottomR,
            bottomTrailingRadius: bottomR,
            topTrailingRadius: topR,
            style: .continuous
        )
    }
}

enum MD3Motion {
    static let expressiveFastSpatial = Animation.spring(duration: 0.24, bounce: 0.20)
    static let expressiveDefaultSpatial = Animation.spring(duration: 0.36, bounce: 0.14)
    static let fastEffects = Animation.spring(duration: 0.15, bounce: 0.0)
    static let defaultEffects = Animation.spring(duration: 0.24, bounce: 0.0)
}

enum MD3Type {
    static let headlineSmall = Font.system(size: 19, weight: .semibold)
    static let titleLarge = Font.system(size: 17, weight: .semibold)
    static let titleMedium = Font.system(size: 14.5, weight: .semibold)
    static let titleSmall = Font.system(size: 13, weight: .semibold)
    static let bodyMedium = Font.system(size: 12.5, weight: .regular)
    static let bodySmall = Font.system(size: 11.5, weight: .regular)
    static let labelLarge = Font.system(size: 13, weight: .medium)
    static let labelMedium = Font.system(size: 11.5, weight: .medium)
    static let labelSmall = Font.system(size: 10.5, weight: .medium)
}

enum MD3StateOpacity {
    static let hover: Double = 0.08
    static let pressed: Double = 0.10
    static let disabledContainer: Double = 0.12
    static let disabledContent: Double = 0.38
}

// MARK: - Gaussian Blur Surface (Native macOS NSVisualEffectView + Window Transparency)

struct MD3WindowBlurConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
        }
    }
}

struct MD3VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct MD3FrostedSurface<S: InsettableShape>: View {
    let shape: S
    let tint: Color
    let tintOpacity: Double
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .withinWindow
    var borderColor: Color? = nil

    var body: some View {
        ZStack {
            MD3VisualEffectBlur(material: material, blendingMode: blendingMode)
            tint.opacity(tintOpacity)
        }
        .clipShape(shape)
        .overlay {
            if let borderColor {
                shape.strokeBorder(borderColor, lineWidth: 0.9)
            }
        }
    }
}

// MARK: - M3 Common Buttons

enum MD3ButtonVariant {
    case filled
    case tonal
    case outlined
    case text
    case destructiveText
}

struct MD3ButtonStyle: ButtonStyle {
    let variant: MD3ButtonVariant
    let colors: MD3ColorScheme
    var compact: Bool = false

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    private var height: CGFloat { compact ? 32 : 40 }

    private var horizontalPadding: CGFloat {
        switch variant {
        case .text, .destructiveText: return compact ? 10 : 12
        default: return compact ? 14 : 18
        }
    }

    private var containerColor: Color {
        guard isEnabled else {
            return (variant == .text || variant == .outlined || variant == .destructiveText)
                ? .clear
                : colors.onSurface.opacity(MD3StateOpacity.disabledContainer)
        }
        switch variant {
        case .filled: return colors.primary
        case .tonal: return colors.secondaryContainer
        case .outlined, .text, .destructiveText: return .clear
        }
    }

    private var contentColor: Color {
        guard isEnabled else {
            return colors.onSurface.opacity(MD3StateOpacity.disabledContent)
        }
        switch variant {
        case .filled: return colors.onPrimary
        case .tonal: return colors.onSecondaryContainer
        case .outlined, .text: return colors.primary
        case .destructiveText: return colors.error
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let radius = configuration.isPressed ? (compact ? MD3Shape.small : MD3Shape.medium) : height / 2
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let stateOpacity: Double = !isEnabled ? 0 : (configuration.isPressed ? MD3StateOpacity.pressed : (isHovered ? MD3StateOpacity.hover : 0))

        return configuration.label
            .font(compact ? MD3Type.labelMedium : MD3Type.labelLarge)
            .foregroundStyle(contentColor)
            .padding(.horizontal, horizontalPadding)
            .frame(minHeight: height)
            .background(containerColor, in: shape)
            .overlay { shape.fill(contentColor.opacity(stateOpacity)) }
            .overlay {
                if variant == .outlined {
                    shape.strokeBorder(isEnabled ? colors.outline : colors.onSurface.opacity(0.12), lineWidth: 1)
                }
            }
            .contentShape(shape)
            .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
            .animation(MD3Motion.expressiveFastSpatial, value: configuration.isPressed)
    }
}

// MARK: - M3 Icon Button

enum MD3IconButtonVariant {
    case standard
    case tonal
    case outlined
}

struct MD3IconButton: View {
    let systemName: String
    let variant: MD3IconButtonVariant
    let colors: MD3ColorScheme
    var size: CGFloat = 36
    var iconSize: CGFloat = 14.5
    var selected: Bool = false
    var helpText: String = ""
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false
    @State private var isPressed = false

    private var containerColor: Color {
        guard isEnabled else {
            return variant == .tonal ? colors.onSurface.opacity(MD3StateOpacity.disabledContainer) : .clear
        }
        switch variant {
        case .standard: return .clear
        case .tonal: return selected ? colors.secondaryContainer : colors.surfaceContainerHigh
        case .outlined: return selected ? colors.secondaryContainer : .clear
        }
    }

    private var contentColor: Color {
        guard isEnabled else { return colors.onSurface.opacity(MD3StateOpacity.disabledContent) }
        switch variant {
        case .standard: return selected ? colors.primary : colors.onSurfaceVariant
        case .tonal, .outlined: return selected ? colors.onSecondaryContainer : colors.onSurfaceVariant
        }
    }

    var body: some View {
        let radius: CGFloat = isPressed ? MD3Shape.small : (selected ? MD3Shape.medium : size / 2)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(contentColor)
                .frame(width: size, height: size)
                .background(containerColor, in: shape)
                .overlay { shape.fill(contentColor.opacity(isHovered ? MD3StateOpacity.hover : 0)) }
                .overlay {
                    if variant == .outlined && !selected {
                        shape.strokeBorder(colors.outline, lineWidth: 1)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !isPressed { isPressed = true } }
                .onEnded { _ in isPressed = false }
        )
        .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
        .animation(MD3Motion.expressiveFastSpatial, value: isPressed)
        .animation(MD3Motion.expressiveFastSpatial, value: selected)
        .help(helpText)
    }
}

// MARK: - M3 Expressive Split Button (Native AppKit NSMenu Trigger)

struct MD3SplitMenuItem {
    let title: String
    let systemImage: String?
    let isDivider: Bool
    let isChecked: Bool
    let action: (() -> Void)?

    static func action(
        _ title: String,
        systemImage: String? = nil,
        isChecked: Bool = false,
        action: @escaping () -> Void
    ) -> MD3SplitMenuItem {
        MD3SplitMenuItem(title: title, systemImage: systemImage, isDivider: false, isChecked: isChecked, action: action)
    }

    static var divider: MD3SplitMenuItem {
        MD3SplitMenuItem(title: "", systemImage: nil, isDivider: true, isChecked: false, action: nil)
    }
}

private final class MD3MenuActionTrampoline: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func invoke() { handler() }
}

private final class MD3MenuHostNSView: NSView {
    var items: [MD3SplitMenuItem] = []
    var onOpenChange: ((Bool) -> Void)?
    private var trampolines: [MD3MenuActionTrampoline] = []

    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        trampolines.removeAll()

        for entry in items {
            if entry.isDivider {
                menu.addItem(.separator())
                continue
            }
            let menuItem = NSMenuItem(title: entry.title, action: #selector(MD3MenuActionTrampoline.invoke), keyEquivalent: "")
            if let handler = entry.action {
                let trampoline = MD3MenuActionTrampoline(handler)
                trampolines.append(trampoline)
                menuItem.target = trampoline
                menuItem.isEnabled = true
            } else {
                menuItem.isEnabled = false
            }
            menuItem.state = entry.isChecked ? .on : .off
            if let symbol = entry.systemImage,
               let image = NSImage(systemSymbolName: symbol, accessibilityDescription: entry.title) {
                image.isTemplate = true
                menuItem.image = image
            }
            menu.addItem(menuItem)
        }

        menu.update()
        let x = bounds.width - menu.size.width
        onOpenChange?(true)
        menu.popUp(positioning: nil, at: NSPoint(x: x, y: bounds.height + 6), in: self)
        onOpenChange?(false)
    }
}

private struct MD3NativeMenuTrigger: NSViewRepresentable {
    let items: [MD3SplitMenuItem]
    let onOpenChange: (Bool) -> Void

    func makeNSView(context: Context) -> MD3MenuHostNSView {
        let view = MD3MenuHostNSView()
        view.items = items
        view.onOpenChange = onOpenChange
        return view
    }

    func updateNSView(_ nsView: MD3MenuHostNSView, context: Context) {
        nsView.items = items
        nsView.onOpenChange = onOpenChange
    }
}

struct MD3SplitButton: View {
    let title: String
    let systemImage: String
    let isRunning: Bool
    let colors: MD3ColorScheme
    let menuItems: [MD3SplitMenuItem]
    let primaryAction: () -> Void

    @State private var leadingHovered = false
    @State private var trailingHovered = false
    @State private var isMenuOpen = false

    private let height: CGFloat = 40
    private let outerR: CGFloat = 20
    private let innerR: CGFloat = 4

    var body: some View {
        HStack(spacing: 2) {
            let leadingShape = UnevenRoundedRectangle(
                topLeadingRadius: outerR,
                bottomLeadingRadius: outerR,
                bottomTrailingRadius: isRunning ? outerR : innerR,
                topTrailingRadius: isRunning ? outerR : innerR,
                style: .continuous
            )
            let bg = isRunning ? colors.errorContainer : colors.primary
            let fg = isRunning ? colors.onErrorContainer : colors.onPrimary

            Button(action: primaryAction) {
                HStack(spacing: 7) {
                    Image(systemName: systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(title)
                        .font(MD3Type.labelLarge)
                }
                .foregroundStyle(fg)
                .padding(.leading, 18)
                .padding(.trailing, isRunning ? 18 : 14)
                .frame(height: height)
                .background(bg, in: leadingShape)
                .overlay { leadingShape.fill(fg.opacity(leadingHovered ? MD3StateOpacity.hover : 0)) }
                .contentShape(leadingShape)
            }
            .buttonStyle(.plain)
            .onHover { h in withAnimation(MD3Motion.fastEffects) { leadingHovered = h } }

            if !isRunning {
                let trailingShape = UnevenRoundedRectangle(
                    topLeadingRadius: isMenuOpen ? outerR : innerR,
                    bottomLeadingRadius: isMenuOpen ? outerR : innerR,
                    bottomTrailingRadius: outerR,
                    topTrailingRadius: outerR,
                    style: .continuous
                )
                ZStack {
                    trailingShape.fill(colors.primary)
                    trailingShape.fill(colors.onPrimary.opacity((trailingHovered || isMenuOpen) ? MD3StateOpacity.hover : 0))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(colors.onPrimary)
                        .rotationEffect(.degrees(isMenuOpen ? 180 : 0))
                        .allowsHitTesting(false)

                    MD3NativeMenuTrigger(items: menuItems) { open in
                        withAnimation(MD3Motion.expressiveFastSpatial) {
                            isMenuOpen = open
                        }
                    }
                }
                .frame(width: 38, height: height)
                .clipShape(trailingShape)
                .onHover { h in withAnimation(MD3Motion.fastEffects) { trailingHovered = h } }
                .transition(.scale(scale: 0.7, anchor: .leading).combined(with: .opacity))
                .help("更多扫描范围")
            }
        }
        .animation(MD3Motion.expressiveFastSpatial, value: isRunning)
        .animation(MD3Motion.expressiveFastSpatial, value: isMenuOpen)
    }
}

// MARK: - M3 Switch, Checkbox, Chips, Segmented Buttons & Badge

struct MD3Switch: View {
    let isOn: Bool
    let colors: MD3ColorScheme
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? colors.primary : colors.surfaceContainerHighest)
                    .frame(width: 44, height: 25)
                    .overlay {
                        if !isOn {
                            Capsule().strokeBorder(colors.outline, lineWidth: 1.5)
                        }
                    }

                ZStack {
                    Circle()
                        .fill(isOn ? colors.onPrimary : colors.outline)
                        .frame(width: isOn ? 19 : 13, height: isOn ? 19 : 13)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(colors.onPrimaryContainer)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, isOn ? 3 : 6)
            }
            .overlay {
                if isHovered {
                    Capsule().fill((isOn ? colors.primary : colors.onSurface).opacity(MD3StateOpacity.hover))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
        .animation(MD3Motion.expressiveFastSpatial, value: isOn)
    }
}

struct MD3Checkbox: View {
    let checked: Bool
    let colors: MD3ColorScheme
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill((checked ? colors.primary : colors.onSurface).opacity(isHovered ? MD3StateOpacity.hover : 0))
                    .frame(width: 34, height: 34)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(checked ? colors.primary : .clear)
                    .frame(width: 18, height: 18)
                    .overlay {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(checked ? colors.primary : colors.onSurfaceVariant, lineWidth: 1.8)
                    }
                if checked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(colors.onPrimary)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(width: 34, height: 34)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
        .animation(MD3Motion.expressiveFastSpatial, value: checked)
    }
}

struct MD3FilterChip: View {
    let label: String
    var count: Int? = nil
    let selected: Bool
    let colors: MD3ColorScheme
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MD3Shape.small, style: .continuous)
        let fg = selected ? colors.onSecondaryContainer : colors.onSurfaceVariant

        Button(action: action) {
            HStack(spacing: 6) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
                Text(label).font(MD3Type.labelMedium)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(MD3Type.labelSmall.monospacedDigit())
                        .opacity(0.8)
                }
            }
            .foregroundStyle(fg)
            .padding(.leading, selected ? 10 : 14)
            .padding(.trailing, 14)
            .frame(height: 32)
            .background(selected ? colors.secondaryContainer : .clear, in: shape)
            .overlay { shape.fill(fg.opacity(isHovered ? MD3StateOpacity.hover : 0)) }
            .overlay {
                if !selected { shape.strokeBorder(colors.outlineVariant, lineWidth: 1) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
        .animation(MD3Motion.expressiveFastSpatial, value: selected)
    }
}

struct MD3AssistTag: View {
    let label: String
    var tonal: Bool = false
    let colors: MD3ColorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MD3Shape.small, style: .continuous)
        Text(label)
            .font(MD3Type.labelSmall)
            .foregroundStyle(tonal ? colors.onTertiaryContainer : colors.onSurfaceVariant)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(tonal ? colors.tertiaryContainer : colors.surfaceContainerHigh, in: shape)
            .overlay {
                if !tonal {
                    shape.strokeBorder(colors.outlineVariant.opacity(0.6), lineWidth: 0.75)
                }
            }
    }
}

struct MD3SegmentedButtons<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    let colors: MD3ColorScheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                let isSelected = selection == option
                Button {
                    withAnimation(MD3Motion.expressiveFastSpatial) { selection = option }
                } label: {
                    HStack(spacing: 5) {
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                        }
                        Text(label(option)).font(MD3Type.labelMedium)
                    }
                    .foregroundStyle(isSelected ? colors.onSecondaryContainer : colors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(isSelected ? colors.secondaryContainer : .clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < options.count - 1 {
                    Rectangle().fill(colors.outline).frame(width: 1, height: 34)
                }
            }
        }
        .clipShape(Capsule())
        .overlay { Capsule().strokeBorder(colors.outline, lineWidth: 1) }
    }
}

struct MD3Badge: View {
    let count: Int
    var emphasized: Bool = false
    let colors: MD3ColorScheme

    var body: some View {
        if count > 0 {
            Text(count > 999 ? "999+" : "\(count)")
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(emphasized ? colors.onError : colors.onSecondaryContainer)
                .padding(.horizontal, count >= 10 ? 6 : 0)
                .frame(minWidth: 18, minHeight: 18)
                .background(emphasized ? colors.error : colors.secondaryContainer, in: Capsule())
        }
    }
}

// MARK: - M3 Search Bar & Outlined Text Field

struct MD3SearchBar: View {
    let placeholder: String
    @Binding var text: String
    var trailingHint: String? = nil
    let colors: MD3ColorScheme
    var onSubmit: (() -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isFocused ? colors.primary : colors.onSurfaceVariant)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(MD3Type.bodyMedium)
                .foregroundStyle(colors.onSurface)
                .focused($isFocused)
                .onSubmit { onSubmit?() }

            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            } else if let trailingHint {
                Text(trailingHint)
                    .font(MD3Type.labelSmall.monospaced())
                    .foregroundStyle(colors.onSurfaceVariant.opacity(0.85))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(colors.surfaceContainerLowest.opacity(0.75), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(colors.surfaceContainerHigh, in: Capsule())
        .overlay {
            if isFocused {
                Capsule().strokeBorder(colors.primary.opacity(0.85), lineWidth: 1.5)
            }
        }
        .animation(MD3Motion.fastEffects, value: isFocused)
        .animation(MD3Motion.fastEffects, value: text.isEmpty)
    }
}

struct MD3OutlinedTextField: View {
    let label: String
    @Binding var text: String
    let colors: MD3ColorScheme

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(MD3Type.labelSmall)
                .foregroundStyle(isFocused ? colors.primary : colors.onSurfaceVariant)

            TextField(label, text: $text)
                .textFieldStyle(.plain)
                .font(MD3Type.bodyMedium)
                .foregroundStyle(colors.onSurface)
                .focused($isFocused)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(colors.surfaceContainerLowest, in: RoundedRectangle(cornerRadius: MD3Shape.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: MD3Shape.small, style: .continuous)
                        .strokeBorder(isFocused ? colors.primary : colors.outline.opacity(0.65), lineWidth: isFocused ? 2 : 1)
                }
        }
        .animation(MD3Motion.fastEffects, value: isFocused)
    }
}

// MARK: - M3 Expressive Progress & Loading Indicators

struct MD3LinearProgressIndicator: View {
    let progress: Double
    let isActive: Bool
    let colors: MD3ColorScheme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isActive)) { timeline in
            Canvas { context, size in
                let w = size.width
                let midY = size.height / 2
                let clamped = min(max(progress, isActive ? 0.06 : 0.0), 1.0)
                let activeEnd = w * clamped
                let gap: CGFloat = clamped > 0.01 && clamped < 0.99 ? 6 : 0
                let lineWidth: CGFloat = 3.5

                let trackStart = activeEnd + gap
                if trackStart < w - 4 {
                    var track = Path()
                    track.move(to: CGPoint(x: trackStart, y: midY))
                    track.addLine(to: CGPoint(x: w - 4, y: midY))
                    context.stroke(track, with: .color(colors.secondaryContainer), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                }

                if clamped < 0.995 {
                    let dotR: CGFloat = 2.0
                    context.fill(
                        Path(ellipseIn: CGRect(x: w - dotR * 2, y: midY - dotR, width: dotR * 2, height: dotR * 2)),
                        with: .color(colors.primary)
                    )
                }

                if activeEnd > 2 {
                    var active = Path()
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let amp: CGFloat = isActive ? 1.8 : 0.0
                    let steps = max(2, Int(activeEnd / 2.5))
                    for i in 0...steps {
                        let x = activeEnd * CGFloat(i) / CGFloat(steps)
                        let edgeTaper = min(1.0, min(x / 10.0, (activeEnd - x) / 10.0))
                        let y = midY + sin(x / 24.0 * .pi * 2 - t * 5.2) * amp * max(0, edgeTaper)
                        if i == 0 { active.move(to: CGPoint(x: x, y: y)) } else { active.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(active, with: .color(colors.primary), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(height: 10)
        .allowsHitTesting(false)
    }
}

struct MD3LoadingIndicator: View {
    let colors: MD3ColorScheme
    var size: CGFloat = 40
    var contained: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, canvasSize in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let radius = min(canvasSize.width, canvasSize.height) / 2

                if contained {
                    context.fill(
                        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(colors.primaryContainer)
                    )
                }

                let morph = 0.5 + 0.5 * sin(t * 2.2)
                let baseR = radius * (contained ? 0.52 : 0.78)
                let angleOffset = t * 1.65
                var path = Path()
                for i in 0...72 {
                    let theta = Double(i) / 72.0 * .pi * 2
                    let r = baseR * ((1.0 + 0.16 * cos(4 * theta)) * (1 - morph) + (1.0 + 0.12 * cos(6 * theta)) * morph)
                    let pt = CGPoint(x: center.x + CGFloat(cos(theta + angleOffset) * r), y: center.y + CGFloat(sin(theta + angleOffset) * r))
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                path.closeSubpath()
                context.fill(path, with: .color(contained ? colors.onPrimaryContainer : colors.primary))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - M3 Expressive Segmented Row, Cards, Floating Toolbar & Snackbar

struct MD3SegmentedRow<Content: View>: View {
    let index: Int
    let total: Int
    var isSelected: Bool = false
    var useLowestSurface: Bool = false
    let colors: MD3ColorScheme
    @ViewBuilder let content: () -> Content

    @State private var isHovered = false

    var body: some View {
        let shape = MD3Shape.segmentedListShape(index: index, count: total, isSelected: isSelected)
        let baseFill = useLowestSurface
            ? colors.surfaceContainerLowest.opacity(colors.isDark ? 0.72 : 0.84)
            : colors.surfaceContainerLow.opacity(colors.isDark ? 0.68 : 0.78)
        let rowBg = isSelected
            ? colors.secondaryContainer.opacity(colors.isDark ? 0.44 : 0.55)
            : baseFill

        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(rowBg, in: shape)
            .overlay {
                shape.strokeBorder(
                    colors.isDark ? Color.white.opacity(0.06) : Color.white.opacity(0.55),
                    lineWidth: 0.6
                )
                .allowsHitTesting(false)
            }
            .overlay {
                shape.fill(colors.onSurface.opacity(isHovered ? MD3StateOpacity.hover : 0))
                    .allowsHitTesting(false)
            }
            .onHover { h in withAnimation(MD3Motion.fastEffects) { isHovered = h } }
            .animation(MD3Motion.expressiveFastSpatial, value: isSelected)
    }
}

struct MD3FloatingToolbar<Content: View>: View {
    let colors: MD3ColorScheme
    var maxWidth: CGFloat = 560
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: maxWidth)
            .background {
                MD3FrostedSurface(
                    shape: Capsule(),
                    tint: colors.surfaceContainerHigh,
                    tintOpacity: colors.isDark ? 0.50 : 0.56,
                    material: .hudWindow,
                    blendingMode: .withinWindow,
                    borderColor: colors.isDark ? Color.white.opacity(0.14) : colors.outlineVariant.opacity(0.7)
                )
            }
            .shadow(color: colors.shadow, radius: 20, y: 8)
            .transition(.move(edge: .bottom).combined(with: .scale(scale: 0.94)).combined(with: .opacity))
    }
}

enum MD3CardVariant {
    case filled
    case outlined
}

struct MD3CardModifier: ViewModifier {
    let variant: MD3CardVariant
    let colors: MD3ColorScheme
    var cornerRadius: CGFloat = MD3Shape.large
    var interactive: Bool = false

    @State private var isHovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill = variant == .filled
            ? colors.surfaceContainer.opacity(colors.isDark ? 0.62 : 0.72)
            : colors.surfaceContainerLowest.opacity(colors.isDark ? 0.65 : 0.80)

        content
            .background {
                MD3FrostedSurface(
                    shape: shape,
                    tint: fill,
                    tintOpacity: 1.0,
                    material: .hudWindow,
                    blendingMode: .withinWindow,
                    borderColor: variant == .outlined
                        ? colors.outlineVariant.opacity(0.75)
                        : (colors.isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.65))
                )
            }
            .overlay {
                if interactive {
                    shape.fill(colors.onSurface.opacity(isHovered ? MD3StateOpacity.hover : 0))
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .onHover { h in
                guard interactive else { return }
                withAnimation(MD3Motion.fastEffects) { isHovered = h }
            }
    }
}

extension View {
    func md3Card(
        _ variant: MD3CardVariant,
        colors: MD3ColorScheme,
        cornerRadius: CGFloat = MD3Shape.large,
        interactive: Bool = false
    ) -> some View {
        modifier(MD3CardModifier(variant: variant, colors: colors, cornerRadius: cornerRadius, interactive: interactive))
    }
}

struct MD3Snackbar: View {
    let message: String
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil
    let colors: MD3ColorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MD3Shape.small, style: .continuous)
        HStack(spacing: 12) {
            Text(message)
                .font(MD3Type.bodyMedium)
                .foregroundStyle(colors.inverseOnSurface)
                .lineLimit(2)

            Spacer(minLength: 4)

            if let actionLabel, let action {
                Button(actionLabel, action: action)
                    .font(MD3Type.labelLarge)
                    .foregroundStyle(colors.inversePrimary)
                    .buttonStyle(.plain)
            }

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(colors.inverseOnSurface.opacity(0.8))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(minHeight: 46)
        .background {
            MD3FrostedSurface(
                shape: shape,
                tint: colors.inverseSurface,
                tintOpacity: 0.88,
                material: .hudWindow,
                blendingMode: .withinWindow
            )
        }
        .shadow(color: colors.shadow, radius: 12, y: 4)
    }
}
