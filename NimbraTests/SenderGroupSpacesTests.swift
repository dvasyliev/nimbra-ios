import Foundation
import NimbraCore
import SwiftUI
import Testing
import UIKit
@testable import Nimbra

/// Groups when the Space shown, or its accounts, change: in All inboxes, and in the Inbox
/// of an account of the Space left.
@MainActor
struct SenderGroupSpacesTests {
    private static let shop = "news@shop.example.com"
    private static let ref = SenderGroupRef(key: .allInboxes, sender: shop)

    /// Three accounts in one Space, a second Space empty (or no Spaces), All inboxes shown: a shop wrote to
    /// each account, and once more earlier, which only its group's search finds.
    private func started(spaces: Bool = true) async -> (AppModel, FakeEngine) {
        let engine = FakeEngine(accounts: [Fixture.gmail, Fixture.imap, Fixture.microsoft])
        engine.state.withLock { state in
            state.allInboxes = [row("new", in: "g1", at: 60), row("new", in: "i1", at: 50), row("new", in: "o1", at: 40)]
            for account in ["g1", "i1", "o1"] {
                let own = row("new", in: account, at: 60)
                state.cached[ListingKey(account: account, mailbox: .inbox)] = [own]
                state.fresh[ListingKey(account: account, mailbox: .inbox)] = ThreadPage(threads: [own], nextPage: nil)
                state.senderPages["\(account) first"] = ThreadPage(threads: [row("old", in: account, at: 10)], nextPage: nil)
            }
            state.preferences.groupBySender = true
        }
        let app = Fixture.app(engine)
        await app.start()
        if spaces { await app.addSpace(name: "Work", icon: "briefcase", color: nil, moving: [], shows: false) }
        app.showsEveryAccount = true
        await listFromTheDevice(app, engine)
        return (app, engine)
    }

    /// All inboxes as the device keeps it, not heard from yet: there may be older mail.
    private func listFromTheDevice(_ app: AppModel, _ engine: FakeEngine) async {
        engine.fail("allInboxes", with: .Offline)
        await app.showAllInboxes()
        #expect(app.hasOlderMail(Self.ref))
    }

    private func row(_ id: String, in account: String, at seconds: Int64) -> NimbraCore.ThreadRow {
        var row = Fixture.row(id, at: seconds, from: Self.shop)
        row.accountId = account
        return row
    }

    /// The group opened and read to its end.
    private func open(_ app: AppModel) async {
        app.openSenderGroup(Self.ref)
        for _ in 0..<3 { await app.loadOlderMail(Self.ref) }
        #expect(members(app).count == 6)
    }

    private func members(_ app: AppModel) -> [Nimbra.MailThread] {
        app.members(of: Self.shop, in: .allInboxes, previous: [])
    }

    private func work(_ app: AppModel) -> String {
        app.spaces.first { $0.name == "Work" }?.id ?? ""
    }

    // MARK: All inboxes

    @Test(arguments: [true, false]) func anAccountMovedToAnotherSpaceLeavesTheGroupsOfAllInboxes(closed: Bool) async {
        let (app, _) = await started()
        await open(app)
        if closed { app.closeSenderGroup(in: .allInboxes) }
        await app.setAccountSpace("i1", to: work(app))
        #expect(app.spaceAccounts.map(\.id) == ["g1", "o1"])
        #expect(app.showsEveryAccount)
        await app.showAllInboxes()
        #expect(Set(members(app).map(\.id.account)) == ["g1", "o1"])
    }

    /// Asked about the conversations of accounts that are no longer all shown: asked no more.
    @Test func whatAGroupsMenuAskedGoesWithTheSpace() async {
        let (app, _) = await started()
        await open(app)
        app.closeSenderGroup(in: .allInboxes)
        app.askGroup(.done, Self.ref, members(app))
        app.groupNeedsAccess = app.groupAsk
        app.moveGroup(Self.ref, members(app))
        await app.setAccountSpace("i1", to: work(app))
        #expect(app.groupAsk == nil)
        #expect(app.groupNeedsAccess == nil)
        #expect(app.groupLabelling == nil)
    }

    /// Without Spaces too: nothing of a removed account stays in a group.
    @Test func aRemovedAccountLeavesTheGroupsOfAllInboxes() async {
        let (app, _) = await started(spaces: false)
        await open(app)
        app.closeSenderGroup(in: .allInboxes)
        app.showsEveryAccount = false
        await app.removeAccount("i1")
        #expect(app.groupSearches.values.allSatisfy { !$0.found.contains { $0.id.account == "i1" } })
    }

    // MARK: An account's Inbox

