//
//  AIComponents.swift
//  Robotaxi Tracker
//
//  Minimal UI components for AI-assisted form autofill.
//

import SwiftUI

// MARK: - Confidence Indicator

struct ConfidenceIndicator: View {
    let confidence: Int

    private var color: Color {
        if confidence >= 80 {
            return Theme.Colors.available
        } else if confidence >= 50 {
            return Theme.Colors.busy
        } else {
            return Theme.Colors.highDemand
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)

            Text("\(confidence)%")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(color)
        }
    }
}

// MARK: - AI Status Pill

struct AIStatusPill: View {
    enum Status {
        case analyzing
        case detected(fields: Int)
        case failed
    }

    let status: Status

    var body: some View {
        HStack(spacing: 6) {
            switch status {
            case .analyzing:
                ProgressView()
                    .scaleEffect(0.7)
                    .tint(Theme.Colors.goldPrimary)
                Text("Analyzing...")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

            case .detected(let fields):
                Image(systemName: "sparkles")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.goldPrimary)
                Text("\(fields) field\(fields == 1 ? "" : "s") detected")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

            case .failed:
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
                Text("Could not detect")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.Colors.glass)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
    }
}

// MARK: - Photo Upload Card

struct PhotoUploadCard: View {
    let photoData: [Data]
    let isAnalyzing: Bool
    let maxPhotos: Int
    let onRemove: (Int) -> Void
    let addPhotoButton: AnyView

    init(
        photoData: [Data],
        isAnalyzing: Bool = false,
        maxPhotos: Int = 3,
        onRemove: @escaping (Int) -> Void,
        @ViewBuilder addPhotoButton: () -> some View
    ) {
        self.photoData = photoData
        self.isAnalyzing = isAnalyzing
        self.maxPhotos = maxPhotos
        self.onRemove = onRemove
        self.addPhotoButton = AnyView(addPhotoButton())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if !photoData.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(photoData.indices, id: \.self) { index in
                            PhotoThumbnail(
                                data: photoData[index],
                                isAnalyzing: isAnalyzing && index == 0,
                                onRemove: isAnalyzing ? nil : { onRemove(index) }
                            )
                        }

                        if photoData.count < maxPhotos && !isAnalyzing {
                            addPhotoButton
                        }
                    }
                }
            } else {
                addPhotoButton
            }
        }
    }
}

// MARK: - Photo Thumbnail

struct PhotoThumbnail: View {
    let data: Data
    let isAnalyzing: Bool
    let onRemove: (() -> Void)?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                    .overlay {
                        if isAnalyzing {
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                .fill(.black.opacity(0.6))

                            VStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(Theme.Colors.goldPrimary)
                            }
                        }
                    }
            }

            if let onRemove = onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white, .black.opacity(0.6))
                }
                .offset(x: 4, y: -4)
            }
        }
    }
}

// MARK: - Add Photo Button Style

struct AddPhotoButtonStyle: View {
    var size: CGFloat = 80

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Image(systemName: "camera.fill")
                .font(.system(size: 20))
                .foregroundStyle(Theme.Colors.textMuted)

            Text("Add")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(width: size, height: size)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                .strokeBorder(Theme.Colors.border, style: StrokeStyle(lineWidth: 1, dash: [6]))
        }
    }
}

// MARK: - Previews

#Preview("Confidence Indicator") {
    HStack(spacing: 20) {
        ConfidenceIndicator(confidence: 95)
        ConfidenceIndicator(confidence: 65)
        ConfidenceIndicator(confidence: 30)
    }
    .padding()
    .background(Theme.Colors.background)
}

#Preview("AI Status Pills") {
    VStack(spacing: 16) {
        AIStatusPill(status: .analyzing)
        AIStatusPill(status: .detected(fields: 3))
        AIStatusPill(status: .failed)
    }
    .padding()
    .background(Theme.Colors.background)
}
