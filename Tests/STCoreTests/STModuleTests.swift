//
//  STModuleTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STBootstrapTests: XCTestCase {

    // MARK: - 顺序与阶段

    func testModulesStartInPriorityOrder() async throws {
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer())
        try bootstrap.register(TestModule(identifier: "late", priority: 10, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "early", priority: -1, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "middle", priority: 0, recorder: recorder))

        try await bootstrap.start()

        XCTAssertEqual(
            recorder.events,
            [
                "register:late", "register:early", "register:middle",
                "start:early", "start:middle", "start:late"
            ]
        )
    }

    func testSamePriorityKeepsRegistrationOrder() async throws {
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer())
        for name in ["first", "second", "third"] {
            try bootstrap.register(TestModule(identifier: name, recorder: recorder))
        }

        try await bootstrap.start()

        XCTAssertEqual(
            recorder.events.filter { $0.hasPrefix("start:") },
            ["start:first", "start:second", "start:third"]
        )
    }

    func testAllRegistrationsRunBeforeAnyStart() async throws {
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer())
        try bootstrap.register(TestModule(identifier: "a", priority: 5, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "b", priority: 0, recorder: recorder))

        try await bootstrap.start()

        XCTAssertEqual(Array(recorder.events.prefix(2)), ["register:a", "register:b"])
    }

    // MARK: - 依赖解析

    func testModuleCanResolveDependencyFromEarlierModule() async throws {
        let container = STContainer()
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: container)
        try bootstrap.register(ServiceProvidingModule(recorder: recorder))
        try bootstrap.register(ServiceConsumingModule(recorder: recorder))

        try await bootstrap.start()

        XCTAssertEqual(recorder.events, ["register:provider", "register:consumer", "consumer:config"])
    }

    // MARK: - 注册

    func testDuplicateIdentifierThrows() throws {
        let bootstrap = STBootstrap(container: STContainer())
        let recorder = EventRecorder()
        try bootstrap.register(TestModule(identifier: "dup", recorder: recorder))

        XCTAssertThrowsError(try bootstrap.register(TestModule(identifier: "dup", recorder: recorder))) { error in
            guard case .duplicateModule(let identifier) = error as? STBootstrapError else {
                return XCTFail("应抛出 duplicateModule，实际为 \(error)")
            }
            XCTAssertEqual(identifier, "dup")
        }
        XCTAssertEqual(bootstrap.registeredIdentifiers, ["dup"])
    }

    // MARK: - 失败策略

    func testFailFastStopsStartedModulesAndSkipsRemaining() async throws {
        struct ModuleError: Error {}
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer(), failurePolicy: .failFast)
        try bootstrap.register(TestModule(identifier: "a", priority: 0, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "b", priority: 1, recorder: recorder, error: ModuleError()))
        try bootstrap.register(TestModule(identifier: "c", priority: 2, recorder: recorder))

        do {
            try await bootstrap.start()
            XCTFail("应抛出启动错误")
        } catch {
            guard case .moduleFailed(let failure) = error as? STBootstrapError else {
                return XCTFail("应抛出 moduleFailed，实际为 \(error)")
            }
            XCTAssertEqual(failure.identifier, "b")
        }

        XCTAssertEqual(recorder.events.filter { $0.hasPrefix("start:") }, ["start:a", "start:b"])
        XCTAssertEqual(recorder.events.filter { $0.hasPrefix("stop:") }, ["stop:a"])
        assertState(bootstrap, is: .failed)
    }

    func testContinuePolicyCollectsAllFailures() async throws {
        struct ModuleError: Error {}
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer(), failurePolicy: .continue)
        try bootstrap.register(TestModule(identifier: "a", priority: 0, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "b", priority: 1, recorder: recorder, error: ModuleError()))
        try bootstrap.register(TestModule(identifier: "c", priority: 2, recorder: recorder))
        try bootstrap.register(TestModule(identifier: "d", priority: 3, recorder: recorder, error: ModuleError()))

        do {
            try await bootstrap.start()
            XCTFail("应抛出启动错误")
        } catch {
            guard case .modulesFailed(let failures) = error as? STBootstrapError else {
                return XCTFail("应抛出 modulesFailed，实际为 \(error)")
            }
            XCTAssertEqual(failures.map(\.identifier), ["b", "d"])
        }

        // continue 策略不回滚，已成功的模块保持运行，失败的模块不调用 stop。
        XCTAssertEqual(
            recorder.events.filter { $0.hasPrefix("start:") },
            ["start:a", "start:b", "start:c", "start:d"]
        )
        XCTAssertTrue(recorder.events.filter { $0.hasPrefix("stop:") }.isEmpty)
        assertState(bootstrap, is: .failed)
    }

    // MARK: - 状态与幂等

    func testStartIsIdempotent() async throws {
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer())
        try bootstrap.register(TestModule(identifier: "a", recorder: recorder))

        try await bootstrap.start()
        try await bootstrap.start()

        XCTAssertEqual(recorder.events.filter { $0.hasPrefix("start:") }, ["start:a"])
        assertState(bootstrap, is: .started)
    }

    func testConcurrentAndLaterStartsShareFailure() async throws {
        struct ModuleError: Error {}
        let recorder = EventRecorder()
        let bootstrap = STBootstrap(container: STContainer())
        try bootstrap.register(TestModule(identifier: "a", recorder: recorder, error: ModuleError()))

        let first = Task { try await bootstrap.start() }
        let second = Task { try await bootstrap.start() }
        for task in [first, second] {
            guard case .failure(let error) = await task.result,
                  case .moduleFailed(let failure) = error as? STBootstrapError else {
                return XCTFail("所有启动调用都应收到模块失败")
            }
            XCTAssertEqual(failure.identifier, "a")
        }

        do {
            try await bootstrap.start()
            XCTFail("启动失败应在后续调用中继续抛出")
        } catch {
            guard case .moduleFailed = error as? STBootstrapError else {
                return XCTFail("应抛出 moduleFailed，实际为 \(error)")
            }
        }

        XCTAssertEqual(recorder.events.filter { $0 == "start:a" }, ["start:a"])
        XCTAssertThrowsError(try bootstrap.register(TestModule(identifier: "b", recorder: recorder))) {
            guard case .registrationClosed = $0 as? STBootstrapError else {
                return XCTFail("应抛出 registrationClosed，实际为 \($0)")
            }
        }
    }

    func testStartWithoutModulesSucceeds() async throws {
        let bootstrap = STBootstrap(container: STContainer())
        try await bootstrap.start()
        assertState(bootstrap, is: .started)
    }

    func testInitialStateIsIdle() {
        let bootstrap = STBootstrap(container: STContainer())
        assertState(bootstrap, is: .idle)
    }

    // MARK: - 协议默认实现

    func testDefaultIdentifierAndPriority() {
        let module = PlainModule()
        XCTAssertEqual(module.identifier, String(describing: PlainModule.self))
        XCTAssertEqual(module.priority, 0)
    }

    // MARK: - 错误归一

    func testBootstrapErrorMapsToUnifiedError() {
        let failure = STModuleFailure(identifier: "a", message: "boom")

        XCTAssertEqual(STBootstrapError.duplicateModule("a").stError.domain, .module)
        XCTAssertEqual(STBootstrapError.duplicateModule("a").stError.code, 0)
        XCTAssertEqual(STBootstrapError.moduleFailed(failure).stError.code, 1)
        XCTAssertEqual(STBootstrapError.modulesFailed([failure]).stError.code, 2)
        XCTAssertEqual(
            STBootstrapError.moduleFailed(failure).stError.message,
            STBootstrapError.moduleFailed(failure).localizedDescription
        )
    }

    // MARK: - 辅助

    private func assertState(
        _ bootstrap: STBootstrap,
        is expected: STBootstrap.State,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        switch (bootstrap.state, expected) {
        case (.idle, .idle), (.starting, .starting), (.started, .started), (.failed, .failed):
            break
        default:
            XCTFail("状态应为 \(expected)，实际为 \(bootstrap.state)", file: file, line: line)
        }
    }
}

