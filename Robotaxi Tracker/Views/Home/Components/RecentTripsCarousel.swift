//
//  RecentTripsCarousel.swift
//  Robotaxi Tracker
//

import SwiftUI

struct RecentTripsCarousel: View {
    let trips: [Trip]
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Text("Recent Trips")
                    .font(Theme.Typography.title3)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()

                if !trips.isEmpty {
                    NavigationLink {
                        // Trip list view
                        Text("All Trips")
                    } label: {
                        HStack(spacing: Theme.Spacing.xs) {
                            Text("See All")
                            Image(systemName: "chevron.right")
                        }
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.goldPrimary)
                    }
                }
            }
            .padding(.horizontal)

            if isLoading {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.md) {
                        ForEach(0..<4, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                                .fill(Theme.Colors.mutedBackground)
                                .frame(width: 200, height: 120)
                                .skeleton()
                        }
                    }
                    .padding(.horizontal)
                }
            } else if trips.isEmpty {
                VStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "car.side")
                        .font(.system(size: 40))
                        .foregroundStyle(Theme.Colors.textMuted)

                    Text("No recent trips")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
                .padding(.horizontal)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.md) {
                        ForEach(trips) { trip in
                            TripCard(trip: trip)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

// MARK: - Trip Card
struct TripCard: View {
    let trip: Trip

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Trip Info
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "car.fill")
                    .foregroundStyle(Theme.Colors.goldPrimary)

                Text("Trip")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()
            }

            // Miles
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: "speedometer")
                    .font(.caption)
                Text(String(format: "%.1f mi", trip.miles))
                    .font(Theme.Typography.statSmall)
            }
            .foregroundStyle(Theme.Colors.goldPrimary)

            Spacer()

            // Date
            Text(trip.relativeDate)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding()
        .frame(width: 160, height: 120)
        .glassCard()
    }
}

#Preview {
    ScrollView {
        RecentTripsCarousel(
            trips: [
                Trip(
                    id: "1",
                    miles: 12.5,
                    vehicleId: "v1",
                    userId: nil,
                    tripDate: Date(),
                    serviceAreaId: nil,
                    notes: nil,
                    createdAt: Date()
                ),
                Trip(
                    id: "2",
                    miles: 8.3,
                    vehicleId: "v2",
                    userId: nil,
                    tripDate: Date().addingTimeInterval(-3600),
                    serviceAreaId: nil,
                    notes: nil,
                    createdAt: Date().addingTimeInterval(-3600)
                )
            ],
            isLoading: false
        )
    }
    .background(Color.black)
}
