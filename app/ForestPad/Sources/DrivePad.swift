// The forest as the app will run it on an iPad: ForestDrive in its own view, with the tour's words
// over it. ForestPad.swift's own loop is the benchmark's (--bench) and the bare renderer's (--bare).
//
//   left thumb   drive and steer        right thumb  look around; a tap is a click
//   View         behind, seat, high, god's eye (one finger moves the map, two zoom), the Wheel
//   1 2 3 4      picture level, best first; Auto lets the forest pick

import NativeForest
import SwiftUI
import UIKit

final class DriveController: UIViewController {
    private var drive: ForestDrive?
    private let label = UILabel()
    private var timer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        label.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor(white: 0, alpha: 0.5)
        label.numberOfLines = 0
        label.text = " Loading the forest... "
        Task { await load() }
    }

    override var prefersStatusBarHidden: Bool { true }

    private func load() async {
        guard let dir = Bundle.main.url(forResource: "NativeForest", withExtension: nil) else { return show(bar: []) }
        let start = Date()
        do {
            let drive = try await ForestDrive.load(dir: dir)
            self.drive = drive
            print(String(format: "drive loaded in %.1f s, %.0f MB", Date().timeIntervalSince(start), footprint()))
            drive.view.frame = view.bounds
            drive.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(drive.view)
            let words = UIHostingController(rootView: TourOverlay(guide: drive.guide))
            words.view.backgroundColor = .clear
            words.view.isUserInteractionEnabled = false
            words.view.frame = view.bounds
            words.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addChild(words)
            view.addSubview(words.view)
            words.didMove(toParent: self)
            func button(_ title: String, _ act: @escaping (ForestDrive) -> Void) -> UIButton {
                let b = UIButton(type: .system)
                b.setTitle(title, for: .normal)
                b.addAction(UIAction { [weak drive] _ in drive.map(act) }, for: .touchUpInside)
                return b
            }
            // The picture levels go by their keys, as on the Mac.
            let levels = [("1", 18), ("2", 19), ("3", 20), ("4", 21), ("Auto", 29)].map { name, code in
                button(name) { $0.view.press(UInt16(code)) }
            }
            show(bar: [button("View") { $0.nextView() }, button("Home") { $0.goHome() }, button("Tour") { $0.toggleTour() }] + levels)
            drive.picture.open = true
            timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let drive = self.drive else { return }
                    self.label.text = String(format: " %@  %@  %.0f MB  %@ ", drive.picture.current?.name ?? "own settings", drive.picture.speed, footprint(), heat())
                }
            }
        } catch {
            label.text = " FAILED: \(error) "
            show(bar: [])
        }
    }

    private func show(bar buttons: [UIView]) {
        let controls = UIStackView(arrangedSubviews: buttons)
        controls.spacing = 16
        let bar = UIStackView(arrangedSubviews: [label, controls])
        bar.axis = .vertical
        bar.spacing = 6
        bar.alignment = .center
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
                                     bar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                                     bar.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -16)])
    }
}
