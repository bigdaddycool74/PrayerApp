import Foundation
import CoreLocation
import Combine

/// Manages live GPS coordinates, reverse-geocoded city/country display names,
/// and magnetic/true compass heading updates for Qibla alignment.
@MainActor
final class LocationManager: NSObject, ObservableObject {
    // MARK: - Published State

    /// Current coordinates; defaults to Laval / Montreal, QC until GPS lock is acquired.
    @Published private(set) var coordinates: CLLocationCoordinate2D = CLLocationCoordinate2D(
        latitude: 45.5017,
        longitude: -73.5673
    )

    /// Human-readable city and country name.
    @Published private(set) var cityName: String = "Montreal, QC"

    /// Live compass heading in degrees (0° = True North, 90° = East).
    @Published private(set) var headingDegrees: Double = 0.0

    /// True if using fallback location before permission or GPS lock.
    @Published private(set) var isUsingFallback: Bool = true

    /// Great-circle Qibla bearing in degrees from True North for the current coordinates.
    @Published private(set) var qiblaBearing: Double = 58.4

    /// Callback invoked immediately on any live or background significant location change
    /// so prayer times, widgets, and the rolling notification queue refresh automatically.
    var onLocationChanged: ((CLLocationCoordinate2D) -> Void)?

    // MARK: - Constants

    /// Kaaba coordinates in Mecca, Saudi Arabia.
    static let kaabaCoordinate = CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262)

    /// Default fallback locations for quick testing or denied permissions.
    struct PresetLocation: Identifiable, Equatable {
        let id = UUID()
        let name: String
        let coordinate: CLLocationCoordinate2D

        static func == (lhs: PresetLocation, rhs: PresetLocation) -> Bool {
            lhs.name == rhs.name &&
            lhs.coordinate.latitude == rhs.coordinate.latitude &&
            lhs.coordinate.longitude == rhs.coordinate.longitude
        }
    }

    static let presets: [PresetLocation] = [
        PresetLocation(name: "Montreal, QC", coordinate: CLLocationCoordinate2D(latitude: 45.5017, longitude: -73.5673)),
        PresetLocation(name: "Laval, QC", coordinate: CLLocationCoordinate2D(latitude: 45.6066, longitude: -73.7124)),
        PresetLocation(name: "New York, US", coordinate: CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)),
        PresetLocation(name: "London, UK", coordinate: CLLocationCoordinate2D(latitude: 51.5074, longitude: -0.1278)),
        PresetLocation(name: "Mecca, SA", coordinate: CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262))
    ]

    // MARK: - Private Properties

    private let clManager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodedLocation: CLLocation?

    // MARK: - Initialization

    override init() {
        super.init()
        let saved = SharedPrayerStore.load()
        self.coordinates = CLLocationCoordinate2D(latitude: saved.latitude, longitude: saved.longitude)
        self.cityName = saved.cityName
        clManager.delegate = self
        clManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        clManager.distanceFilter = 250
        clManager.headingFilter = 1.0
        qiblaBearing = Self.calculateGreatCircleQibla(from: coordinates)
    }

    // MARK: - Public API

    func requestAccess() {
        let status = clManager.authorizationStatus

        switch status {
        case .notDetermined:
            clManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            startTracking()
        default:
            break
        }
    }

    func startTracking() {
        clManager.startUpdatingLocation()
        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            clManager.startMonitoringSignificantLocationChanges()
        }
        if CLLocationManager.headingAvailable() {
            clManager.startUpdatingHeading()
        }
    }

    /// Manually select a city preset (or fallback).
    func selectPreset(_ preset: PresetLocation) {
        isUsingFallback = true
        coordinates = preset.coordinate
        cityName = preset.name
        qiblaBearing = Self.calculateGreatCircleQibla(from: preset.coordinate)
        SharedPrayerStore.update {
            $0.latitude = preset.coordinate.latitude
            $0.longitude = preset.coordinate.longitude
            $0.cityName = preset.name
        }
    }

    /// Computes the Great Circle initial bearing (0°–360°) from a user coordinate to the Kaaba (21.4225° N, 39.8262° E).
    static func calculateGreatCircleQibla(from source: CLLocationCoordinate2D) -> Double {
        let lat1 = source.latitude * .pi / 180.0
        let lon1 = source.longitude * .pi / 180.0
        let lat2 = kaabaCoordinate.latitude * .pi / 180.0
        let lon2 = kaabaCoordinate.longitude * .pi / 180.0

        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let radiansBearing = atan2(y, x)
        let degrees = radiansBearing * 180.0 / .pi
        return (degrees + 360.0).truncatingRemainder(dividingBy: 360.0)
    }

    /// Cardinal direction suffix (e.g. "NE", "ESE", "NW") for a bearing.
    static func cardinalDirection(for degrees: Double) -> String {
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let normalized = ((degrees.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let index = Int((normalized + 22.5) / 45.0) & 7
        return directions[index]
    }

    /// Shortest signed angular delta in degrees (-180...180) from current heading to Qibla.
    var angularDeltaToQibla: Double {
        let diff = (qiblaBearing - headingDegrees).truncatingRemainder(dividingBy: 360.0)
        if diff > 180.0 { return diff - 360.0 }
        if diff < -180.0 { return diff + 360.0 }
        return diff
    }

    /// True when the phone's top edge is aligned within ±4° of the Kaaba bearing.
    var isAlignedWithQibla: Bool {
        abs(angularDeltaToQibla) <= 4.0
    }

    // MARK: - Reverse Geocoding

    private func reverseGeocode(_ location: CLLocation) {
        if let last = lastGeocodedLocation, location.distance(from: last) < 500 {
            return
        }
        lastGeocodedLocation = location

        Task {
            do {
                let placemarks = try await geocoder.reverseGeocodeLocation(location)
                if let place = placemarks.first {
                    let locality = place.locality ?? place.subAdministrativeArea ?? place.administrativeArea
                    let region = place.administrativeArea ?? place.isoCountryCode
                    if let locality, let region, locality != region {
                        self.cityName = "\(locality), \(region)"
                    } else if let locality {
                        self.cityName = locality
                    }
                    SharedPrayerStore.update {
                        $0.cityName = self.cityName
                    }
                }
            } catch {
                // Keep previous or fallback city name if offline
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startTracking()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.isUsingFallback = false
            self.coordinates = latest.coordinate
            self.qiblaBearing = Self.calculateGreatCircleQibla(from: latest.coordinate)
            SharedPrayerStore.update {
                $0.latitude = latest.coordinate.latitude
                $0.longitude = latest.coordinate.longitude
            }
            self.reverseGeocode(latest)
            self.onLocationChanged?(latest.coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard heading >= 0 else { return }
        Task { @MainActor in
            self.headingDegrees = heading
        }
    }
}
