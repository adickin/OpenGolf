import Foundation
import WatchConnectivity
import CoreLocation
import Observation

/// Manages the WatchConnectivity session on the iPhone side.
///
/// Sends a `RoundPayload` to the Watch when a round is started.
/// Receives score updates and hole-change messages from the Watch.
@MainActor
@Observable
final class PhoneSessionManager: NSObject {

    // MARK: - State

    private(set) var isWatchReachable = false

    /// Called on the main actor when the Watch sends a score update.
    var onScoreReceived: ((Int, Int, Int?) -> Void)?

    /// Called on the main actor when the Watch changes hole.
    var onHoleChanged: ((Int) -> Void)?

    /// Called on the main actor when the Watch signals the round is finished.
    var onRoundFinished: (() -> Void)?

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
            WCSession.default.transferUserInfo(message)
        }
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
        WCSession.default.sendMessage(message, replyHandler: nil) { error in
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
        WCSession.default.sendMessage(message, replyHandler: nil) { error in
            print("[PhoneSessionManager] sendHoleChange error: \(error)")
        }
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
        switch message["type"] as? String {
        case "score":
            guard let holeRef = message["holeRef"] as? Int,
                  let strokes  = message["strokes"]  as? Int
            else { return }
            let putts = message["putts"] as? Int
            Task { @MainActor in self.onScoreReceived?(holeRef, strokes, putts) }

        case "holeChange":
            guard let ref = message["holeRef"] as? Int else { return }
            Task { @MainActor in self.onHoleChanged?(ref) }

        case "roundFinish":
            Task { @MainActor in self.onRoundFinished?() }

        default:
            break
        }
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any]) {
        // Handle roundFinish delivered via transferUserInfo (offline delivery)
        if userInfo["type"] as? String == "roundFinish" {
            Task { @MainActor in self.onRoundFinished?() }
            return
        }
        guard userInfo["type"] as? String == "roundStart",
              let data    = userInfo["payload"] as? Data,
              let _       = try? JSONDecoder().decode(RoundPayload.self, from: data)
        else { return }
        // UserInfo delivery of roundStart — Watch handles this side
    }
}
