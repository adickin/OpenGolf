import SwiftUI

/// Compact popup shown when the recommended club badge is tapped —
/// the picked club's average distance plus its neighbors in the bag.
struct ClubDetailView: View {

    let recommendation: ClubBag.Recommendation

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text(recommendation.club.name)
                    .font(.system(size: 16, weight: .bold))
                Text("\(recommendation.club.averageDistanceYards) yds avg")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.yellow)

                Divider()

                if let longer = recommendation.longer {
                    neighborRow(label: "More distance", club: longer)
                }
                if let shorter = recommendation.shorter {
                    neighborRow(label: "Less distance", club: shorter)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }
    }

    private func neighborRow(label: String, club: Club) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text(club.name)
                    .font(.system(size: 11, weight: .medium))
                Text("\(club.averageDistanceYards) yds")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
