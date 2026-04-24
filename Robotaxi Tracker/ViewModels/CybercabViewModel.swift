//
//  CybercabViewModel.swift
//  Robotaxi Tracker
//

import Foundation

@Observable
final class CybercabViewModel {
    var response: CybercabResponse?
    var isLoading = false
    var error: Error?

    private let convex = ConvexService.shared

    func loadData() async {
        error = nil
        isLoading = true

        do {
            response = try await convex.fetchCybercabsByRegion()
        } catch {
            self.error = error
        }

        isLoading = false
    }
}
