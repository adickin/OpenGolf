import Foundation
import WatchConnectivity
import CoreLocation
import UserNotifications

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
        UNUserNotificationCenter.current().delegate = self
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
        if let roundId = receivedPayload?.roundId { message["roundId"] = roundId.uuidString }

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable error in
                print("[WatchSessionManager] sendScore error: \(error)")
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    // MARK: - Send round finish to iPhone

    func sendRoundFinish() {
        var message: [String: Any] = ["type": "roundFinish"]
        if let roundId = receivedPayload?.roundId { message["roundId"] = roundId.uuidString }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable _ in }
        } else {
            // Queue for delivery when connection restores
            WCSession.default.transferUserInfo(message)
        }
    }

    // MARK: - Send hole change to iPhone

    func sendHoleChange(_ holeRef: Int) {
        currentHoleRef = holeRef  // optimistic local update
        let message: [String: Any] = ["type": "holeChange", "holeRef": holeRef]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { @Sendable error in
                print("[WatchSessionManager] sendHoleChange error: \(error)")
            }
        }
    }

    // MARK: - Round start notification

    private func notifyRoundStarted(courseName: String) {
        let content = UNMutableNotificationContent()
        content.title = "Round Started"
        content.body = "\(courseName) — tap to open"
        content.sound = .default
        // Small delay so the notification clears before the app could open
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "roundStart", content: content, trigger: trigger)
        // Cancel any pending duplicate before scheduling
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["roundStart"])
        UNUserNotificationCenter.current().add(request) { @Sendable error in
            if let error { print("[WatchSessionManager] notification error: \(error)") }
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
                self.notifyRoundStarted(courseName: payload.courseName)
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
            self.notifyRoundStarted(courseName: payload.courseName)
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension WatchSessionManager: UNUserNotificationCenterDelegate {
    /// Suppress the banner if the Watch app is already in the foreground —
    /// the user can already see the round, so the notification adds no value.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([])
    }
}
