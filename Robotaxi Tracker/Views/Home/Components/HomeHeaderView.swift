//
//  HomeHeaderView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct HomeHeaderView: View {
    @State private var isVisible = false

    // Grey gradient for the title
    private let greyGradient = LinearGradient(
        colors: [
            Color.white,
            Color(hex: "a1a1aa")
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(hex: "f59e0b").opacity(0.18))
                    .frame(width: 36, height: 36)
                    .blur(radius: 10)

                Image("app-logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }
            .opacity(isVisible ? 1 : 0)
            .offset(x: isVisible ? 0 : -10)

            // Title stack
            VStack(alignment: .leading, spacing: 2) {
                // Main title with grey gradient
                Text("Robotaxi Tracker")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(greyGradient)
                    .opacity(isVisible ? 1 : 0)
                    .offset(x: isVisible ? 0 : -10)
            }

            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                isVisible = true
            }
        }
    }
}

#Preview {
    VStack {
        HomeHeaderView()
        Spacer()
    }
    .background(Color.black)
}
