import SwiftUI

/// Values needed to draw one account's icon in the menu bar.
struct MenuBarIconEntry: Hashable, Sendable {
    let label: String
    let percentage: Double
    let weeklyPercentage: Double
    let status: UsageStatus
    let isLoading: Bool
    let isStale: Bool

    /// Stable cache key component.
    var cacheKey: String {
        let percent = String(format: "%.2f", percentage)
        let weekly = String(format: "%.2f", weeklyPercentage)
        return "\(label)|\(percent)|\(weekly)|\(status.rawValue)|\(isLoading)|\(isStale)"
    }
}

/// Several accounts side by side, each prefixed with its short label.
struct CombinedMenuBarIconView: View {
    let entries: [MenuBarIconEntry]
    let iconStyle: IconStyle

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 0) {
                    Text(entry.label)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(entry.isStale ? .gray : entry.status.color)
                        .padding(.leading, 2)

                    MenuBarIconView(
                        percentage: entry.percentage,
                        status: entry.status,
                        isLoading: entry.isLoading,
                        isStale: entry.isStale,
                        iconStyle: iconStyle,
                        weeklyPercentage: entry.weeklyPercentage
                    )
                }
            }
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            entries
                .map { "\($0.label): \(Int($0.percentage)) percent" }
                .joined(separator: ", ")
        )
    }
}

#Preview("Two accounts") {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(IconStyle.allCases) { style in
            CombinedMenuBarIconView(
                entries: [
                    MenuBarIconEntry(label: "W", percentage: 72, weeklyPercentage: 45, status: .warning, isLoading: false, isStale: false),
                    MenuBarIconEntry(label: "P", percentage: 18, weeklyPercentage: 30, status: .safe, isLoading: false, isStale: false),
                ],
                iconStyle: style
            )
        }
    }
    .padding()
}
