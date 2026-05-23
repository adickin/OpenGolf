import SwiftUI

/// Phase 4 — placeholder until Watch score entry is implemented.
struct ScoreEntryView: View {
    let holeRef: Int
    let par: Int?

    @State private var strokes: Int = 0
    var onConfirm: (Int) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 8) {
            Text("Hole \(holeRef)")
                .font(.headline)
            if let par { Text("Par \(par)").font(.caption).foregroundStyle(.secondary) }

            HStack {
                Button { if strokes > 1 { strokes -= 1 } } label: {
                    Image(systemName: "minus.circle")
                }
                Text("\(strokes)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .frame(minWidth: 50)
                Button { strokes += 1 } label: {
                    Image(systemName: "plus.circle")
                }
            }

            Button("Done") { onConfirm(strokes) }
                .buttonStyle(.borderedProminent)
        }
        .onAppear { strokes = par ?? 4 }
    }
}

#Preview {
    ScoreEntryView(holeRef: 1, par: 4)
}
