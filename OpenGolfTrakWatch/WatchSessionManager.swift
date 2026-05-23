import Foundation
import WatchConnectivity

/// Manages the WatchConnectivity session on the Watch side.
///
/// The iPhone pushes a `RoundPayload` when the user starts a round.
/// The Watch sends scores back to the iPhone as they are entered.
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
        guard WCSession.default.isReachable else {
            // Queue for later — TODO: use transferUserInfo for guaranteed delivery
            return
        }
        var message: [String: Any] = [
            "type": "score",
            "holeRef": holeRef,
            "strokes": strokes,
        ]
        if let putts { message["putts"] = putts }
        WCSession.default.sendMessage(message, replyHandler: nil, errorHandler: { error in
            print("[WatchSessionManager] sendScore error: \(error)")
        })
    }
}

// MARK: - WCSessionDelegate

extension WatchSessionManager: WCSessionDelegate {

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
        }
    }

    /// Receives the round payload pushed from the iPhone when a round is started.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard message["type"] as? String == "roundStart",
              let data = message["payload"] as? Data,
              let payload = try? JSONDecoder().decode(RoundPayload.self, from: data)
        else { return }

        DispatchQueue.main.async {
            self.receivedPayload = payload
        }
    }
}

// MARK: - Round payload (sent iPhone → Watch at round start)

/// Lightweight, Codable representation of the course data needed by the Watch.
/// Sent once at round start via WatchConnectivity; held in memory for the round.
struct RoundPayload: Codable {
    let roundId: UUID
    let courseName: String
    let holes: [HolePayload]
}

struct HolePayload: Codable {
    let ref: Int
    let par: Int?
    let handicap: Int?
    let greenLat: Double
    let greenLon: Double
}
