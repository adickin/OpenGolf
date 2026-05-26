import SwiftUI

/// Watch score entry — shown before advancing to the next hole.
/// Strokes are required; putts are optional.
struct ScoreEntryView: View {

    let holeRef: Int
    let par: Int?
    /// Called with (strokes, putts?) when the user confirms.
    var onConfirm: (Int, Int?) -> Void = { _, _ in }

    @State private var strokes: Int
    @State private var putts: Int = 2
    @State private var trackPutts = false

    init(holeRef: Int, par: Int?, onConfirm: @escaping (Int, Int?) -> Void = { _, _ in }) {
        self.holeRef = holeRef
        self.par = par
        self.onConfirm = onConfirm
        _strokes = State(initialValue: par ?? 4)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {

                // Header
                VStack(spacing: 2) {
                    Text("Hole \(holeRef)")
                        .font(.headline)
                    if let par {
                        Text("Par \(par)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                // Strokes stepper
                VStack(spacing: 4) {
                    Text("Strokes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        Button {
                            if strokes > 1 { strokes -= 1 }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(strokes > 1 ? .blue : .secondary)
                        }
                        .buttonStyle(.plain)

                        Text("\(strokes)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .frame(minWidth: 44)
                            .contentTransition(.numericText())
                            .animation(.spring(duration: 0.2), value: strokes)

                        Button {
                            if strokes < 15 { strokes += 1 }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.plain)
                    }

                    // To-par label
                    if let par {
                        let diff = strokes - par
                        Text(toParLabel(diff))
                            .font(.caption2)
                            .foregroundStyle(toParColor(diff))
                    }
                }

                Divider()

                // Putts toggle
                if trackPutts {
                    VStack(spacing: 4) {
                        HStack {
                            Text("Putts")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                trackPutts = false
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                        }
                        HStack(spacing: 12) {
                            Button {
                                if putts > 0 { putts -= 1 }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(putts > 0 ? .blue : .secondary)
                            }
                            .buttonStyle(.plain)

                            Text("\(putts)")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .frame(minWidth: 32)
                                .contentTransition(.numericText())
                                .animation(.spring(duration: 0.2), value: putts)

                            Button {
                                if putts < 10 { putts += 1 }
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Button {
                        trackPutts = true
                    } label: {
                        Label("Add Putts", systemImage: "plus")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                // Confirm
                Button {
                    onConfirm(strokes, trackPutts ? putts : nil)
                } label: {
                    Text("Save & Next")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Score")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Helpers

    private func toParLabel(_ diff: Int) -> String {
        switch diff {
        case ..<(-2): return "Albatross 🦅🦅"
        case -2:      return "Eagle 🦅"
        case -1:      return "Birdie 🐦"
        case  0:      return "Par"
        case  1:      return "Bogey"
        case  2:      return "Double"
        default:      return "+\(diff)"
        }
    }

    private func toParColor(_ diff: Int) -> Color {
        switch diff {
        case ..<(-1): return .yellow
        case -1:      return .green
        case  0:      return .primary
        case  1:      return .secondary
        default:      return .red
        }
    }
}

#Preview {
    NavigationStack {
        ScoreEntryView(holeRef: 4, par: 4)
    }
}
