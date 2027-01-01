import Testing
import UserNotifications
@testable import Keykode

@Suite
@MainActor
struct UserNotificationTransferPresenterTests {
    @Test func authorizedTransferAddsNotificationWithSummaryContent() async throws {
        let center = FakeUserNotificationCenter(status: .authorized)
        let presenter = UserNotificationTransferPresenter(center: center)
        #expect(center.delegate === presenter)

        await presenter.deliver(sampleCompletion)

        let request = try #require(center.addedRequests.first)
        #expect(center.addedRequests.count == 1)
        #expect(center.requestedOptions == nil)
        #expect(request.content.title == "Transfer Complete")
        #expect(request.content.body == sampleCompletion.notificationBody)
        #expect(request.trigger == nil)
    }

    @Test func notDeterminedRequestsPermissionBeforeAddingNotification() async {
        let center = FakeUserNotificationCenter(status: .notDetermined, requestResult: true)
        let presenter = UserNotificationTransferPresenter(center: center)

        await presenter.deliver(sampleCompletion)

        #expect(center.requestedOptions == [.alert, .sound])
        #expect(center.addedRequests.count == 1)
    }

    @Test func deniedPermissionRequestDoesNotAddNotification() async {
        let center = FakeUserNotificationCenter(status: .notDetermined, requestResult: false)
        let presenter = UserNotificationTransferPresenter(center: center)

        await presenter.deliver(sampleCompletion)

        #expect(center.requestedOptions == [.alert, .sound])
        #expect(center.addedRequests.isEmpty)
    }

    @Test func deniedAuthorizationDoesNotRequestOrAddNotification() async {
        let center = FakeUserNotificationCenter(status: .denied)
        let presenter = UserNotificationTransferPresenter(center: center)

        await presenter.deliver(sampleCompletion)

        #expect(center.requestedOptions == nil)
        #expect(center.addedRequests.isEmpty)
    }

    private var sampleCompletion: TransferCompletionSummary {
        TransferCompletionSummary(
            outcome: .completed,
            sourceNames: ["Card"],
            destinationNames: ["Backup"],
            fileCount: 2,
            byteCount: 1_000
        )
    }
}

@MainActor
private final class FakeUserNotificationCenter: UserNotificationCenterDelivering {
    private let status: UNAuthorizationStatus
    private let requestResult: Bool
    private(set) var requestedOptions: UNAuthorizationOptions?
    private(set) var addedRequests: [UNNotificationRequest] = []
    private(set) weak var delegate: UNUserNotificationCenterDelegate?

    init(status: UNAuthorizationStatus, requestResult: Bool = false) {
        self.status = status
        self.requestResult = requestResult
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization(options: UNAuthorizationOptions) async -> Bool {
        requestedOptions = options
        return requestResult
    }

    func add(_ request: UNNotificationRequest) async throws {
        addedRequests.append(request)
    }

    func setDelegate(_ delegate: UNUserNotificationCenterDelegate) {
        self.delegate = delegate
    }
}
