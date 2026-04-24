//
//  StatCardView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct StatCardView: View {
    let title: String
    let value: Int
    let icon: String
    var isLoading: Bool = false
    var isWide: Bool = false

    @State private var animatedValue: Int = 0

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: icon)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.Colors.goldPrimary)

                    Text(title)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                if isLoading {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 80, height: 36)
                        .skeleton()
                } else {
                    Text(formatNumber(animatedValue))
                        .font(isWide ? Theme.Typography.statLarge : Theme.Typography.statMedium)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .contentTransition(.numericText())
                }
            }

            if isWide {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .glassCard()
        .onChange(of: value) { oldValue, newValue in
            withAnimation(.easeOut(duration: 0.8)) {
                animatedValue = newValue
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.2)) {
                animatedValue = value
            }
        }
    }

    private func formatNumber(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
}

#Preview {
    VStack(spacing: 16) {
        HStack(spacing: 16) {
            StatCardView(title: "Vehicles", value: 1234, icon: "car.fill")
            StatCardView(title: "Trips", value: 5678, icon: "road.lanes")
        }
        StatCardView(title: "Total Miles", value: 123456, icon: "speedometer", isWide: true)
    }
    .padding()
    .background(Color.black)
}
