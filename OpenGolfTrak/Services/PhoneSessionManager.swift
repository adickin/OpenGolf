import Foundation
import WatchConnectivity
import Observation

/// Manages the WatchConnectivity session on the iPhone side.
///
/// Sends a `RoundPayload` to the Watch when a round is started.
/// Receives score updates from the Watch as the user enters them on their wrist.
@MainActor
@Observable
final class PhoneSessionManager: NSObject {

    // MARK: - State

    private(set) var isWatchReachable = false

    /// Called on the main actor when the Watch sends a score update.
    var onScoreReceived: ((Int, Int, Int?) -> Void)?

    // MARK: - Init

    override init() {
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

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("[PhoneSessionManager] sendMessage error: \(error)")
            }
        } else {
            // transferUserInfo guarantees delivery even when Watch is not immediately reachable
            WCSession.default.transferUserInfo(message)
        }
    }
}

// MARK: - WCSessionDelegate
// All WCSessionDelegate callbacks arrive on a background thread.
// Each method is nonisolated and hops to @MainActor via Task.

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

    // Required on iOS
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    /// Receives score updates sent from the Watch during a round.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard message["type"] as? String == "score",
              let holeRef = message["holeRef"] as? Int,
              let strokes  = message["strokes"]  as? Int
        else { return }
        let putts = message["putts"] as? Int
        Task { @MainActor in self.onScoreReceived?(holeRef, strokes, putts) }
    }
}
