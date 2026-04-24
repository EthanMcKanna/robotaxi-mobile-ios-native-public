//
//  VehicleRankingCardView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct VehicleRankingCardView: View {
    let vehicle: Vehicle

    private var imageUrl: URL? {
        URL(string: VehicleImageService.getImageUrl(for: vehicle, size: 800))
    }

    private var isCybercab: Bool {
        vehicle.isCybercab
    }

    private var isTestVehicle: Bool {
        vehicle.isTestOrCybercab
    }

    private var showsUnsupervisedBadge: Bool {
        vehicle.provider == .tesla && vehicle.isUnsupervisedPassengerResolved
    }

    private var shareURL: URL {
        let encodedPlate = vehicle.plateNumber.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? vehicle.plateNumber
        return URL(string: "\(AppConfig.apiURL)/vehicles/\(encodedPlate)")!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Vehicle Image
            ZStack {
                CachedAsyncImage(url: imageUrl) { phase in
                    switch phase {
                    case .empty:
                        Rectangle()
                            .fill(Color.white.opacity(0.02))
                            .overlay {
                                ProgressView()
                                    .tint(Theme.Colors.textMuted.opacity(0.5))
                                    .scaleEffect(0.8)
                            }
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(vehicle.provider == .waymo || isCybercab ? 1.0 : 1.3)
                    case .failure:
                        Rectangle()
                            .fill(Color.white.opacity(0.02))
                            .overlay {
                                Group {
                                    if vehicle.provider == .tesla {
                                        TeslaLogo(size: 24, color: vehicle.provider.primaryColor.opacity(0.4))
                                    } else {
                                        WaymoLogo(size: 28, isSelected: true)
                                    }
                                }
                            }
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(height: 100)
                .clipped()

                // Bottom gradient overlay for seamless blend into content
                VStack {
                    Spacer()
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.5)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 40)
                }

            }
            .frame(height: 100)

            // Content — fixed height so cards align in grid
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(vehicle.plateNumber)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(1)

                    if isTestVehicle {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(Theme.Colors.teslaAmber)
                                .frame(width: 4, height: 4)
                            Text("TEST")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(Theme.Colors.teslaAmber)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.Colors.teslaAmber.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(Theme.Colors.teslaAmber.opacity(0.15), lineWidth: 0.5)
                        }
                    }

                    if showsUnsupervisedBadge {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(Theme.Colors.available)
                                .frame(width: 4, height: 4)
                                .shadow(color: Theme.Colors.available.opacity(0.5), radius: 2)
                            Text("Unsupervised")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(Theme.Colors.available)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.Colors.available.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(Theme.Colors.available.opacity(0.15), lineWidth: 0.5)
                        }
                    }
                }

                // Date info
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Theme.Colors.textMuted.opacity(0.3))
                            .frame(width: 3, height: 3)
                        Text(firstSpottedText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Colors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    if let lastInfo = lastSpottedInfo {
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 1)
                                .fill(lastInfo.isRecent ? Theme.Colors.available : Theme.Colors.textMuted.opacity(0.3))
                                .frame(width: 3, height: 3)
                            Text("Seen \(lastInfo.relativeText)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(lastInfo.isRecent ? Theme.Colors.available : Theme.Colors.textMuted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        .liquidGlass()
        .contextMenu {
            // Copy Plate Number
            Button {
                UIPasteboard.general.string = vehicle.plateNumber
            } label: {
                Label("Copy Plate Number", systemImage: "doc.on.doc")
            }

            // Copy Vehicle Info
            Button {
                let provider = vehicle.provider == .waymo ? "Waymo" : "Tesla"
                let info = "\(provider) \(vehicle.plateNumber)"
                UIPasteboard.general.string = info
            } label: {
                Label("Copy Vehicle Info", systemImage: "car.fill")
            }

            Divider()

            // Share
            ShareLink(item: shareURL) {
                Label("Share Vehicle", systemImage: "square.and.arrow.up")
            }
        }
    }

    // MARK: - Computed Properties

    private var firstSpottedText: String {
        guard let date = vehicle.firstSpotted else { return "Unknown" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return "Discovered \(formatter.string(from: date))"
    }

    private var lastSpottedInfo: (relativeText: String, isRecent: Bool)? {
        guard let lastSpotted = vehicle.lastSpotted else { return nil }

        let now = Date()
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: lastSpotted, to: now)
        let diffDays = max(0, components.day ?? 0)

        let relativeText: String
        let isRecent: Bool

        if diffDays == 0 {
            relativeText = "today"
            isRecent = true
        } else if diffDays == 1 {
            relativeText = "yesterday"
            isRecent = true
        } else if diffDays < 7 {
            relativeText = "\(diffDays)d ago"
            isRecent = true
        } else if diffDays < 30 {
            let weeks = diffDays / 7
            relativeText = "\(weeks)w ago"
            isRecent = false
        } else if diffDays < 365 {
            let months = diffDays / 30
            relativeText = "\(months)mo ago"
            isRecent = false
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM yyyy"
            relativeText = formatter.string(from: lastSpotted)
            isRecent = false
        }

        return (relativeText, isRecent)
    }
}

#Preview {
    VStack {
        HStack(spacing: 12) {
            VehicleRankingCardView(
                vehicle: Vehicle(
                    id: "1",
                    plateNumber: "ABC1234",
                    color: "Pearl White",
                    interiorColor: "Black",
                    vehicleModel: "model_y",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 30),
                    lastSpotted: Date().addingTimeInterval(-86400),
                    totalTrips: 5,
                    serviceAreaId: nil,
                    isTestVehicle: false,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                )
            )
            .frame(width: 160)

            VehicleRankingCardView(
                vehicle: Vehicle(
                    id: "2",
                    plateNumber: "XYZ9876",
                    color: "Diamond Black",
                    interiorColor: "White",
                    vehicleModel: "cybercab",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 7),
                    lastSpotted: Date(),
                    totalTrips: 0,
                    serviceAreaId: nil,
                    isTestVehicle: true,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                )
            )
            .frame(width: 160)
        }
        .padding()
    }
    .background(Color.black)
}
