// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Forest tab drawn with Metal (NativeForest), when the build carries its data: `make
// mac-stage-native` or `make ios-stage-native` fills the bundle's `NativeForest` folder. On a Mac
// and on an iPad with the memory for it.
//
// Like `ForestHost`, the host outlives the view that shows it and `AppModel` owns it, so leaving
// the tab pauses the drive rather than ending it. It speaks to the app in the same `ForestEvent`s.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI
    import UniformTypeIdentifiers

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
            didSet {
                guard progress != oldValue else { return }
                save()
                showWheel()
                if progress.library != oldValue.library { showLoad() }
            }
        }

        /// The start screen is up: as the forest opens, unless the app asks for a tree, and after `exit`.
        private(set) var starting = true {
            didSet {
                drive?.circling = starting
                // Not over a link's show.
                if oldValue, !starting, askedShow == nil { findPlace { [weak self] in self?.place = $0 } }
            }
        }
        /// Where the sky is seen from; nil for the time zone's. South of the equator the seasons
        /// turn round, unless the reader picked one.
        @ObservationIgnored var place: SkyPlace? {
            didSet {
                guard let place, let drive else { return }
                let opened = ForestSeason.on(Date(), south: (oldValue?.lat ?? 0) < 0)
                if drive.settings.now.season == opened { drive.settings.now.season = ForestSeason.on(Date(), south: place.lat < 0) }
                drive.place = place
            }
        }
        var books: Int { trees.count }
        /// The view is not the cart's: the forest from above, the Wheel, or the camera on its way between.
        private(set) var overhead = false
        /// The view is the Wayfarer's Wheel's, where its card shows.
        private(set) var atWheel = false
        /// On the way down to a tree; its card waits for the landing.
        private(set) var flying = false
        /// The plaque the cart stands by.
        private(set) var plaque: ForestPlaque?
        /// The plaque open to read; the cart waits.
        private(set) var reading: ForestPlaque? { didSet { hold() } }
        /// The book open to read; the cart waits.
        private(set) var open: (book: ForestTree.Book, page: BookPage)? { didSet { hold() } }
        enum Help { case keys, about }
        /// The list of keys or About is up; the cart waits.
        var help: Help? { didSet { hold() } }

        /// The saved moots, newest first.
        @ObservationIgnored let moots: [Moot.Entry]
        @ObservationIgnored private let mootFolder: MootFolder
        /// The reader's own.
        private(set) var yours: YourMoots
        /// The list of moots is up; the cart waits.
        private(set) var showsMoots = false { didSet { hold() } }
        /// The moot playing; the cart waits.
        private(set) var mootPlayer: MootPlayer? { didSet { hold() } }
        /// The moot the worker is holding; its player comes once it has started.
        private(set) var live: LiveMoot? { didSet { hold() } }
        /// The app's worker and its address, when one is set; live moots need it.
        @ObservationIgnored var worker: () -> (address: String, client: any MootWorker)? = { nil }
        /// Why the moot picked would not open.
        private(set) var mootProblem: String?

        /// The minimap; nil for an export from before it.
        @ObservationIgnored let map: ForestMap?
        /// The cart as the minimap shows it, changed only when that would look different.
        private(set) var pose = ForestMap.Stand(x: 0, z: 0, yaw: 0)

        /// What the three-dot button has opened, where the minimap stands.
        enum Panel { case menu, awards, settings, picture }
        var panel: Panel? {
            didSet {
                drive?.picture.open = panel == .picture
            }
        }
        /// Only the forest and two buttons show. The timeline turns it on, and after it, it is as it was.
        var clean = false
        @ObservationIgnored private var cleanBefore = false
        /// Clean view is on only for the visitor's landing.
        @ObservationIgnored private var cleanedForShot = false
        /// The visitor's landing has been watched to the end on this Mac, so the craft is found already down.
        private static let visitorSeen = "ForestVisitorSeen"

        /// Browse's tabs (HUD.tsx BrowsePanel).
        enum Browse { case groves, exhibits, books, press }
        /// Browse is up, at this tab; the cart waits.
        private(set) var browse: Browse? { didSet { hold() } }

        @ObservationIgnored let timeline: ForestTimeline
        /// The timeline's stop, while it is open.
        private(set) var stop: Int?
        /// The timeline moves on by itself.
        private(set) var playing = false
        @ObservationIgnored private var player: Task<Void, Never>?
        private var year: Int? { stop.map { timeline.stops[$0].year } }

        /// What the reader is searching the forest for.
        var query = "" { didSet { if query != oldValue { search() } } }
        /// The trees answering, nearest first from where the cart was when the query changed.
        private(set) var answers: [ForestTree] = []
        var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        /// A level just reached, until its card goes.
        private(set) var award: ForestTrack?
        /// A quest just done, until its line goes.
        private(set) var questDone: String?
        /// A delivery crate caught, or one clicked from too far away, until its line goes.
        private(set) var courier: String?
        /// A New Year's show just started, and where to watch it from, until the offer goes.
        private(set) var fireworksView: ForestMap.Stand?
        /// The reader is at the landing field after dark, and could watch the drone show.
        private(set) var offerDrones = false
        /// A show is on and started with the sounds off or silent mode on: offer them for it, until it is over.
        private(set) var offerSounds = false
        /// The quest whose hint was put away.
        private var hintHidden: String?

        @ObservationIgnored let awards: ForestAwards
        @ObservationIgnored let catalog: ForestCatalog
        @ObservationIgnored var onEvent: (ForestEvent) -> Void = { _ in }
        /// Makes a book's page.
        @ObservationIgnored var page: (ForestTree.Book) -> BookPage? = { _ in nil }
        /// The app's reading aloud. A book opened here goes on being read after its page closes.
        @ObservationIgnored var listening: BookReading?
        /// A moot cut the book off; it goes on once the moot closes.
        @ObservationIgnored private var cutOff = false
        /// Told the moot token set in the web forest's settings, when its progress is taken over.
        @ObservationIgnored var onWebToken: (String) -> Void = { _ in }
        /// Looks up where the reader is, for the sky; it may ask them.
        @ObservationIgnored var findPlace: (@escaping (SkyPlace) -> Void) -> Void = { _ in }
        /// Told when the forest fails to build, with the tree it was asked to open beside.
        @ObservationIgnored var onFailure: (String?) -> Void = { _ in }

        @ObservationIgnored private let root: URL
        @ObservationIgnored private let trees: [ForestTree]
        @ObservationIgnored private var groves: ForestGroves
        @ObservationIgnored private let file: ForestProgressFile?
        @ObservationIgnored private let readWeb: () async -> [String: String]
        @ObservationIgnored private var nearby = ForestNearby()
        @ObservationIgnored private let plaques: [ForestPlaque]
        /// As `nearby`, for the plaques, by title.
        @ObservationIgnored private var nearPlaque = ForestNearby()
        @ObservationIgnored private var at = SIMD2<Float>.zero
        @ObservationIgnored private var loading = false
        /// The tree to open beside once the forest is built.
        @ObservationIgnored private var requestedTree: String?
        /// The show one of the app's links asked for, while the forest is yet to be built.
        @ObservationIgnored private(set) var askedShow: ForestCommand?

        /// Whether this device can draw it: any Mac, where an Intel one fails later and shows the web
        /// forest, and an iPad with 8 GB, since the forest holds about 2. The Simulator has no MetalFX.
        static var fits: Bool {
            #if os(macOS)
                true
            #elseif targetEnvironment(simulator)
                false
            #else
                UIDevice.current.userInterfaceIdiom == .pad && ProcessInfo.processInfo.physicalMemory >= 7 << 30
            #endif
        }

        /// :param root: A forest3d export; nil, or a folder without trees, gives no host.
        /// :param file: Where the reader's progress is kept.
        /// :param readWeb: Reads the web forest's saved entries.
        init?(
            root: URL? = Bundle.main.url(forResource: "NativeForest", withExtension: nil),
            file: ForestProgressFile? = .standard(),
            readWeb: @escaping () async -> [String: String] = { await WebForestSave.read() }
        ) {
            guard Self.fits else { return nil }
            guard let manifest = root?.appendingPathComponent("manifest.json"), let root,
                let trees = try? ForestTree.read(manifest: manifest), !trees.isEmpty,
                let groves = try? ForestGroves(manifest: manifest),
                let plaques = try? ForestPlaque.read(manifest: manifest),
                let timeline = try? ForestTimeline(manifest: manifest)
            else { return nil }
            self.root = root
            self.trees = trees
            self.groves = groves
            self.plaques = plaques
            self.timeline = timeline
            map = try? ForestMap(manifest: manifest)
            mootFolder = MootFolder(url: root.appendingPathComponent("moots"))
            moots = mootFolder.list()
            awards = ForestAwards(trees: trees, groves: groves)
            self.file = file
            yours = YourMoots(url: file?.url.deletingLastPathComponent().appendingPathComponent("moots.json"))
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
                drive.onPose = { [weak self] x, z, yaw, speed in
                    self?.turned(x, z, yaw)
                    self?.moved(x, z, speed)
                }
                drive.onKey = { [weak self] code in self?.key(code) }
                drive.onHelp = { [weak self] in
                    guard let self, !mooting, browse == nil, open == nil else { return }
                    help = help == nil ? .keys : nil
                }
                drive.onHidden = { [weak self] in
                    guard let self else { return }
                    mootPlayer?.pause()
                    // Another tab has no way to stop the book; behind another window it goes on.
                    if self.drive?.view.window == nil, listening?.goesOn == true { listening?.pause() }
                }
                drive.bookVoice = { [weak self] in
                    if let moot = self?.mootPlayer, moot.playing, moot.aloud { return .speaking }
                    return switch self?.listening?.state {
                    case .playing: .speaking
                    case .paused: .paused
                    case .idle, nil: .none
                    }
                }
                drive.onTimelineOver = { [weak self] in self?.closeTimeline() }
                drive.onOverhead = { [weak self] up in self?.look(up) }
                drive.onClick = { [weak self] in self?.clicked(from: $0, along: $1) }
                drive.onRide = { [weak self] ride in self?.rode(ride) }
                drive.onShot = { [weak self] on in
                    guard let self else { return }
                    if on { cleanedForShot = !clean; clean = true } else if cleanedForShot { (cleanedForShot, clean) = (false, false) }
                }
                drive.onDronesOffer = { [weak self] in self?.offerDrones = $0 }
                drive.onLanded = { UserDefaults.standard.set(true, forKey: Self.visitorSeen) }
                var event = ForestStaging.on(Date())
                #if DEBUG
                    // Stages it now, landing and all, with `-ForestVisitor YES`.
                    if UserDefaults.standard.bool(forKey: "ForestVisitor") {
                        event = "visitor"
                        UserDefaults.standard.removeObject(forKey: Self.visitorSeen)
                    }
                    // And the airship's with `-ForestAirship YES`.
                    if UserDefaults.standard.bool(forKey: "ForestAirship") { event = "airship" }
                #endif
                if event == "visitor" { drive.stageVisitor(seen: UserDefaults.standard.bool(forKey: Self.visitorSeen)) }
                if event == "airship" { drive.stageAirship() }
                drive.onFireworks = { [weak self] full in self?.showFireworks(full: full) }
                drive.signYaw = map?.fireworksView?.yaw ?? 0
                self.drive = drive
                if let place { drive.place = place }
                drive.circling = starting
                drive.settings.now.season = ForestSeason.on(Date(), south: (place?.lat ?? 0) < 0)
                drive.onSeason = { [weak self] in self?.update { _ in } }
                resumeLap()
                update(quietly: true) { _ in }
                showWheel()
                showLoad()
                search()
                if let askedShow { play(askedShow) } else if let requestedTree { show(tree: requestedTree) }
                onEvent(.ready)
            } catch {
                ForestHost.log("native forest: \(error)")
                failed = true
                onFailure(requestedTree)
            }
        }

        /// Leaves the start screen for the cart.
        ///
        /// :param tour: Sets off on the guided tour.
        func start(tour: Bool) {
            guard starting, let drive else { return }
            starting = false
            if tour { drive.toggleTour() }
        }

        /// Back to the start screen, with everything over the forest closed. The cart waits where it is.
        func exit() {
            closeTimeline()
            closeMoots()
            open = nil
            listening?.stop()
            nearby.pin(nil)
            (query, panel, browse, reading, help, clean) = ("", nil, nil, nil, nil, false)
            starting = true
            refresh()
        }

        /// Puts the cart beside one tree with its card up, now or once the forest is built.
        ///
        /// :param slug: A catalog slug.
        func show(tree slug: String) {
            guard let drive else {
                requestedTree = slug
                starting = false
                return
            }
            guard let tree = tree(slug) else { return }
            go(to: tree, from: SIMD2(drive.home.x, drive.home.z))
            clean = false
        }

        /// A link to a show: straight to the landing field, with everything else closed, and the
        /// show, now or once the forest is built.
        ///
        /// :param show: `newyears` or `drones`.
        func play(_ show: ForestCommand) {
            askedShow = show
            guard let drive else { return }
            defer { askedShow = nil }
            guard let stand = map?.fireworksView else { return }
            listening?.stop()
            (query, panel, clean) = ("", nil, false)
            jump(to: stand)
            if show == .drones { watchDrones() } else { drive.askNewYear() }
            drive.takeKeys()
        }

        /// Puts the cart beside a tree the search found, on the side it comes from, and ends the search.
        func jump(to tree: ForestTree) {
            query = ""
            go(to: tree, from: at)
            drive?.takeKeys()
        }

        /// Down onto the Wayfarer's Wheel's table, from the Exhibits list (HUD.tsx visitWheel).
        func visitWheel() {
            guard let drive else { return }
            closeTimeline()
            closeMoots()
            (browse, open, reading) = (nil, nil, nil)
            nearby.pin(nil)
            drive.visitWheel()
            drive.takeKeys()
        }

        /// Puts the cart at a place on the minimap.
        func jump(to stand: ForestMap.Stand) {
            nearby.pin(nil)
            go(to: stand)
        }

        /// Plays the drone show, and offers its sounds if they are off.
        func watchDrones() {
            guard let drive, drive.startDrones() else { return }
            offerDrones = false
            offerShowSounds()
            say("Drive to leave the show")
            drive.takeKeys()
        }

        /// Offers a show's sounds to a reader who has them off.
        private func offerShowSounds() {
            guard let now = drive?.settings.now, now.sounds == 0 || now.silent else { return }
            offerSounds = true
            endOfferWithShow()
        }

        /// The full show opens at the fireworks' view, wherever the reader was. A short one offers a reader
        /// elsewhere the way there, for 12 seconds.
        private func showFireworks(full: Bool) {
            offerShowSounds()
            guard let stand = map?.fireworksView else { return }
            if full { return jump(to: stand) }
            guard hypotf(stand.x - pose.x, stand.z - pose.z) > 8 else { return }
            fireworksView = stand
            after(12) { $0.fireworksView = nil }
        }

        /// Takes the sounds offer down once the show is over.
        private func endOfferWithShow() {
            after(1) { host in
                guard host.offerSounds else { return }
                if host.drive?.showOn == true { host.endOfferWithShow() } else { host.offerSounds = false }
            }
        }

        /// Plays the sounds until the show is over; the settings stay as they are.
        func soundsForShow() {
            offerSounds = false
            drive?.soundsForShow = true
        }

        func watchFireworks() {
            guard let stand = fireworksView else { return }
            fireworksView = nil
            jump(to: stand)
            drive?.takeKeys()
        }

        /// Back to the redwood, as H does.
        func goHome() {
            drive?.goHome()
            drive?.takeKeys()
        }

        /// A grove's trees by title.
        ///
        /// :param query: Only those answering it, unless it is blank.
        func trees(in grove: ForestMap.Grove, answering query: String = "") -> [ForestTree] {
            let blank = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return (blank ? trees : ForestTree.search(trees, query, x: 0, z: 0)).filter { $0.book.genre == grove.genre }.sorted { $0.book.title.localizedStandardCompare($1.book.title) == .orderedAscending }
        }

        private func turned(_ x: Float, _ z: Float, _ yaw: Float) {
            if hypotf(x - pose.x, z - pose.z) > 0.5 || abs(yaw - pose.yaw) > 0.03 { pose = .init(x: x, z: z, yaw: yaw) }
        }

        private func go(to tree: ForestTree, from: SIMD2<Float>) {
            let pose = tree.approach(fromX: from.x, fromZ: from.y)
            nearby.pin(tree.book.slug)
            go(to: ForestMap.Stand(x: pose.x, z: pose.z, yaw: pose.yaw))
        }

        private func go(to pose: ForestMap.Stand) {
            guard let drive else { return }
            closeTimeline()
            closeMoots()
            (browse, open) = (nil, nil)
            (starting, reading, help, flying) = (false, nil, nil, overhead)
            drive.jump(x: pose.x, z: pose.z, yaw: pose.yaw)
            at = SIMD2(pose.x, pose.z)
            refresh()
        }

        var hasMoots: Bool { !moots.isEmpty || !yours.moots.isEmpty || worker() != nil }
        private var mooting: Bool { showsMoots || mootPlayer != nil || live != nil }
        /// Every book a moot can be held with, by title.
        var mootBooks: [ForestTree.Book] { trees.map(\.book).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }

        func openMoots() {
            guard hasMoots, !starting else { return }
            closeTimeline()
            (mootProblem, showsMoots) = (nil, true)
        }

        /// Plays a moot, which counts toward Moot-goer.
        func play(_ entry: Moot.Entry) {
            do {
                let moot = try yours.moots.first { $0.id == entry.id } ?? mootFolder.moot(entry.id)
                play(MootPlayer(moot), as: moot.id)
            } catch {
                ForestHost.log("moot \(entry.id): \(error)")
                mootProblem = "This moot could not be opened."
            }
        }

        /// Has the worker hold a new moot, and plays it as it is made.
        func hold(moot request: MootRequest) {
            guard let worker = worker() else { return }
            let live = LiveMoot(request, worker: worker.client, address: worker.address) { [weak self] start in
                let player = MootPlayer(start.moot, total: start.turns)
                // Each live moot is a new one.
                self?.play(player, as: "live:\(Int(Date().timeIntervalSince1970 * 1000))")
                return player
            } save: { [weak self] moot in
                do { try self?.yours.add(moot) } catch {
                    ForestHost.log("moot not saved: \(error)")
                    return false
                }
                return true
            }
            (self.live, showsMoots) = (live, false)
            // From the form's fields.
            drive?.takeKeys()
            Task { await live.run() }
        }

        func delete(moot id: String) {
            do { try yours.delete(id) } catch { ForestHost.log("moot not deleted: \(error)") }
        }

        /// :param id: What it counts as toward Moot-goer.
        func play(_ player: MootPlayer, as id: String) {
            let slugs = player.moot.trees.map { tree in trees.first { "\($0.book.genre)/\($0.book.book)" == tree.key }?.book.slug }
            player.onSpeaker = { [weak self] side in self?.drive?.ring(speaker: slugs[side], color: MootColor.hex[side]) }
            (mootPlayer, showsMoots) = (player, false)
            update { $0.watch(moot: id) }
            // The moot has the voice, not the tour or an award.
            drive?.guide.hush()
            if listening?.state == .playing {
                listening?.pause()
                cutOff = true
            }
            player.play()
        }

        /// Closes the moot, or the list.
        func closeMoots() {
            if let mootPlayer {
                mootPlayer.pause()
                drive?.ring(speaker: nil)
                self.mootPlayer = nil
            }
            if cutOff {
                cutOff = false
                listening?.resume()
            }
            live?.close()
            live = nil
            if showsMoots { showsMoots = false }
            drive?.takeKeys()
        }

        func open(_ tab: Browse) {
            guard map != nil, !starting else { return }
            closeTimeline()
            (panel, reading, browse) = (nil, nil, tab)
            // From the filter's field; Books takes them again.
            drive?.takeKeys()
        }

        func closeBrowse() {
            browse = nil
            drive?.takeKeys()
        }

        /// The books pressed, in that order.
        var pressed: [ForestTree] { progress.library.compactMap(tree) }
        /// Books a caught crate brought that are not pressed yet, in the order they came.
        var waiting: [ForestTree] { progress.deliveries.filter { !progress.library.contains($0) }.compactMap(tree) }

        func emptyPress() { update { $0.emptyPress() } }

        /// Every forest setting as on a first run, and the app's worker address, as the web forest's reset does.
        func resetSettings() {
            hintHidden = nil
            UserDefaults.standard.removeObject(forKey: MootPlayer.key)
            drive?.resetSettings(season: ForestSeason.on(Date(), south: (place?.lat ?? 0) < 0))
            onEvent(.resetSettings)
        }

        /// Erases all that was earned and the saved moots. Settings stay, and the app's bookmarks.
        func startOver() {
            if drive?.settings.touring == true { drive?.toggleTour() }
            (hintHidden, award, questDone, courier) = (nil, nil, nil, nil)
            do { try yours.clear() } catch { ForestHost.log("moots not cleared: \(error)") }
            UserDefaults.standard.removeObject(forKey: Self.visitorSeen)
            update(quietly: true) { $0 = ForestProgress() }
            drive?.resumeLap([])
        }

        var hasTimeline: Bool { !timeline.stops.isEmpty && drive?.hasTimeline == true }

        /// Opens the timeline and plays it from the first year.
        func openTimeline() {
            guard hasTimeline, stop == nil, !starting else { return }
            (query, panel) = ("", nil)
            (cleanBefore, clean, cleanedForShot) = (clean && !cleanedForShot, true, false)
            show(stop: 0)
            play(true)
        }

        func closeTimeline() {
            guard stop != nil else { return }
            play(false)
            (stop, clean) = (nil, cleanBefore)
            drive?.show(year: nil)
            drive?.takeKeys()
        }

        func scrub(to stop: Int) {
            play(false)
            show(stop: stop)
        }

        /// Plays or pauses; from the last year, plays again from the first.
        func playTimeline() {
            if !playing, stop == timeline.stops.count - 1 { show(stop: 0) }
            play(!playing)
        }

        private func play(_ on: Bool) {
            playing = on
            player?.cancel()
            guard on else { return }
            player = Task { [weak self] in
                while true {
                    // As long as the game rests on each year (TimelineBar.tsx STEP_MS).
                    try? await Task.sleep(for: .milliseconds(280))
                    guard !Task.isCancelled, let self, let stop else { return }
                    guard stop + 1 < timeline.stops.count else { return playing = false }
                    show(stop: stop + 1)
                }
            }
        }

        private func show(stop next: Int) {
            guard next != stop, timeline.stops.indices.contains(next) else { return }
            stop = next
            drive?.show(year: year)
            // A card whose tree is not there yet goes.
            if let card, !card.book.stands(in: year) { dismiss() }
        }

        private func search() {
            answers = ForestTree.search(trees, query, x: at.x, z: at.y)
            drive?.show(answers: searching ? Set(answers.map(\.book.slug)) : nil)
            leadOn()
        }

        /// Leads the lantern trail to the nearest answer, unless the cart stands at it (World.tsx).
        private func leadOn() {
            let nearest = answers.min { $0.distance(at.x, at.y) < $1.distance(at.x, at.y) }
            drive?.trail(to: nearest.flatMap { $0.distance(at.x, at.y) < 9 ? nil : SIMD2($0.x, $0.z) })
        }

        /// Meters from the cart to a tree.
        func distance(to tree: ForestTree) -> Int { Int(tree.distance(at.x, at.y).rounded()) }

        /// Stops the tour's voice and a moot's: the app's reader is about to speak.
        func quiet() {
            drive?.guide.hush()
            mootPlayer?.pause()
        }

        /// Takes a picture of the forest and asks where to save it.
        func screenshot() {
            drive?.screenshot { [weak self] image in
                let name = "knowledge-press-\(Date().formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .current))).png"
                #if os(macOS)
                    guard let window = self?.drive?.view.window else { return }
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [.png]
                    panel.nameFieldStringValue = name
                    panel.beginSheetModal(for: window) { answer in
                        self?.drive?.takeKeys()
                        guard answer == .OK, let url = panel.url else { return }
                        do { try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url) } catch {
                            NSAlert(error: error).beginSheetModal(for: window)
                        }
                    }
                #else
                    // The share sheet saves it to Photos or Files, or sends it on.
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                    guard let view = self?.drive?.view, var top = view.window?.rootViewController,
                        let data = UIImage(cgImage: image).pngData(), (try? data.write(to: url)) != nil
                    else { return }
                    while let over = top.presentedViewController { top = over }
                    let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                    sheet.popoverPresentationController?.sourceView = view
                    sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
                    top.present(sheet, animated: true)
                #endif
            }
        }

        /// The tree whose card is up; in silent mode only one the reader picked.
        private var shown: String? { drive?.settings.now.silent == true ? nearby.pinned : nearby.shown }

        /// Presses a book; its card comes up to say so if it was not up.
        func press(_ slug: String) {
            if shown != slug {
                nearby.pin(slug)
                refresh()
            }
            guard !progress.library.contains(slug) else { return }
            update { $0.press(slug, night: drive?.isNight == true) }
            onEvent(.pressed(slug: slug))
        }

        /// The quest to try next, unless its hint was put away.
        var hint: ForestQuest? {
            awards.quests.first { !progress.quests.contains($0.id) }.flatMap { $0.id == hintHidden ? nil : $0 }
        }

        func hideHint() { hintHidden = hint?.id }
        func closeAward() { award = nil }

        /// Changes the progress, marks the quests it meets and shows what it earned.
        ///
        /// :param quietly: Shows nothing, for what was earned before.
        private func update(quietly: Bool = false, _ change: (inout ForestProgress) -> Void) {
            var next = progress
            change(&next)
            let fresh = awards.fresh(next, season: drive?.season ?? "")
            next.finish(quests: fresh.map(\.id))
            let before = progress
            progress = next
            guard !quietly else { return }
            let track = awards.gained(before, next)
            if track != nil || !fresh.isEmpty { drive?.celebrate(shells: track == nil ? 3 : 5) }
            if let quest = fresh.last {
                let line = "Quest done · \(quest.title) · \(next.quests.count) of \(awards.quests.count)"
                questDone = line
                after(5) { if $0.questDone == line { $0.questDone = nil } }
            }
            if let track {
                award = track
                drive?.guide.announce("\(track.title), \(track.tier.name). \(track.earned)")
                after(9) { if $0.award == track { $0.award = nil } }
            }
        }

        private func after(_ seconds: Double, _ act: @escaping (NativeForestHost) -> Void) {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                if let self { act(self) }
            }
        }

        /// Opens a book over the forest.
        func read(_ book: ForestTree.Book) {
            update { $0.read(book.slug, night: drive?.isNight == true) }
            closeTimeline()
            open = page(book).map { (book, $0) }
        }

        /// Opens the book being read aloud.
        func openListening() {
            guard let key = listening?.at?.key,
                let tree = trees.first(where: { ReadingMarks.key(genre: $0.book.genre, book: $0.book.book) == key })
            else { return }
            read(tree.book)
        }

        func closeBook() {
            open = nil
            drive?.takeKeys()
        }

        func ask() { if let card { onEvent(.ask(slug: card.book.slug)) } }

        func dismiss() {
            nearby.dismiss()
            refresh()
        }

        /// Opens a plaque to read, which counts its exhibit toward Curator.
        func open(_ plaque: ForestPlaque) {
            reading = plaque
            if let exhibit = plaque.exhibit { update { $0.read(plaque: exhibit) } }
        }

        private func hold() { drive?.held = reading != nil || open != nil || help != nil || mooting || browse != nil }

        func closePlaque() { reading = nil }

        func dismissPlaque() {
            if atWheel { return atWheel = false }
            nearPlaque.dismiss()
            plaque = nil
        }

        /// The plaque whose card may show.
        var board: ForestPlaque? { atWheel ? plaques.first(where: \.isWheel) : overhead ? nil : plaque }

        /// A plaque's second line; the Wheel's tells the rider's progress (WayfarersWheel.tsx).
        func byline(_ plaque: ForestPlaque) -> String {
            guard plaque.isWheel else { return plaque.byline }
            let tier = awards.tracks(progress).first { $0.id == "ring" }?.tier ?? .none, laps = progress.ring.laps
            return "\(tier == .none ? "Not yet ridden" : tier.name) · \(progress.ring.stops.count) of \(drive?.circuit.count ?? 0) groves this ride"
                + " · \(laps) \(laps == 1 ? "ride" : "rides") home"
        }

        /// Going up to god's eye or to the Wheel puts the cards away.
        private func look(_ up: Bool) {
            (overhead, atWheel, flying) = (up, drive?.atWheel == true, flying && up)
            if up, !flying {
                nearby.pin(nil)
                nearby.dismiss()
            }
            refresh()
        }

        /// Flies down from god's eye to the tree whose card is up.
        func fly() { if let tree = (card?.book.slug).flatMap(tree) { go(to: tree, from: at) } }

        /// A click on a plaque near enough to make out opens it; on a tree, its card; on open
        /// ground, it puts the card away.
        private func clicked(from eye: SIMD3<Float>, along way: SIMD3<Float>) {
            // The timeline's circle is out of reach of the plaques.
            let hits = stop == nil ? plaques.compactMap { p in p.hit(from: eye, along: way).map { (p, $0) } } : []
            let tree = ForestTree.pick(trees.filter { $0.book.stands(in: year) }, from: eye, along: way)
            // A crate before the plaque of the exhibit it stands by, when it is the nearer.
            if stop == nil, let crate = drive?.crateHit(from: eye, along: way),
                crate.away < min(hits.map(\.1).min() ?? .infinity, tree?.away ?? .infinity)
            {
                return catchCrate(crate.key, at: crate.pos)
            }
            if let hit = hits.min(by: { $0.1 < $1.1 }), hit.1 < min(30, tree?.away ?? .infinity) { return open(hit.0) }
            if stop == nil, let trunk = map?.redwoodHit(from: eye, along: way), trunk < tree?.away ?? .infinity { return open(.books) }
            // The visitor's tree: off to a book not pressed yet.
            if stop == nil, let art = drive?.visitorTreeHit(from: eye, along: way), art < tree?.away ?? .infinity, let drive,
               let book = trees.filter({ !progress.library.contains($0.book.slug) }).randomElement() ?? trees.randomElement() {
                return go(to: book, from: SIMD2(drive.home.x, drive.home.z))
            }
            if let tree { nearby.pin(tree.tree.book.slug) } else if card != nil { nearby.dismiss() }
            refresh()
        }

        /// How near the cart must be to catch a crate, m (Flyover.tsx CATCH_RANGE).
        private static let catchRange: Float = 30

        /// A delivery crate clicked: from near enough, it is caught and brings a book not pressed or
        /// delivered yet (Flyover.tsx deliveryPick). Its tree's card comes up, and the book opens a
        /// moment later, after the award the catch earned has shown.
        private func catchCrate(_ key: String, at pos: SIMD3<Float>) {
            let away = hypotf(pos.x - at.x, pos.z - at.y)
            guard away <= Self.catchRange else {
                return say("A delivery crate · move closer to catch it · \(Int((away - Self.catchRange).rounded(.up))) m")
            }
            let fresh = trees.filter { !progress.library.contains($0.book.slug) && !progress.deliveries.contains($0.book.slug) }
            guard let tree = fresh.randomElement() ?? trees.filter({ !progress.library.contains($0.book.slug) }).randomElement()
                ?? trees.randomElement()
            else { return }
            drive?.catchCrate(key)
            nearby.pin(tree.book.slug)
            refresh()
            say("Delivered · \(tree.book.title). Press it at its tree.")
            update { $0.deliver(tree.book.slug) }
            after(3) { if $0.open == nil { $0.read(tree.book) } }
        }

        private func say(_ line: String) {
            courier = line
            after(5) { if $0.courier == line { $0.courier = nil } }
        }

        private func tree(_ slug: String) -> ForestTree? { trees.first { $0.book.slug == slug } }

        private func key(_ code: UInt16) {
            if help != nil {
                if code == 53 { help = nil }  // Esc
                return
            }
            if starting {
                if code == 36 || code == 76 { start(tour: false) }  // Return, Enter
                if code == 12 { start(tour: true) }  // Q
                return
            }
            if mooting {
                if code == 53 { closeMoots() }  // Esc
                if code == 49 { mootPlayer?.toggle() }  // Space
                return
            }
            if let page = open?.page {
                switch code {
                case 53: closeBook()  // Esc
                case 49: if page.voiced { page.toggleReading() }  // Space
                case 123: page.turn(to: page.content?.prevId)  // Left
                case 124: page.turn(to: page.content?.nextId)  // Right
                case 125: page.scroll?(0.4)  // Down
                case 126: page.scroll?(-0.4)  // Up
                default: break
                }
                return
            }
            let tab: Browse? = [5: .groves, 7: .exhibits, 11: .books, 37: .press][code]  // G, X, B, L
            if let browse {
                if code == 53 || tab == browse { closeBrowse() } else if let tab { open(tab) }
                return
            }
            if reading != nil {
                if code == 14 || code == 53 { closePlaque() } else if let tab { open(tab) }  // E, Esc
                return
            }
            switch code {
            case 14:  // E
                if !overhead, let slug = nearby.inRange { press(slug) } else if let board { open(board) }
            case 15: if let tree = nearby.readable.flatMap(tree) { read(tree.book) }  // R
            case 17: if stop == nil { openTimeline() } else { closeTimeline() }  // T
            case 46: openMoots()  // M
            case 53:  // Esc
                if drive?.dronesOn == true { drive?.endDrones() } else if panel != nil { panel = nil } else if card == nil, stop != nil { closeTimeline() } else if card == nil, board != nil { dismissPlaque() } else { dismiss() }
            default: if let tab { open(tab) }
            }
        }

        private func moved(_ x: Float, _ z: Float, _ speed: Float) {
            at = SIMD2(x, z)
            if !answers.isEmpty { leadOn() }
            if let genre = groves.arrival(x, z) { update { $0.enter(grove: genre) } }
            // Beside the Wheel its card comes before the redwood's, as in the game.
            let board =
                plaques.first { $0.isWheel && $0.distance(x, z) < ForestNearby.readRange }
                ?? plaques.min { $0.distance(x, z) < $1.distance(x, z) }
            nearPlaque.update(
                nearest: board?.title, distance: board?.distance(x, z) ?? .infinity, speed: speed, pinnedDistance: .infinity)
            let shown = nearPlaque.shown == nil ? nil : board
            if shown != plaque { plaque = shown }
            let nearest = trees.min { $0.distance(x, z) < $1.distance(x, z) }
            let distance = nearest?.distance(x, z) ?? .infinity
            nearby.update(
                nearest: distance < 16 ? nearest?.book.slug : nil, distance: distance, speed: speed,
                pinnedDistance: nearby.pinned.flatMap(tree)?.distance(x, z) ?? .infinity)
            refresh()
        }

        private func rode(_ ride: ForestDrive.Ride) {
            switch ride {
            case .setOff: update { $0.startRide() }
            case .stop(let grove): update { $0.stop(at: grove) }
            case .home: if let drive { update { $0.finishLap(groves: drive.circuit, season: drive.season) } }
            }
        }

        private func showWheel() {
            let tier = awards.tracks(progress).first { $0.id == "ring" }?.tier ?? .none
            drive?.show(
                wheel: WheelLook(
                    stops: progress.ring.stops, tally: awards.tally(progress), tier: tier.rawValue, laps: progress.ring.laps))
        }

        private func showLoad() { drive?.show(load: progress.library.map { (slug: $0, genre: tree($0)?.book.genre ?? "") }) }

        private func resumeLap() { if !progress.ring.lapDone { drive?.resumeLap(progress.ring.stops) } }

        /// Takes over what the reader did in the web forest since the last time: before this
        /// version, or where the native forest would not build.
        func importWeb() async {
            guard let file else { return }
            let entries = await readWeb()
            if let web = entries[YourMoots.webKey] {
                do { try yours.take(web: web) } catch { ForestHost.log("the web forest's moots not taken over: \(error)") }
            }
            guard let web = file.news(in: entries, key: WebForestSave.progressKey) else { return }
            if let token = WebForestSave.mootToken(in: entries) { onWebToken(token) }
            update(quietly: true) { $0.merge(web) }
            do {
                // Saved first, so a failure here is tried again next time.
                try file.save(progress)
                try file.keep(web: entries)
            } catch { ForestHost.log("web progress not kept: \(error)") }
            if drive?.touring != true { resumeLap() }
            ForestHost.log("web progress taken over: \(web.library.count) books")
        }

        private func save() {
            do { try file?.save(progress) } catch { ForestHost.log("progress not saved: \(error)") }
        }

        /// Brings the card up to date, touching it only on a change so the view is not redrawn
        /// with every pose.
        private func refresh() {
            let next = shown.flatMap(tree).map { tree in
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

        // Overlays, so nothing over the forest sizes it or the window: squeezed, a panel's text
        // wraps to thousands of points.
        var body: some View {
            Color.black
                .overlay { if let drive = host.drive { MetalForest(view: drive.view) } }
                .overlay(alignment: .bottomLeading) { panels }
                .environment(\.colorScheme, .dark)
                .task { await host.load() }
        }

        @ViewBuilder private var help: some View {
            if host.help == .keys {
                ForestKeys { host.help = nil }
            } else if host.help == .about, let drive = host.drive {
                ForestAbout(host: host, drive: drive) { host.help = nil }
            }
        }

        private var panels: some View {
            ZStack(alignment: .bottomLeading) {
                if host.starting {
                    ForestStart(host: host)
                    help
                } else if let drive = host.drive {
                    if !host.clean || host.stop != nil {
                        // The tour's card fills the space above the strip.
                        VStack(alignment: .leading, spacing: 0) {
                            ForestCards(host: host, guide: drive.guide, settings: drive.settings)
                            if let reading = host.listening, host.open == nil {
                                ListeningStrip(host: host, reading: reading).padding([.horizontal, .bottom], 16)
                            }
                        }
                        ForestFoot(host: host, drive: drive, settings: drive.settings)
                    }
                    ForestBar(host: host, drive: drive, settings: drive.settings, picture: drive.picture)
                    if let plaque = host.reading { PlaqueReader(host: host, plaque: plaque) }
                    Earned(host: host)
                        // Under the buttons, which a small window has across its middle.
                        .padding(.top, 76)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    if let tab = host.browse, let map = host.map { ForestBrowse(host: host, drive: drive, map: map, tab: tab) }
                    if let open = host.open { ForestReader(host: host, book: open.book, page: open.page) }
                    help
                    if let player = host.mootPlayer {
                        MootView(host: host, player: player, live: host.live)
                    } else if let live = host.live {
                        MootWait(host: host, live: live)
                    } else if host.showsMoots { MootList(host: host, drive: drive) }
                } else {
                    ProgressView("Growing the forest")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    /// Places the host's long-lived Metal view; never creates or tears one down.
    #if os(macOS)
        private struct MetalForest: NSViewRepresentable {
            let view: ForestMetalView

            func makeNSView(context: Context) -> ForestMetalView { view }
            func updateNSView(_ nsView: ForestMetalView, context: Context) {}
        }
    #else
        private struct MetalForest: UIViewRepresentable {
            let view: ForestMetalView

            func makeUIView(context: Context) -> ForestMetalView { view }
            func updateUIView(_ uiView: ForestMetalView, context: Context) {}
        }
    #endif

    private struct ForestCards: View {
        let host: NativeForestHost
        @ObservedObject var guide: TourGuide
        @ObservedObject var settings: ForestSettingsModel

        var body: some View {
            let silent = settings.now.silent
            if guide.showing, !silent {
                TourOverlay(guide: guide).allowsHitTesting(false)
            } else if let card = host.card, !host.flying {
                BookCard(host: host, card: card).padding(16)
            } else if !silent, let plaque = host.board {
                PlaqueCard(host: host, plaque: plaque).padding(16)
            } else if !silent, host.stop == nil, let quest = host.hint {
                QuestHint(quest: quest, hide: host.hideHint).padding(16)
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
                    if host.overhead {
                        Button("Fly there") { host.fly() }
                            .buttonStyle(.borderedProminent)
                    } else if host.progress.library.contains(card.book.slug) {
                        Label("In your press", systemImage: "checkmark")
                    } else {
                        Button(card.away.map { "Move closer · \($0) m" } ?? keyHint("Press the book · E")) { host.press(card.book.slug) }
                            .buttonStyle(.borderedProminent)
                            .disabled(card.away != nil)
                    }
                    Button(keyHint("Open the book · R"), systemImage: "book") { host.read(card.book) }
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
