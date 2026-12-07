// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Forest tab drawn with Metal (NativeForest), when the build carries its data: `make
// mac-stage-native` fills the bundle's `NativeForest` folder. Mac only.
//
// Like `ForestHost`, the host outlives the view that shows it and `AppModel` owns it, so leaving
// the tab pauses the drive rather than ending it. It speaks to the app in the same `ForestEvent`s.

#if os(macOS)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    @MainActor
    @Observable
    final class NativeForestHost {
        /// The book card on screen.
        struct Card: Equatable {
            let book: ForestTree.Book
            /// Whole meters to the trunk, or nil when the book can be pressed from here.
            let away: Int?
        }

        private(set) var drive: ForestDrive?
        private(set) var card: Card?
        /// The forest could not be built; the tab shows the web forest instead.
        private(set) var failed = false
        /// What the reader has done here, saved on every change.
        private(set) var progress: ForestProgress {
            didSet { if progress != oldValue { save() } }
        }

        @ObservationIgnored let catalog: ForestCatalog
        @ObservationIgnored var onEvent: (ForestEvent) -> Void = { _ in }
        /// Opens a book in the app's reader.
        @ObservationIgnored var onRead: (ForestTree.Book) -> Void = { _ in }
        /// Told when the forest fails to build, with the tree it was asked to open beside.
        @ObservationIgnored var onFailure: (String?) -> Void = { _ in }

        @ObservationIgnored private let root: URL
        @ObservationIgnored private let trees: [ForestTree]
        @ObservationIgnored private var groves: ForestGroves
        @ObservationIgnored private let file: ForestProgressFile?
        @ObservationIgnored private let readWeb: () async -> [String: String]
        @ObservationIgnored private var nearby = ForestNearby()
        @ObservationIgnored private var at = SIMD2<Float>.zero
        @ObservationIgnored private var loading = false
        /// The tree to open beside once the forest is built.
        @ObservationIgnored private var requestedTree: String?

        /// :param root: A forest3d export; nil, or a folder without trees, gives no host.
        /// :param file: Where the reader's progress is kept.
        /// :param readWeb: Reads the web forest's saved entries.
        init?(
            root: URL? = Bundle.main.url(forResource: "NativeForest", withExtension: nil),
            file: ForestProgressFile? = .standard(),
            readWeb: @escaping () async -> [String: String] = { await WebForestSave.read() }
        ) {
            guard let manifest = root?.appendingPathComponent("manifest.json"), let root,
                let trees = try? ForestTree.read(manifest: manifest), !trees.isEmpty,
                let groves = try? ForestGroves(manifest: manifest)
            else { return nil }
            self.root = root
            self.trees = trees
            self.groves = groves
            self.file = file
            self.readWeb = readWeb
            progress = file?.load() ?? ForestProgress()
            catalog = ForestCatalog(
                entries: trees.map { .init(slug: $0.book.slug, genre: $0.book.genre, book: $0.book.book) })
        }

        /// Builds the forest, the first time the tab is shown.
        func load() async {
            guard !loading else { return }
            loading = true
            Task { await importWeb() }
            let start = Date()
            do {
                let drive = try await ForestDrive.load(dir: root)
                ForestHost.log(String(format: "native forest built in %.1f s", Date().timeIntervalSince(start)))
                drive.onPose = { [weak self] x, z, speed in self?.moved(x, z, speed) }
                drive.onKey = { [weak self] code in self?.key(code) }
                drive.onRide = { [weak self] ride in self?.rode(ride) }
                self.drive = drive
                resumeLap()
                if let requestedTree { show(tree: requestedTree) }
                onEvent(.ready)
            } catch {
                ForestHost.log("native forest: \(error)")
                failed = true
                onFailure(requestedTree)
            }
        }

        /// Puts the cart beside one tree with its card up, now or once the forest is built.
        ///
        /// :param slug: A catalog slug.
        func show(tree slug: String) {
            guard let drive else {
                requestedTree = slug
                return
            }
            guard let tree = tree(slug) else { return }
            let pose = tree.approach(fromX: drive.home.x, fromZ: drive.home.z)
            nearby.pin(slug)
            drive.jump(x: pose.x, z: pose.z, yaw: pose.yaw)
            at = SIMD2(pose.x, pose.z)
            refresh()
        }

        /// Stops the tour's voice: the app's reader is about to speak.
        func quiet() { drive?.guide.hush() }

        /// Presses a book; its card comes up to say so if it was not up.
        func press(_ slug: String) {
            if nearby.shown != slug {
                nearby.pin(slug)
                refresh()
            }
            if progress.press(slug, night: drive?.isNight == true) { onEvent(.pressed(slug: slug)) }
        }

        /// Opens a book in the app's reader.
        func read(_ book: ForestTree.Book) {
            progress.read(book.slug, night: drive?.isNight == true)
            onRead(book)
        }

        func ask() { if let card { onEvent(.ask(slug: card.book.slug)) } }

        func dismiss() {
            nearby.dismiss()
            refresh()
        }

        private func tree(_ slug: String) -> ForestTree? { trees.first { $0.book.slug == slug } }

        private func key(_ code: UInt16) {
            switch code {
            case 14: if let slug = nearby.inRange { press(slug) }  // E
            case 15: if let tree = nearby.readable.flatMap(tree) { read(tree.book) }  // R
            case 53: dismiss()  // Esc
            default: break
            }
        }

        private func moved(_ x: Float, _ z: Float, _ speed: Float) {
            at = SIMD2(x, z)
            if let genre = groves.arrival(x, z) { progress.enter(grove: genre) }
            let nearest = trees.min { $0.distance(x, z) < $1.distance(x, z) }
            let distance = nearest?.distance(x, z) ?? .infinity
            nearby.update(
                nearest: distance < 16 ? nearest?.book.slug : nil, distance: distance, speed: speed,
                pinnedDistance: nearby.pinned.flatMap(tree)?.distance(x, z) ?? .infinity)
            refresh()
        }

        private func rode(_ ride: ForestDrive.Ride) {
            switch ride {
            case .setOff: progress.startRide()
            case .stop(let grove): progress.stop(at: grove)
            case .home: if let drive { progress.finishLap(groves: drive.circuit, season: drive.season) }
            }
        }

        private func resumeLap() { if !progress.ring.lapDone { drive?.resumeLap(progress.ring.stops) } }

        /// Takes over what the reader did in the web forest since the last time: before this
        /// version, or where the native forest would not build.
        private func importWeb() async {
            guard let file else { return }
            let entries = await readWeb()
            guard let web = file.news(in: entries, key: WebForestSave.progressKey) else { return }
            var merged = progress
            merged.merge(web)
            do {
                // Saved first, so a failure here is tried again next time.
                try file.save(merged)
                try file.keep(web: entries)
            } catch { ForestHost.log("web progress not kept: \(error)") }
            progress = merged
            if drive?.touring != true { resumeLap() }
            ForestHost.log("web progress taken over: \(web.library.count) books")
        }

        private func save() {
            do { try file?.save(progress) } catch { ForestHost.log("progress not saved: \(error)") }
        }

        /// Brings the card up to date, touching it only on a change so the view is not redrawn
        /// with every pose.
        private func refresh() {
            let next = nearby.shown.flatMap(tree).map { tree in
                let d = tree.distance(at.x, at.y)
                return Card(book: tree.book, away: d < ForestNearby.readRange ? nil : Int(d.rounded(.up)))
            }
            guard next != card else { return }
            let opened = next?.book.slug != card?.book.slug
            card = next
            if opened, let next { onEvent(.tree(slug: next.book.slug)) }
        }
    }

    /// The forest, with the tour's card or a book's over it.
    struct NativeForestView: View {
        let host: NativeForestHost

        var body: some View {
            ZStack(alignment: .bottomLeading) {
                Color.black
                if let drive = host.drive {
                    MetalForest(view: drive.view)
                    ForestCards(host: host, guide: drive.guide)
                    ForestQualityPanel(model: drive.picture, folds: true)
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                } else {
                    ProgressView("Growing the forest")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .environment(\.colorScheme, .dark)
            .task { await host.load() }
        }
    }

    /// Places the host's long-lived Metal view; never creates or tears one down.
    private struct MetalForest: NSViewRepresentable {
        let view: ForestMetalView

        func makeNSView(context: Context) -> ForestMetalView { view }
        func updateNSView(_ nsView: ForestMetalView, context: Context) {}
    }

    private struct ForestCards: View {
        let host: NativeForestHost
        @ObservedObject var guide: TourGuide

        var body: some View {
            if guide.showing {
                TourOverlay(guide: guide).allowsHitTesting(false)
            } else if let card = host.card {
                BookCard(host: host, card: card).padding(16)
            }
        }
    }

    /// The book at the tree the cart stands by, as the game's card shows it (HUD.tsx).
    private struct BookCard: View {
        let host: NativeForestHost
        let card: NativeForestHost.Card

        private var byline: String {
            [card.book.author, card.book.yearLabel, "\(card.book.chunks.formatted()) chunks"]
                .compactMap { $0 }.joined(separator: " · ")
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(card.book.genreLabel.uppercased()).kpFont(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { host.dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
                Text(card.book.title).kpFont(.title2).fontDesign(.serif)
                Text(byline).kpFont(.callout).foregroundStyle(.secondary)
                Text(card.book.excerpt).kpFont(.body).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if host.progress.library.contains(card.book.slug) {
                        Label("In your press", systemImage: "checkmark")
                    } else {
                        Button(card.away.map { "Move closer · \($0) m" } ?? "Press the book · E") { host.press(card.book.slug) }
                            .buttonStyle(.borderedProminent)
                            .disabled(card.away != nil)
                    }
                    Button("Open the book · R", systemImage: "book") { host.read(card.book) }
                    Button("Ask about this book", systemImage: "text.bubble") { host.ask() }
                }
                .padding(.top, 6)
            }
            // The driving keys stay with the forest after a click here.
            .focusable(false)
            .padding(16)
            .frame(width: 500, alignment: .leading)
            .background(Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
        }
    }
#endif
