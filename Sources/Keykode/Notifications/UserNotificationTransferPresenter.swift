import Foundation
import UserNotifications

@MainActor
protocol TransferNotificationPresenting: AnyObject {
    func notifyTransferCompleted(_ completion: TransferCompletionSummary)
}

@MainActor
protocol UserNotificationCenterDelivering: AnyObject {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func setDelegate(_ delegate: UNUserNotificationCenterDelegate)
}

@MainActor
final class SystemUserNotificationCenter: UserNotificationCenterDelivering {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization(options: UNAuthorizationOptions) async -> Bool {
        (try? await center.requestAuthorization(options: options)) ?? false
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func setDelegate(_ delegate: UNUserNotificationCenterDelegate) {
        center.delegate = delegate
    }
}

@MainActor
final class UserNotificationTransferPresenter: NSObject, TransferNotificationPresenting, UNUserNotificationCenterDelegate {
    private let center: any UserNotificationCenterDelivering

    init(center: any UserNotificationCenterDelivering = SystemUserNotificationCenter()) {
        self.center = center
        super.init()
        center.setDelegate(self)
    }

    func notifyTransferCompleted(_ completion: TransferCompletionSummary) {
        Task { @MainActor [weak self] in
            await self?.deliver(completion)
        }
    }

    func deliver(_ completion: TransferCompletionSummary) async {
        let content = UNMutableNotificationContent()
        content.title = completion.notificationTitle
        content.body = completion.notificationBody
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "transfer-completion-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        switch await center.authorizationStatus() {
        case .notDetermined:
            let granted = await center.requestAuthorization(options: [.alert, .sound])
            guard granted else { return }
        case .authorized, .provisional, .ephemeral:
            break
        case .denied:
            return
        @unknown default:
            return
        }
        try? await center.add(request)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
