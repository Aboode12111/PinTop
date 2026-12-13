import AppKit
import SwiftUI

struct PinnedPage: View {
    @EnvironmentObject var manager: PinManager
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var nav: SettingsNavigation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if manager.items.isEmpty {
                emptyState
            } else {
                HStack {
                    SectionLabel(manager.items.count == 1 ? "1 window on top" : "\(manager.items.count) windows on top")
                    Spacer()
                    Button {
                        manager.toggleVisibility()
                    } label: {
                        Label(manager.allHidden ? "Show All" : "Hide All",
                              systemImage: manager.allHidden ? "eye" : "eye.slash")
                    }
                    Button(role: .destructive) {
                        withAnimation(.spring(response: 0.3)) { manager.unpinAll() }
                    } label: {
                        Label("Unpin All", systemImage: "pin.slash")
                    }
                }
                Card {
                    ForEach(Array(manager.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { RowDivider() }
                        PinnedRow(item: item)
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                    removal: .opacity.combined(with: .scale(scale: 0.96))))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: manager.items)

                HStack {
                    Spacer()
                    Button {
                        nav.showPicker = true
                    } label: {
                        Label("Pin Another Window…", systemImage: "plus")
                    }
                    .buttonStyle(BrandButtonStyle())
                }
                .padding(.top, 4)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Theme.orange.opacity(0.18), Theme.pink.opacity(0.14)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 110, height: 110)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .frame(width: 62, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
                    .offset(x: -10, y: 8)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .frame(width: 62, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.brand, lineWidth: 2))
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                    .offset(x: 10, y: -6)
                Image(systemName: "pin.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.brand)
                    .rotationEffect(.degrees(35))
                    .offset(x: 34, y: -30)
            }
            VStack(spacing: 5) {
                Text("Nothing pinned yet")
                    .font(.system(size: 16, weight: .semibold))
                if let s = settings.shortcut(for: .togglePin) {
                    HStack(spacing: 6) {
                        Text("Click any window and press")
                        KeycapRow(keys: s.keycaps, size: 10.5)
                        Text("or pick one here.")
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                } else {
                    Text("Pick a window to keep it on top.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }
            Button {
                nav.showPicker = true
            } label: {
                Label("Choose a Window…", systemImage: "macwindow.on.rectangle")
            }
            .buttonStyle(BrandButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .foregroundStyle(Theme.cardStroke))
    }
}

struct PinnedRow: View {
    let item: PinnedItem
    @EnvironmentObject var manager: PinManager
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let icon = item.icon {
                    Image(nsImage: icon).resizable().frame(width: 36, height: 36)
                } else {
                    IconTile(symbol: "macwindow", color: .gray, size: 36)
                }
                Circle()
                    .fill(Theme.brand)
                    .frame(width: 15, height: 15)
                    .overlay(Image(systemName: "pin.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(.white))
                    .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                    .offset(x: 3, y: 3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.appName)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 10)
            HStack(spacing: 6) {
                Button {
                    manager.focus(windowID: item.id)
                } label: {
                    Label("Show", systemImage: "macwindow")
                }
                .help("Bring this window to the front")
                Button {
                    withAnimation(.spring(response: 0.3)) { manager.unpin(windowID: item.id) }
                } label: {
                    Label("Unpin", systemImage: "pin.slash")
                }
                .help("Stop keeping this window on top")
            }
            .controlSize(.small)
            .opacity(hovering ? 1 : 0.75)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(hovering ? 0.03 : 0))
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}
