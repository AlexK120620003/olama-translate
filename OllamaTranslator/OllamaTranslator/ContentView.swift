//
//  ContentView.swift
//  OllamaTranslator
//

import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TitleBar()
                TabBar()
                Divider().opacity(0.4)

                Group {
                    switch state.selectedTab {
                    case .translate: TranslatorView()
                    case .chat:      ChatView()
                    case .editor:    EditorView()
                    case .settings:  SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 880, minHeight: 560)
        .onAppear {
            Task { await TranslationEngine.shared.refreshHealth() }
        }
    }
}

private struct TitleBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            // Center: app identity
            HStack(spacing: 8) {
                AppIconBadge(size: 17, corner: 5)
                Text("Olama Translate")
                    .font(.system(size: 13, weight: .semibold))
            }

            // Trailing: theme toggle
            HStack {
                Spacer()
                ThemeToggle()
                    .padding(.trailing, 12)
            }
        }
        .frame(height: 44)
        .padding(.leading, 80) // leave room for traffic lights
        .background(
            (scheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.03))
        )
    }
}

struct AppIconBadge: View {
    var size: CGFloat = 28
    var corner: CGFloat = 8

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 58/255, green: 155/255, blue: 1.0),
                                              Color(red: 10/255, green: 111/255, blue: 224/255)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("文")
                .font(.system(size: size * 0.55, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.olamaAccent.opacity(0.35), radius: 4, x: 0, y: 2)
    }
}

private struct ThemeToggle: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Menu {
            ForEach(ThemeMode.allCases, id: \.self) { mode in
                Button {
                    state.theme = mode
                    state.persist()
                } label: {
                    Label(mode.label, systemImage: state.theme == mode ? "checkmark" : "")
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: scheme == .dark ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 11))
                Text(state.theme.label)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(scheme == .dark ? Color(white: 0.95) : Color(white: 0.15))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

private struct TabBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                TabPill(tab: tab, isActive: state.selectedTab == tab) {
                    state.selectedTab = tab
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(scheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.03))
    }
}

#Preview {
    ContentView()
        .environment(AppState.shared)
        .frame(width: 940, height: 600)
}
