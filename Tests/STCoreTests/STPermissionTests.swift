//
//  STPermissionTests.swift
//  STCoreTests
//

import Foundation
import Testing
@testable import STBaseProject

// MARK: - 状态

@Suite("权限状态")
struct STPermissionStatusTests {

    @Test("isGranted 覆盖全部状态")
    func isGrantedMatrix() {
        #expect(STPermissionStatus.authorized.isGranted)
        #expect(STPermissionStatus.limited.isGranted)
        #expect(STPermissionStatus.provisional.isGranted)
        #expect(!STPermissionStatus.notDetermined.isGranted)
        #expect(!STPermissionStatus.denied.isGranted)
        #expect(!STPermissionStatus.restricted.isGranted)
    }
}

// MARK: - 错误

@Suite("权限错误")
struct STPermissionErrorTests {

    @Test("错误描述包含关键信息")
    func errorDescription() {
        #expect(STPermissionError.notRegistered(.camera).errorDescription == "权限未注册: camera")
        #expect(
            STPermissionError.missingUsageDescription("NSCameraUsageDescription").errorDescription
                == "Info.plist 缺少用途描述: NSCameraUsageDescription"
        )
    }

    @Test("归一为统一错误")
    func mapsToUnifiedError() {
        let notRegistered = STPermissionError.notRegistered(.tracking).stError
        #expect(notRegistered.domain == .permission)
        #expect(notRegistered.code == 0)
        #expect(notRegistered.message == STPermissionError.notRegistered(.tracking).localizedDescription)

        let missing = STPermissionError.missingUsageDescription("NSContactsUsageDescription").stError
        #expect(missing.domain == .permission)
        #expect(missing.code == 1)
    }

    @Test("相同错误相等")
    func equatable() {
        #expect(STPermissionError.notRegistered(.camera) == STPermissionError.notRegistered(.camera))
        #expect(STPermissionError.notRegistered(.camera) != STPermissionError.notRegistered(.microphone))
    }
}

// MARK: - Info.plist 检查

@Suite("Info.plist 用途描述检查")
struct STPermissionInfoPlistTests {

    @Test("未声明的键返回 false")
    func undeclaredKey() {
        #expect(!STPermissionInfoPlist.isDeclared("STPermissionTest.nonexistent"))
    }
}

// MARK: - 注册中心

@Suite("权限中心")
@MainActor
struct STPermissionCenterTests {

    @Test("注册后可查询实例与已注册种类")
    func register() {
        let center = STPermissionCenter()
        let camera = FakePermission(kind: .camera)
        center.register(camera)

        #expect(center.permission(for: .camera) === camera)
        #expect(center.registeredKinds == [.camera])
        #expect(center.permission(for: .microphone) == nil)
    }

    @Test("已注册种类按 rawValue 排序")
    func registeredKindsAreSorted() {
        let center = STPermissionCenter()
        center.register(FakePermission(kind: .tracking))
        center.register(FakePermission(kind: .camera))
        center.register(FakePermission(kind: .microphone))

        #expect(center.registeredKinds == [.camera, .microphone, .tracking])
    }

    @Test("同种类重复注册以后者为准")
    func replaceRegistration() {
        let center = STPermissionCenter()
        let first = FakePermission(kind: .camera)
        let second = FakePermission(kind: .camera)
        center.register(first)
        center.register(second)

        #expect(center.permission(for: .camera) === second)
        #expect(center.registeredKinds.count == 1)
    }

    @Test("注销与清空")
    func unregisterAndRemoveAll() {
        let center = STPermissionCenter()
        center.register(FakePermission(kind: .camera))
        center.register(FakePermission(kind: .notifications))

        center.unregister(.camera)
        #expect(center.permission(for: .camera) == nil)
        #expect(center.registeredKinds == [.notifications])

        center.removeAll()
        #expect(center.registeredKinds.isEmpty)
    }

    @Test("查询未注册权限的状态与申请都会抛错")
    func unregisteredThrows() async {
        let center = STPermissionCenter()

        await #expect(throws: STPermissionError.notRegistered(.camera)) {
            _ = try await center.status(for: .camera)
        }
        await #expect(throws: STPermissionError.notRegistered(.camera)) {
            _ = try await center.request(.camera)
        }
        await #expect(throws: STPermissionError.notRegistered(.camera)) {
            _ = try await center.isGranted(.camera)
        }
    }

    @Test("查询状态不触发申请")
    func statusDoesNotRequest() async throws {
        let center = STPermissionCenter()
        let camera = FakePermission(kind: .camera, status: .authorized)
        center.register(camera)

        let status = try await center.status(for: .camera)

        #expect(status == .authorized)
        #expect(camera.requestCount == 0)
    }

    @Test("缺少用途描述时申请被拦截且不触碰系统能力")
    func missingUsageDescriptionBlocksRequest() async {
        let center = STPermissionCenter()
        let camera = FakePermission(kind: .camera, requiredInfoPlistKeys: ["STPermissionTest.usageDescription"])
        center.register(camera)

        await #expect(throws: STPermissionError.missingUsageDescription("STPermissionTest.usageDescription")) {
            _ = try await center.request(.camera)
        }
        #expect(camera.requestCount == 0)
    }

    @Test("无需用途描述时直接申请并返回最终状态")
    func requestWithoutPlistKeys() async throws {
        let center = STPermissionCenter()
        let notifications = FakePermission(kind: .notifications, requestResult: .authorized)
        center.register(notifications)

        let status = try await center.request(.notifications)

        #expect(status == .authorized)
        #expect(notifications.requestCount == 1)
    }

    @Test("isGranted 跟随状态")
    func isGranted() async throws {
        let center = STPermissionCenter()
        let camera = FakePermission(kind: .camera, status: .limited)
        center.register(camera)

        #expect(try await center.isGranted(.camera))

        camera.statusValue = .denied
        #expect(try await center.isGranted(.camera) == false)
    }
}

// MARK: - 测试替身

@MainActor
private final class FakePermission: STPermission {

    let kind: STPermissionKind
    let requiredInfoPlistKeys: [String]
    var statusValue: STPermissionStatus
    var requestResult: STPermissionStatus
    private(set) var requestCount = 0

    init(
        kind: STPermissionKind,
        requiredInfoPlistKeys: [String] = [],
        status: STPermissionStatus = .notDetermined,
        requestResult: STPermissionStatus = .authorized
    ) {
        self.kind = kind
        self.requiredInfoPlistKeys = requiredInfoPlistKeys
        self.statusValue = status
        self.requestResult = requestResult
    }

    func status() async -> STPermissionStatus {
        statusValue
    }

    func request() async -> STPermissionStatus {
        requestCount += 1
        statusValue = requestResult
        return requestResult
    }
}
