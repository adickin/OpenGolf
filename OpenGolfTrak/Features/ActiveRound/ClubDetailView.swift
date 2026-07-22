import SwiftUI

/// Popup shown when the recommended club badge is tapped —
/// the picked club's average distance plus its neighbors in the bag.
struct ClubDetailView: View {

    let recommendation: ClubBag.Recommendation

    var body: some View {
        VStack(spacing: 16) {
            Capsule()
                .fill(Color(.tertiaryLabel))
                .frame(width: 36, height: 5)
                .padding(.top, 8)

            VStack(spacing: 4) {
                Text(recommendation.club.name)
                    .font(.title2.bold())
                Text("\(recommendation.club.averageDistanceYards) yds average")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            Divider()

            VStack(spacing: 10) {
                if let longer = recommendation.longer {
                    neighborRow(label: "More distance", club: longer)
                }
                if let shorter = recommendation.shorter {
                    neighborRow(label: "Less distance", club: shorter)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private func neighborRow(label: String, club: Club) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(club.name)
                    .font(.body.weight(.medium))
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(club.averageDistanceYards) yds")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }
}
