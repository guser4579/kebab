import SwiftUI

struct SearchResolvedView: View {
    let target: PreparedSearchTarget
    @ObservedObject var corpus: SearchCorpusStore
    let feed: FeedViewModel
    var randomControl: ArchiveRandomControl?
    @Environment(\.dismiss) private var dismiss
    @State private var withdrawn = false

    var body: some View {
        Group {
            if !withdrawn, corpus.canPresent(entryID: target.entry.id, rootID: target.root.id) {
                if target.entry.parent_id != nil {
                    CommentDetailView(comment: target.entry, rootId: target.root.id, feedViewModel: feed,
                                      snapshot: target.thread, randomControl: randomControl)
                        .environment(\.focusedActivityReplyID, target.entry.id)
                } else {
                    EntryDetailView(entry: target.entry, feedViewModel: feed,
                                    snapshot: target.thread, randomControl: randomControl)
                }
            } else {
                VStack(spacing: 0) {
                    DetailHeaderBar(title: "Entry", onBack: { dismiss() }, randomControl: randomControl)
                    Text("Entry unavailable").font(Style.Typography.body())
                        .foregroundStyle(Style.Color.secondary)
                        .padding(Style.Spacing.x4)
                    Spacer()
                }
                .background(Style.Color.background.ignoresSafeArea())
                .ignoresSafeArea(edges: .top)
                .navigationBarBackButtonHidden(true)
                .enablesSwipeBack()
            }
        }
        .onReceive(corpus.withdrawn) { ids in
            if ids.contains(target.root.id) || ids.contains(target.entry.id) { withdrawn = true }
        }
        .environment(\.onActivitySourceRevoked) { id in
            _ = corpus.invalidateSharedThread(id)
            withdrawn = true
        }
    }
}

struct SearchRandomView: View {
    let workspace: SearchWorkspace
    let feed: FeedViewModel
    @ObservedObject var corpus: SearchCorpusStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var target: PreparedSearchTarget?
    @State private var isPreparing = false
    @State private var message: String?
    @State private var operation: Task<Void, Never>?
    @State private var lastRootID: UUID?
    @State private var showsRetry = false

    private var control: ArchiveRandomControl {
        ArchiveRandomControl(isPreparing: isPreparing,
                             canAdvance: workspace.randomChoices.contains { $0.id != lastRootID },
                             advance: next)
    }

    var body: some View {
        Group {
            if let target {
                SearchResolvedView(target: target, corpus: corpus, feed: feed, randomControl: control)
                    .id(target.entry.id)
                    .transition(reduceMotion ? .identity : .opacity)
            } else {
                VStack(spacing: 0) {
                    DetailHeaderBar(title: "Random", onBack: { dismiss() }, randomControl: control)
                    if isPreparing || (!corpus.hasCurrentSnapshot && !corpus.refreshFailed && message == nil) {
                        SearchLoadingRows()
                    } else {
                        Text(message ?? (corpus.refreshFailed ? "Can’t check for entries. Try again when connected." : "No entries to revisit yet."))
                            .font(Style.Typography.body())
                            .foregroundStyle(Style.Color.secondary)
                            .padding(Style.Spacing.x4)
                        if corpus.refreshFailed || message != nil {
                            Button("Retry") { Task { await corpus.refreshIfNeeded(); next() } }
                                .font(Style.Typography.body())
                                .frame(minHeight: 44)
                        }
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Style.Color.background.ignoresSafeArea())
                .ignoresSafeArea(edges: .top)
                .navigationBarBackButtonHidden(true)
                .enablesSwipeBack()
            }
        }
        .alert("Couldn’t load another entry", isPresented: $showsRetry) {
            Button("Try again", action: next)
            Button("Cancel", role: .cancel) {}
        }
        .task {
            if workspace.randomChoices.isEmpty { await corpus.refreshIfNeeded() }
            if target == nil { next() }
        }
        .onChange(of: corpus.revision) { _, _ in
            if target == nil, !workspace.randomChoices.isEmpty { next() }
        }
        .onReceive(corpus.withdrawn) { ids in
            if let target, ids.contains(target.root.id) || ids.contains(target.entry.id) {
                self.target = nil
                message = "Entry unavailable"
            }
        }
        .onDisappear { operation?.cancel(); isPreparing = false }
    }

    private func next() {
        guard !isPreparing else { return }
        isPreparing = true
        message = nil
        operation = Task {
            defer { isPreparing = false }
            do {
                let fresh = try await workspace.nextRandom(after: lastRootID, feed: feed)
                guard !Task.isCancelled else { return }
                guard let fresh else { return }
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                lastRootID = fresh.root.id
                withAnimation(Style.Animation.feedback(reduceMotion: reduceMotion)) { target = fresh }
            } catch {
                if !Task.isCancelled {
                    if target == nil { message = "Couldn’t load another entry." }
                    else { showsRetry = true }
                }
            }
        }
    }
}
