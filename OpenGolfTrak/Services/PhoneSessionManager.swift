import Foundation
import WatchConnectivity
import CoreLocation
import SwiftData
import Observation

/// Manages the WatchConnectivity session on the iPhone side.
///
/// Sends a `RoundPayload` to the Watch when a round is started.
/// Receives score updates and hole-change messages from the Watch.
///
/// **Durability:** score and round-finish messages are persisted to SwiftData
/// *here*, at app scope, the moment they arrive — independent of whether any
/// view is on screen. This is what makes a round survive the phone app being
/// jettisoned and relaunched in the background to deliver queued Watch messages.
/// The `on…` callbacks are for *live UI* reactions only, never for persistence.
@MainActor
@Observable
final class PhoneSessionManager: NSObject {

    // MARK: - State

    private(set) var isWatchReachable = false

    /// Live-UI hook: Watch sent a score. Persistence already happened — use this
    /// only to refresh in-memory/view state if a round UI is currently visible.
    var onScoreReceived: ((Int, Int, Int?) -> Void)?

    /// Live-UI hook: Watch changed hole.
    var onHoleChanged: ((Int) -> Void)?

    /// Live-UI hook: Watch finished the round. Persistence already happened —
    /// use this only to flip the on-screen RoundSession to its finished state.
    var onRoundFinished: (() -> Void)?

    // MARK: - Persistence

    private let modelContainer: ModelContainer
    /// Shared main-actor context — same instance the views use, so edits made here
    /// are reflected live in any visible round UI.
    private var context: ModelContext { modelContainer.mainContext }

    // MARK: - Init

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send round to Watch

    func sendRoundToWatch(_ payload: RoundPayload) {
        guard WCSession.isSupported(),
              WCSession.default.activationState == .activated,
              WCSession.default.isPaired,
              WCSession.default.isWatchAppInstalled
        else { return }

        guard let data = try? JSONEncoder().encode(payload) else { return }
        let message: [String: Any] = ["type": "roundStart", "payload": data]

        // sendMessage for immediate delivery if Watch is reachable,
        // transferUserInfo always so the payload survives Watch app termination
        // and is delivered when the app relaunches (e.g. after tapping the notification).
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable error in
                print("[PhoneSessionManager] sendMessage error: \(error)")
            }
        }
        WCSession.default.transferUserInfo(message)
    }

    // MARK: - Debug GPS (DEBUG builds only)

#if DEBUG
    /// Sends a fake GPS coordinate to the Watch so it can mirror the debug position.
    /// Pass `nil` to clear the fake location on the Watch.
    func sendDebugLocation(_ coordinate: CLLocationCoordinate2D?) {
        guard WCSession.default.isReachable else { return }
        var message: [String: Any] = ["type": "debugGPS"]
        if let coord = coordinate {
            message["lat"] = coord.latitude
            message["lon"] = coord.longitude
        }
        WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable error in
            print("[PhoneSessionManager] sendDebugLocation error: \(error)")
        }
    }
#endif

    // MARK: - Send hole change to Watch

    func sendHoleChange(_ holeRef: Int) {
        guard WCSession.isSupported(),
              WCSession.default.activationState == .activated,
              WCSession.default.isReachable
        else { return }
        let message: [String: Any] = ["type": "holeChange", "holeRef": holeRef]
        WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable error in
            print("[PhoneSessionManager] sendHoleChange error: \(error)")
        }
    }

    // MARK: - Durable message handling (persists regardless of view state)

    /// Resolve the round a Watch message belongs to.
    /// Prefers an exact match on the round's id (threaded through from the Watch);
    /// falls back to the most recently started unfinished round if the id is
    /// missing or no longer in the store.
    private func resolveRound(id: UUID?) -> Round? {
        if let id {
            var byId = FetchDescriptor<Round>(predicate: #Predicate { $0.id == id })
            byId.fetchLimit = 1
            if let match = try? context.fetch(byId).first { return match }
        }
        var newest = FetchDescriptor<Round>(
            predicate: #Predicate { $0.completedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        newest.fetchLimit = 1
        return try? context.fetch(newest).first
    }

    /// Upsert a Watch-entered score into the round and save immediately.
    func handleScore(roundId: UUID?, holeRef: Int, strokes: Int, putts: Int?) {
        if let round = resolveRound(id: roundId),
           let hole = round.course?.sortedHoles.first(where: { $0.ref == holeRef }) {
            if let existing = round.score(for: hole) {
                existing.strokes    = strokes
                existing.putts      = putts
                existing.recordedAt = .now
            } else {
                let score = HoleScore(hole: hole, round: round, strokes: strokes, putts: putts)
                context.insert(score)
                round.scores.append(score)
            }
            try? context.save()
        }
        onScoreReceived?(holeRef, strokes, putts)
    }

    /// Mark the round finished and save immediately.
    func handleRoundFinish(roundId: UUID?) {
        if let round = resolveRound(id: roundId), round.completedAt == nil {
            round.completedAt = .now
            try? context.save()
        }
        onRoundFinished?()
    }
}

// MARK: - WCSessionDelegate

extension PhoneSessionManager: WCSessionDelegate {

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let reachable = session.isReachable
        Task { @MainActor in self.isWatchReachable = reachable }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in self.isWatchReachable = reachable }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any]) {
        handle(userInfo)
    }

    /// Shared handler — score/roundFinish arrive via either sendMessage (reachable)
    /// or transferUserInfo (queued), so both delegate paths route through here.
    nonisolated private func handle(_ payload: [String: Any]) {
        let roundId = (payload["roundId"] as? String).flatMap(UUID.init(uuidString:))
        switch payload["type"] as? String {
        case "score":
            guard let holeRef = payload["holeRef"] as? Int,
                  let strokes  = payload["strokes"]  as? Int
            else { return }
            let putts = payload["putts"] as? Int
            Task { @MainActor in
                self.handleScore(roundId: roundId, holeRef: holeRef, strokes: strokes, putts: putts)
            }

        case "holeChange":
            guard let ref = payload["holeRef"] as? Int else { return }
            Task { @MainActor in self.onHoleChanged?(ref) }

        case "roundFinish":
            Task { @MainActor in self.handleRoundFinish(roundId: roundId) }

        default:
            break
        }
    }
}