// MARK: - 测试替身

private final class EventRecorder {

    private(set) var events: [String] = []

    func append(_ event: String) {
        events.append(event)
    }
}

private final class TestModule: STModule {

    let identifier: String
    let priority: Int
    private let recorder: EventRecorder
    private let error: (any Error)?

    init(identifier: String, priority: Int = 0, recorder: EventRecorder, error: (any Error)? = nil) {
        self.identifier = identifier
        self.priority = priority
        self.recorder = recorder
        self.error = error
    }

    func registerServices(in container: STContainer) {
        recorder.append("register:\(identifier)")
    }

    func start(context: STBootstrapContext, container: STContainer) async throws {
        recorder.append("start:\(identifier)")
        if let error { throw error }
    }

    func stop() {
        recorder.append("stop:\(identifier)")
    }
}

private struct PlainModule: STModule {}

private final class SharedConfig {
    let name = "config"
}

private struct ServiceProvidingModule: STModule {

    let identifier = "provider"
    let priority = -1
    let recorder: EventRecorder

    func registerServices(in container: STContainer) {
        recorder.append("register:provider")
        container.register(SharedConfig.self) { _ in SharedConfig() }
    }
}

private struct ServiceConsumingModule: STModule {

    let identifier = "consumer"
    let recorder: EventRecorder

    func registerServices(in container: STContainer) {
        recorder.append("register:consumer")
    }

    func start(context: STBootstrapContext, container: STContainer) async throws {
        let config = try container.resolve(SharedConfig.self)
        recorder.append("consumer:\(config.name)")
    }
}
