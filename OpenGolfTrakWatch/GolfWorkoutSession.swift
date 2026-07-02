import Foundation
import HealthKit
import WatchKit

/// Manages an HKWorkoutSession during an active golf round.
///
/// Benefits over WKExtendedRuntimeSession:
/// - No 30-minute background limit — runs for the full round
/// - Wrist raise returns directly to this app while a session is active
/// - Saves the round as a Golf workout in Health.app
@MainActor
final class GolfWorkoutSession: NSObject, ObservableObject {

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    // MARK: - Public API

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [.workoutType()]
        let read: Set<HKObjectType> = [
            .workoutType(),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.distanceWalkingRunning),
        ]
        try? await healthStore.requestAuthorization(toShare: share, read: read)
    }

    func begin() {
        guard session == nil else { return }
        Task { await startSession() }
    }

    // MARK: - Private

    private func startSession() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }

        // HKWorkoutSession.startActivity must be called from the foreground.
        // If the payload arrived while the wrist was down, bail out here —
        // OpenGolfTrakWatchApp retries begin() when scenePhase becomes .active.
        guard WKApplication.shared().applicationState == .active else { return }

        await requestAuthorization()

        // Re-check after the await; begin() could have been called twice.
        guard session == nil else { return }

        let config = HKWorkoutConfiguration()
        config.activityType = .golf
        config.locationType = .outdoor

        guard let s = try? HKWorkoutSession(healthStore: healthStore, configuration: config)
        else { return }

        let b = s.associatedWorkoutBuilder()
        b.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
        s.delegate = self
        b.delegate = self
        session = s
        builder = b

        s.startActivity(with: .now)
        b.beginCollection(withStart: .now) { @Sendable _, _ in }
    }

    func end() {
        Task { await finish() }
    }

    private func finish() async {
        guard let s = session, let b = builder else { return }
        // Nil out first to prevent double-end if called again before callbacks fire
        session = nil
        builder = nil

        s.end()

        await withCheckedContinuation { cont in
            b.endCollection(withEnd: .now) { @Sendable _, _ in cont.resume() }
        }
        await withCheckedContinuation { cont in
            b.finishWorkout { @Sendable _, error in
                if let error { print("[GolfWorkoutSession] save error: \(error)") }
                cont.resume()
            }
        }
    }
}

// MARK: - HKWorkoutSessionDelegate

extension GolfWorkoutSession: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState,
                                    date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didFailWithError error: Error) {
        print("[GolfWorkoutSession] session error: \(error)")
    }
}

// MARK: - HKLiveWorkoutBuilderDelegate

extension GolfWorkoutSession: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                                    didCollectDataOf collectedTypes: Set<HKSampleType>) {}

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
