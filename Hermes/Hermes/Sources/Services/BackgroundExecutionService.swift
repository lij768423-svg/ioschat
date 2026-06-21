import UIKit

@MainActor
final class BackgroundExecutionService {
    static let shared = BackgroundExecutionService()
    private var taskID: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        end()
        taskID = UIApplication.shared.beginBackgroundTask(withName: "HermesStreaming") { [weak self] in
            Task { @MainActor in self?.end() }
        }
    }

    func end() {
        guard taskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(taskID)
        taskID = .invalid
    }
}