    /// A tapped notification shows another Space while the group is asked about.
    @Test func whatWasAskedInTheSpaceLeftDoesNotComeBackWithIt() async {
        let (app, _) = await started()
        await app.setAccountSpace("o1", to: work(app))
        let ref = SenderGroupRef(key: ListingKey(account: "g1", mailbox: .inbox), sender: Self.shop)
        app.askGroup(.done, ref, app.listings[ref.key]?.threads ?? [])
        await app.showSpace(of: "o1")
        #expect(app.groupAsk == nil)
    }

    @MainActor @Observable final class Pages {
        var path: [MailboxNavigation.MailboxPage] = []
        var reselections = 0
    }

    private struct Inbox: View {
        @Bindable var pages: Pages
        var body: some View {
            InboxView(path: $pages.path).environment(\.tabReselections, pages.reselections)
        }
    }

    private func shown(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        return window
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(900))
    }

    private func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    /// The Inbox of g1 on screen, a long list with a shop's group.
    private func inbox() async throws -> (AppModel, Pages, UIWindow, SenderGroupRef) {
        let engine = FakeEngine(accounts: [Fixture.gmail, Fixture.imap, Fixture.microsoft])
        let key = ListingKey(account: "g1", mailbox: .inbox)
        let rows = [row("s2", in: "g1", at: 1000), row("s1", in: "g1", at: 990)]
            + (0..<60).map { Fixture.row("t\($0)", at: 900 - Int64($0), from: "p\($0)@example.com") }
        engine.state.withLock { state in
            state.cached[key] = rows
            state.fresh[key] = ThreadPage(threads: rows, nextPage: nil)
            state.preferences.groupBySender = true
        }
        let app = Fixture.app(engine)
        await app.start()
        await app.addSpace(name: "Work", icon: "briefcase", color: nil, moving: ["o1"], shows: false)
        app.showsEveryAccount = false
        await app.showInbox()
        let pages = Pages()
        let window = try shown(Inbox(pages: pages).environment(app))
        try await settle()
        return (app, pages, window, SenderGroupRef(key: key, sender: Self.shop))
    }

    @Test func anOpenGroupIsLeftWithItsSpace() async throws {
        let (app, pages, window, ref) = try await inbox()
        defer { window.isHidden = true }
        pages.path = [.senderGroup(ref)]
        try await settle()
        #expect(app.openGroup == ref)
        await app.switchSpace(work(app))
        try await settle()
        #expect(app.inboxKey == ListingKey(account: "o1", mailbox: .inbox))
        #expect(pages.path.isEmpty)
    }

    /// Messages listed one by one, or no groups at all: back in the list, which has its rows.
    @Test(arguments: [\Preferences.conversations, \Preferences.groupBySender]) func anOpenGroupIsLeftWhenRowsChange(
        _ setting: WritableKeyPath<Preferences, Bool> & Sendable
    ) async throws {
        let (app, pages, window, ref) = try await inbox()
        defer { window.isHidden = true }
        pages.path = [.senderGroup(ref)]
        try await settle()
        #expect(app.openGroup == ref)
        await app.setPreference(setting, !app.preferences[keyPath: setting])
        try await settle()
        #expect(pages.path.isEmpty)
        #expect(app.openGroup == nil)
    }

    /// Beside the list (iPad) the first conversation is shown at once: never one of a group,
    /// whose row is not in the list.
    @Test(arguments: [true, false]) func nothingOfAGroupIsShownByItself(groups: Bool) async throws {
        let (app, _, narrow, _) = try await inbox()
        narrow.isHidden = true
        app.preferences.groupBySender = groups
        for id in ["s2", "t0"] { app.update(.init(account: "g1", thread: id)) { $0.isUnread = true } }
        let window = try shown(RegularSplitView(navigation: .constant(MailboxNavigation())).environment(app))
        window.frame = CGRect(x: 0, y: 0, width: 1100, height: 800)
        defer { window.isHidden = true }
        try await settle()
        let engine = try #require(app.host?.engine as? FakeEngine)
        // Shown, it is marked read.
        #expect(engine.calls.filter { $0.hasPrefix("apply ") } == [groups ? "apply t0 markRead" : "apply s2 markRead"])
    }

    @Test func theListKeepsItsPlaceUnderAGroupAndATapStillTakesItUp() async throws {
        let (_, pages, window, ref) = try await inbox()
        defer { window.isHidden = true }
        let list = try #require(scrollView(in: window))
        let top = list.contentOffset.y
        list.setContentOffset(CGPoint(x: 0, y: 900), animated: false)
        try await settle()
        pages.path = [.senderGroup(ref)]
        try await settle()
        // The open tab tapped: back in the list, where it was; tapped again: up.
        pages.reselections += 1
        try await settle()
        #expect(pages.path.isEmpty)
        #expect(abs(list.contentOffset.y - 900) < 1)
        pages.reselections += 1
        try await settle()
        #expect(abs(list.contentOffset.y - top) < 1)
    }
}
