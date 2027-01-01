import SwiftUI

/// 08 · Settings · Lists and swipes · Starred senders: the switch, and the senders whose new mail
/// gets a star. Swiped away, one is taken off the list, with Undo; its stars stay. With
/// Starred first off, it says so and can turn it on.
struct StarredSendersView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(InboxType.key) private var inboxType = InboxType.standard
    /// The row swiped open, by address.
    @State private var openRow: String?

    var body: some View {
        let senders = app.starredSenders
        SettingsScreen(title: Text("Starred senders")) {
            GroupCard {
                SettingsToggleRow(title: Text("Auto-star selected senders"), divider: false, isOn: app.preference(\.starredSendersOn))
            }
            GroupFootnote("New mail from the people you pick gets a star.")

            if app.preferences.starredSendersOn && inboxType != .starredFirst {
                GroupCard {
                    note(
                        Text("Starred first is off"), color: .textPrimary,
                        Text("Turn it on to see their mail in its own section at the top of the inbox.")
                    )
                    Button {
                        inboxType = .starredFirst
                    } label: {
                        ListRow(Text("Turn on"), titleColor: .accent)
                    }
                    .buttonStyle(.plain)
                }
                Spacer().frame(height: 8)
            }

            GroupCard {
                if senders.isEmpty {
                    note(
                        Text("No one yet"), color: .textSecondary,
                        Text("To add someone, touch and hold one of their emails and star its sender.")
                    )
                } else {
                    ForEach(Array(senders.enumerated()), id: \.element.address) { index, sender in
                        ListRow(Text(verbatim: sender.address), icon: .user, divider: index > 0)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            // Opaque over the button as it slides: the card's own fill on the sheet's.
                            .background(Color.surfaceHover)
                            .background(Color.surfaceRaised)
                            .swipeRow(
                                id: sender.address,
                                openRow: $openRow,
                                trailing: [
                                    SwipeAction(id: "remove", icon: .trash, title: "Remove", role: .destructive) {
                                        Task { await app.removeStarredSender(sender.address) }
                                    },
                                ],
                                fullSwipeTrailing: true
                            )
                    }
                }
            }
        }
        .task { await app.loadPreferences() }
    }

    /// A card's two lines: what is so, and what to do about it.
    private func note(_ title: Text, color: Color, _ detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .nimbraText(.body)
                .foregroundStyle(color)
            detail
                .nimbraText(.footnote)
                .foregroundStyle(Color.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}

#Preview {
    NavigationStack { StarredSendersView() }
        .environment(AppModel.sample())
}
