import Foundation
import WatchConnectivity

/// Manages the WatchConnectivity session on the Watch side.
///
/// The iPhone pushes a `RoundPayload` when the user starts a round.
/// The Watch sends scores back to the iPhone as they are entered.
@MainActor
final class WatchSessionManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published var receivedPayload: RoundPayload?
    @Published var isReachable: Bool = false

    // MARK: - Init

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send score to iPhone

    func sendScore(holeRef: Int, strokes: Int, putts: Int?) {
        guard WCSession.default.isReachable else { return }
        var message: [String: Any] = [
            "type": "score",
            "holeRef": holeRef,
            "strokes": strokes,
        ]
        if let putts { message["putts"] = putts }
        WCSession.default.sendMessage(message, replyHandler: nil) { error in
            print("[WatchSessionManager] sendScore error: \(error)")
        }
    }
}

// MARK: - WCSessionDelegate
// All WCSessionDelegate callbacks arrive on a background thread.
// Each method is nonisolated and hops to @MainActor via Task.

extension WatchSessionManager: WCSessionDelegate {

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let reachable = session.isReachable
        Task { @MainActor in self.isReachable = reachable }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in self.isReachable = reachable }
    }

    /// Receives the round payload pushed from the iPhone when a round is started.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard message["type"] as? String == "roundStart",
              let data    = message["payload"] as? Data,
              let payload = try? JSONDecoder().decode(RoundPayload.self, from: data)
        else { return }
        Task { @MainActor in self.receivedPayload = payload }
    }

    /// Receives round payload delivered via transferUserInfo (when Watch wasn't reachable at send time).
    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any]) {
        guard userInfo["type"] as? String == "roundStart",
              let data    = userInfo["payload"] as? Data,
              let payload = try? JSONDecoder().decode(RoundPayload.self, from: data)
        else { return }
        Task { @MainActor in self.receivedPayload = payload }
    }
}

// RoundPayload and HolePayload are defined in Shared/RoundPayload.swift
// and compiled into both targets via project.yml.
