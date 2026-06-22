//
//  DesignSystem.swift
//  OllamaTranslator
//
//  Shared colors, materials and small reusable UI bits.
//

import SwiftUI

extension Color {
    /// Constant accent blue – the same in light & dark, matching the prototype.
    static let olamaAccent = Color(red: 10/255,  green: 132/255, blue: 255/255)   // #0A84FF
    static let olamaAccentDim = Color(red: 74/255, green: 163/255, blue: 255/255) // #4AA3FF
}

/// Background that uses NSVisualEffectView for native macOS vibrancy.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = state
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

/// A glossy glass card with rounded corners and a hairline stroke.
struct GlassCard<Content: View>: View {
    var corner: CGFloat = 14
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(scheme == .dark
                          ? Color.white.opacity(0.08)
                          : Color.black.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(scheme == .dark
                                  ? Color.white.opacity(0.14)
                                  : Color.black.opacity(0.10), lineWidth: 0.5)
            )
    }
}

/// Subtle secondary button used throughout the app.
struct ChipButtonStyle: ButtonStyle {
    var prominent: Bool = false
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(background(pressed: configuration.isPressed))
            .foregroundStyle(prominent ? Color.white : (scheme == .dark ? Color(white: 0.96) : Color(white: 0.1)))
            .clipShape(Capsule())
            .contentShape(Capsule())
    }

    @ViewBuilder
    private func background(pressed: Bool) -> some View {
        if prominent {
            Capsule().fill(Color.olamaAccent.opacity(pressed ? 0.85 : 1))
        } else {
            Capsule().fill((scheme == .dark
                            ? Color.white.opacity(0.10)
                            : Color.black.opacity(0.05))
                           .opacity(pressed ? 0.7 : 1))
                .overlay(
                    Capsule().strokeBorder(scheme == .dark
                                           ? Color.white.opacity(0.16)
                                           : Color.black.opacity(0.10), lineWidth: 0.5)
                )
        }
    }
}

/// Small square icon button (24×24) used in popup headers.
struct IconSquareButton: View {
    let systemImage: String
    var tint: Color = .primary
    var background: Color = .white.opacity(0.10)
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 24, height: 24)
                .background(background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }
}

/// "EN ⇄ RU" pill used in the popup header.
struct LanguagePill: View {
    let source: Language
    let target: Language
    let onSwap: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: onSwap) {
            HStack(spacing: 8) {
                Text(source.shortCode)
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.olamaAccent)
                Text(target.shortCode)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(scheme == .dark ? Color(white: 0.96) : Color(white: 0.1))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                Capsule().fill(scheme == .dark
                               ? Color.white.opacity(0.08)
                               : Color.black.opacity(0.05))
            )
            .overlay(
                Capsule().strokeBorder(scheme == .dark
                                       ? Color.white.opacity(0.16)
                                       : Color.black.opacity(0.10), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .help("Поменять языки местами")
    }
}

/// Section title (uppercase, tracked) — used in Settings.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }
}

/// Tab pill — vertical icon + label.
struct TabPill: View {
    let tab: AppTab
    let isActive: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .font(.system(size: 18, weight: .regular))
                Text(tab.title)
                    .font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .foregroundStyle(isActive ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isActive
                          ? Color.olamaAccent
                          : (isHovered ? Color.gray.opacity(0.15) : Color.clear))
            )
            // Make the ENTIRE padded rect hit-testable. Without this the
            // trackpad has to land exactly on the text/icon glyphs — feels
            // tough/unresponsive on light taps.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
