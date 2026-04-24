//
//  LocationManager.swift
//  Robotaxi Tracker
//

import CoreLocation

final class LocationManager: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var permissionCompletion: ((Bool) -> Void)?
    private var locationUpdateHandler: ((CLLocationCoordinate2D) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestLocationPermission(completion: @escaping (Bool) -> Void) {
        permissionCompletion = completion

        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            completion(true)
            permissionCompletion = nil
        case .denied, .restricted:
            completion(false)
            permissionCompletion = nil
        @unknown default:
            completion(false)
            permissionCompletion = nil
        }
    }

    func startUpdatingLocation(handler: @escaping (CLLocationCoordinate2D) -> Void) {
        locationUpdateHandler = handler
        manager.startUpdatingLocation()
    }

    func stopUpdatingLocation() {
        manager.stopUpdatingLocation()
        locationUpdateHandler = nil
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            permissionCompletion?(true)
        case .denied, .restricted:
            permissionCompletion?(false)
        case .notDetermined:
            break
        @unknown default:
            permissionCompletion?(false)
        }
        permissionCompletion = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        locationUpdateHandler?(location.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[LocationManager] Error: \(error.localizedDescription)")
    }
}
