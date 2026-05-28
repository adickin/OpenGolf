import SwiftUI

struct CourseRowView: View {

    let course: GolfCourse
    let distance: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(course.name)
                .font(.headline)

            HStack(spacing: 8) {
                if let distance {
                    Label(distance, systemImage: "location")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let address = course.address {
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                if !course.holes.isEmpty {
                    Label("\(course.holes.count) holes", systemImage: "flag")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let op = course.courseOperator {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(op)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            let refs = course.sortedHoles.map(\.ref).sorted()
            let isPlayable = !refs.isEmpty && refs == Array(1...refs.count)
            if !isPlayable {
                Label(refs.isEmpty ? "No hole data" : "Incomplete holes",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}
