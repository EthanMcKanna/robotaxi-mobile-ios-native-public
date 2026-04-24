//
//  ProfileHeaderView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct ProfileHeaderView: View {
    @State private var isVisible = false

    // Grey gradient for the title - matches HomeHeaderView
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
            // Title
            Text("Profile")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(greyGradient)
                .opacity(isVisible ? 1 : 0)
                .offset(x: isVisible ? 0 : -10)

            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.top, Theme.Spacing.xs)
        .padding(.bottom, Theme.Spacing.sm)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                isVisible = true
            }
        }
    }
}

#Preview {
    VStack {
        ProfileHeaderView()
        Spacer()
    }
    .background(Color.black)
}
