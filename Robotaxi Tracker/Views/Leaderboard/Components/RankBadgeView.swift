//
//  RankBadgeView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// Displays a rank badge with styling for positions
struct RankBadgeView: View {
    let rank: Int

    private var badgeSize: CGFloat { 32 }

    private var accentColor: Color {
        switch rank {
        case 1:
            return Theme.Colors.goldSecondary
        case 2:
            return Theme.Colors.waymoBlue
        case 3:
            return Theme.Colors.teslaAmber
        default:
            return Theme.Colors.textMuted
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(rank <= 3 ? 0.16 : 0.08))
                .overlay {
                    Circle()
                        .strokeBorder(accentColor.opacity(rank <= 3 ? 0.5 : 0.25), lineWidth: 1)
                }

            Text("\(rank)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(rank <= 3 ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
        }
        .frame(width: badgeSize, height: badgeSize)
        .shadow(color: accentColor.opacity(rank <= 3 ? 0.25 : 0), radius: 6, x: 0, y: 2)
    }
}

#Preview {
    VStack(spacing: 16) {
        ForEach(1..<10, id: \.self) { rank in
            HStack {
                RankBadgeView(rank: rank)
                Text("Rank \(rank)")
                    .foregroundStyle(.white)
            }
        }
    }
    .padding()
    .background(Theme.Colors.background)
}
