import SwiftUI

/// 08 · Settings · Lists and swipes · Starred senders: the switch, and the senders whose new mail
/// gets a star. Swiped away, one is taken off the list, with Undo; its stars stay. With
/// Starred first off, it says so and can turn it on.
struct StarredSendersView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(InboxType.key) private var inboxType = InboxType.standard

    var body: some View {
        let senders = app.starredSenders
        List {
            Section {
                Toggle(isOn: app.preference(\.starredSendersOn)) {
                    Text("Starred senders")
                        .nimbraText(.body)
                        .foregroundStyle(Color.textPrimary)
                }
                .tint(Color.accent)
                .padding(.vertical, 5)
                .listRowBackground(Color.surfaceHover)
            } footer: {
                footnote("New mail from these people gets a star.")
            }

            if app.preferences.starredSendersOn && inboxType != .starredFirst {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Starred first is off")
                            .nimbraText(.body)
                            .foregroundStyle(Color.textPrimary)
                        Text("Turn it on to see their mail in its own section at the top of the inbox.")
                            .nimbraText(.footnote)
                            .foregroundStyle(Color.textTertiary)
                    }
                    .padding(.vertical, 5)
                    .listRowBackground(Color.surfaceHover)
                    Button("Turn on") { inboxType = .starredFirst }
                        .nimbraText(.body)
                        .foregroundStyle(Color.accent)
                        .listRowBackground(Color.surfaceHover)
                }
                .listRowSeparatorTint(Color.borderSubtle)
            }

            Section {
                if senders.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No one yet")
                            .nimbraText(.body)
                            .foregroundStyle(Color.textSecondary)
                        Text("To add someone, touch and hold one of their emails and star its sender.")
                            .nimbraText(.footnote)
                            .foregroundStyle(Color.textTertiary)
                    }
                    .padding(.vertical, 5)
                    .listRowBackground(Color.surfaceHover)
                } else {
                    ForEach(senders, id: \.address) { sender in
                        HStack(spacing: 12) {
                            Icon(.user)
                                .foregroundStyle(Color.accent)
                                .accessibilityHidden(true)
                            Text(verbatim: sender.address)
                                .nimbraText(.body)
                                .foregroundStyle(Color.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .padding(.vertical, 5)
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                Task { await app.removeStarredSender(sender.address) }
                            }
                        }
                    }
                    .listRowBackground(Color.surfaceHover)
                    // The kit's rows have their hairline across the whole card.
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
            }
            .listRowSeparatorTint(Color.borderSubtle)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .contentMargins(.top, 4, for: .scrollContent)
        .listSectionSpacing(16)
        .background(Color.surfaceRaised)
        .navigationTitle(Text("Starred senders"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Starred senders")
                    .nimbraText(.headline)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .task { await app.loadPreferences() }
    }

    private func footnote(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .nimbraText(.footnote)
            .foregroundStyle(Color.textTertiary)
            .padding(.top, 6)
    }
}

#Preview {
    NavigationStack { StarredSendersView() }
        .environment(AppModel.sample())
}
