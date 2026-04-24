//
//  AdaptiveLayout.swift
//  Robotaxi Tracker
//

import SwiftUI

enum AppWidthClass: Equatable {
    case compact
    case medium
    case expanded

    init(width: CGFloat) {
        if width < 700 {
            self = .compact
        } else if width < 1024 {
            self = .medium
        } else {
            self = .expanded
        }
    }
}

struct AppLayoutContext: Equatable {
    enum ContentWidth {
        static let readable: CGFloat = 820
        static let form: CGFloat = 960
        static let dashboard: CGFloat = 1240
    }

    let width: CGFloat
    let widthClass: AppWidthClass

    init(width: CGFloat) {
        self.width = width
        self.widthClass = AppWidthClass(width: width)
    }

    var isCompact: Bool { widthClass == .compact }
    var isMedium: Bool { widthClass == .medium }
    var isExpanded: Bool { widthClass == .expanded }

    var horizontalPadding: CGFloat {
        switch widthClass {
        case .compact:
            return 16
        case .medium:
            return 24
        case .expanded:
            return 32
        }
    }

    func adaptiveGridColumns(
        minCardWidth: CGFloat,
        spacing: CGFloat = Theme.Spacing.md,
        minColumns: Int = 2,
        maxColumns: Int = 4
    ) -> [GridItem] {
        let usableWidth = max(width - (horizontalPadding * 2), minCardWidth)
        let candidate = Int((usableWidth + spacing) / (minCardWidth + spacing))
        let clamped = max(minColumns, min(maxColumns, candidate))

        return Array(
            repeating: GridItem(.flexible(), spacing: spacing),
            count: clamped
        )
    }
}

private struct AppLayoutContextKey: EnvironmentKey {
    static let defaultValue = AppLayoutContext(width: 834)
}

extension EnvironmentValues {
    var appLayoutContext: AppLayoutContext {
        get { self[AppLayoutContextKey.self] }
        set { self[AppLayoutContextKey.self] = newValue }
    }
}

struct AdaptiveLayoutProvider<Content: View>: View {
    @ViewBuilder private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        GeometryReader { geometry in
            let context = AppLayoutContext(width: geometry.size.width)
            content()
                .environment(\.appLayoutContext, context)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

struct AdaptiveContentContainer<Content: View>: View {
    @Environment(\.appLayoutContext) private var layout

    private let maxWidth: CGFloat?
    private let alignment: HorizontalAlignment
    @ViewBuilder private let content: () -> Content

    init(
        maxWidth: CGFloat? = nil,
        alignment: HorizontalAlignment = .leading,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.maxWidth = maxWidth
        self.alignment = alignment
        self.content = content
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            content()
        }
        .frame(maxWidth: maxWidth ?? .infinity, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, layout.horizontalPadding)
    }
}
