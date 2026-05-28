import Foundation
import WatchConnectivity
import CoreLocation

/// Manages the WatchConnectivity session on the Watch side.
///
/// The iPhone pushes a `RoundPayload` when the user starts a round.
/// The Watch sends scores back to the iPhone as they are entered.
/// Both sides send `holeChange` messages when the user advances holes.
@MainActor
final class WatchSessionManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published var receivedPayload: RoundPayload?
    @Published var isReachable: Bool = false
    /// The hole ref that is currently active — kept in sync with iPhone.
    @Published var currentHoleRef: Int?

#if DEBUG
    /// Fake GPS position pushed from the iPhone debug menu.
    /// When set, DistanceView uses this instead of real Watch GPS.
    @Published var debugFakeLocation: CLLocation?
#endif

    // MARK: - Callbacks

    /// Called on the main actor when the iPhone changes the active hole.
    var onHoleChanged: ((Int) -> Void)?

    // MARK: - Init

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send score to iPhone

    func sendScore(holeRef: Int, strokes: Int, putts: Int?) {
        var message: [String: Any] = [
            "type": "score",
            "holeRef": holeRef,
            "strokes": strokes,
        ]
        if let putts { message["putts"] = putts }

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("[WatchSessionManager] sendScore error: \(error)")
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    // MARK: - Send round finish to iPhone

    func sendRoundFinish() {
        let message: [String: Any] = ["type": "roundFinish"]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in }
        }
        // Always queue via transferUserInfo — delivers when connection restores
        WCSession.default.transferUserInfo(message)
    }

    // MARK: - Send hole change to iPhone

    func sendHoleChange(_ holeRef: Int) {
        currentHoleRef = holeRef  // optimistic local update
        let message: [String: Any] = ["type": "holeChange", "holeRef": holeRef]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("[WatchSessionManager] sendHoleChange error: \(error)")
            }
        }
    }
}

// MARK: - WCSessionDelegate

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

    /// Receives messages from iPhone (roundStart, holeChange).
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        switch message["type"] as? String {
        case "roundStart":
            guard let data    = message["payload"] as? Data,
                  let payload = try? JSONDecoder().decode(RoundPayload.self, from: data)
            else { return }
            Task { @MainActor in
                self.receivedPayload = payload
                self.currentHoleRef = payload.holes.first?.ref
            }

        case "holeChange":
            guard let ref = message["holeRef"] as? Int else { return }
            Task { @MainActor in
                self.currentHoleRef = ref
                self.onHoleChanged?(ref)
            }

#if DEBUG
        case "debugGPS":
            if let lat = message["lat"] as? Double,
               let lon = message["lon"] as? Double {
                let loc = CLLocation(latitude: lat, longitude: lon)
                Task { @MainActor in self.debugFakeLocation = loc }
            } else {
                Task { @MainActor in self.debugFakeLocation = nil }
            }
#endif

        default:
            break
        }
    }

    /// Receives round payload delivered via transferUserInfo (background delivery).
    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any]) {
        guard userInfo["type"] as? String == "roundStart",
              let data    = userInfo["payload"] as? Data,
              let payload = try? JSONDecoder().decode(RoundPayload.self, from: data)
        else { return }
        Task { @MainActor in
            self.receivedPayload = payload
            self.currentHoleRef = payload.holes.first?.ref
        }
    }
}
