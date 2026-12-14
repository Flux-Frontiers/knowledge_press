// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import CoreLocation
    import NativeForest

    /// The reader's place for the native forest's sky, rounded to a tenth of a degree and kept on
    /// this Mac (location.ts). macOS asks once; declined, the time zone stands in.
    @MainActor
    final class ForestPlaceFinder: NSObject, @preconcurrency CLLocationManagerDelegate {
        static let shared = ForestPlaceFinder()
        private static let key = "forestPlace"

        static var saved: SkyPlace? {
            guard let p = UserDefaults.standard.array(forKey: key) as? [Double], p.count == 2 else { return nil }
            return SkyPlace(lat: p[0], lon: p[1])
        }

        private let manager = CLLocationManager()
        private var found: ((SkyPlace) -> Void)?

        func find(_ found: @escaping (SkyPlace) -> Void) {
            self.found = found
            manager.desiredAccuracy = kCLLocationAccuracyReduced
            // Last: it is told the permission at once, which starts the search.
            manager.delegate = self
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedAlways: manager.requestLocation()
            default: break
            }
        }

        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            guard let c = locations.last?.coordinate else { return }
            let place = SkyPlace(lat: (c.latitude * 10).rounded() / 10, lon: (c.longitude * 10).rounded() / 10)
            UserDefaults.standard.set([place.lat, place.lon], forKey: Self.key)
            found?(place)
        }

        func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
            ForestHost.log("no location for the sky: \(error.localizedDescription)")
        }
    }
#endif
