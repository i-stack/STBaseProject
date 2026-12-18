//
//  STContainerTests.swift
//  STCoreTests
//

import XCTest
@testable import STBaseProject

final class STContainerTests: XCTestCase {

    private var container: STContainer!

    override func setUp() {
        super.setUp()
        container = STContainer()
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    // MARK: - 生命周期

    func testSingletonReturnsSameInstance() throws {
        container.register(SingletonService.self) { _ in SingletonService() }
        let first = try container.resolve(SingletonService.self)
        let second = try container.resolve(SingletonService.self)
        XCTAssertTrue(first === second)
    }

    func testTransientReturnsNewInstances() throws {
        var created = 0
        container.register(TransientService.self, scope: .transient) { _ in
            created += 1
            return TransientService(index: created)
        }
        let first = try container.resolve(TransientService.self)
        let second = try container.resolve(TransientService.self)
        XCTAssertFalse(first === second)
        XCTAssertEqual(first.index, 1)
        XCTAssertEqual(second.index, 2)
    }

    func testSingletonFactoryRunsOnce() throws {
        var created = 0
        container.register(SingletonService.self) { _ in
            created += 1
            return SingletonService()
        }
        _ = try container.resolve(SingletonService.self)
        _ = try container.resolve(SingletonService.self)
        XCTAssertEqual(created, 1)
    }

    // MARK: - 注册与解析

    func testRegisterInstance() throws {
        let instance = SingletonService()
        container.register(instance)
        XCTAssertTrue(try container.resolve(SingletonService.self) === instance)
    }

    func testFactoryCanResolveDependencies() throws {
        container.register(DependencyA.self) { _ in DependencyA() }
        container.register(DependencyB.self) { c in
            DependencyB(a: try c.resolve(DependencyA.self))
        }

        let b = try container.resolve(DependencyB.self)
        let a = try container.resolve(DependencyA.self)
        XCTAssertTrue(b.a === a, "依赖应复用容器内的单例实例")
    }

    func testNamedRegistrationsAreDistinct() throws {
        container.register(NamedValue.self, name: "left") { _ in NamedValue(tag: "left") }
        container.register(NamedValue.self, name: "right") { _ in NamedValue(tag: "right") }

        XCTAssertEqual(try container.resolve(NamedValue.self, name: "left").tag, "left")
        XCTAssertEqual(try container.resolve(NamedValue.self, name: "right").tag, "right")
        XCTAssertFalse(try container.resolve(NamedValue.self, name: "left") === container.resolve(NamedValue.self, name: "right"))
    }

    func testResolveUpcastsToRegisteredProtocolKey() throws {
        container.register((any Greeting).self) { _ in GreetingImpl() }
        let greeting = try container.resolve((any Greeting).self)
        XCTAssertEqual(greeting.greeting, "hello")
    }

    // MARK: - 错误路径

    func testResolveUnregisteredThrows() {
        XCTAssertThrowsError(try container.resolve(SingletonService.self)) { error in
            guard case .notRegistered = error as? STContainerError else {
                return XCTFail("应抛出 notRegistered，实际为 \(error)")
            }
        }
    }

    func testCircularDependencyThrows() {
        container.register(CycleLeft.self) { c in
            _ = try c.resolve(CycleRight.self)
            return CycleLeft()
        }
        container.register(CycleRight.self) { c in
            _ = try c.resolve(CycleLeft.self)
            return CycleRight()
        }

        XCTAssertThrowsError(try container.resolve(CycleLeft.self)) { error in
            guard case .circularDependency(let path) = error as? STContainerError else {
                return XCTFail("应抛出 circularDependency，实际为 \(error)")
            }
            XCTAssertEqual(path.count, 3)
            XCTAssertTrue(path.first?.contains("CycleLeft") == true)
            XCTAssertTrue(path.last?.contains("CycleLeft") == true)
            XCTAssertTrue(path.contains { $0.contains("CycleRight") })
        }
    }

    func testResolutionPathIsClearedAfterFailure() {
        container.register(CycleLeft.self) { c in
            _ = try c.resolve(CycleRight.self)
            return CycleLeft()
        }
        container.register(CycleRight.self) { c in
            _ = try c.resolve(CycleLeft.self)
            return CycleRight()
        }

        XCTAssertThrowsError(try container.resolve(CycleLeft.self))

        // 循环依赖失败后不应污染后续解析：重新注册可正常解析。
        container.register(CycleLeft.self) { _ in CycleLeft() }
        XCTAssertNoThrow(try container.resolve(CycleLeft.self))
    }

    // MARK: - 查询与清理

    func testResolveOptional() throws {
        XCTAssertNil(container.resolveOptional(SingletonService.self))

        container.register(SingletonService.self) { _ in SingletonService() }
        XCTAssertNotNil(container.resolveOptional(SingletonService.self))
    }

    func testIsRegistered() {
        XCTAssertFalse(container.isRegistered(SingletonService.self))
        container.register(SingletonService.self) { _ in SingletonService() }
        XCTAssertTrue(container.isRegistered(SingletonService.self))
        XCTAssertFalse(container.isRegistered(SingletonService.self, name: "other"))
    }

    func testUnregisterRemovesRegistrationAndInstance() throws {
        container.register(SingletonService.self) { _ in SingletonService() }
        _ = try container.resolve(SingletonService.self)
        container.unregister(SingletonService.self)

        XCTAssertFalse(container.isRegistered(SingletonService.self))
        XCTAssertThrowsError(try container.resolve(SingletonService.self))
    }

    func testRemoveAll() throws {
        container.register(SingletonService.self) { _ in SingletonService() }
        container.register(DependencyA.self) { _ in DependencyA() }
        _ = try container.resolve(SingletonService.self)

        container.removeAll()

        XCTAssertFalse(container.isRegistered(SingletonService.self))
        XCTAssertFalse(container.isRegistered(DependencyA.self))
        XCTAssertThrowsError(try container.resolve(SingletonService.self))
    }

    // MARK: - 错误归一

    func testContainerErrorMapsToUnifiedError() {
        XCTAssertEqual(STContainerError.notRegistered("X").stError.domain, .container)
        XCTAssertEqual(STContainerError.notRegistered("X").stError.code, 0)
        XCTAssertEqual(STContainerError.typeMismatch("X").stError.code, 1)
        XCTAssertEqual(STContainerError.circularDependency(["A", "B", "A"]).stError.code, 2)
        XCTAssertEqual(
            STContainerError.notRegistered("X").stError.message,
            STContainerError.notRegistered("X").localizedDescription
        )
    }
}

// MARK: - 测试替身

private final class SingletonService {}

private final class TransientService {
    let index: Int
    init(index: Int) { self.index = index }
}

private final class DependencyA {}

private final class DependencyB {
    let a: DependencyA
    init(a: DependencyA) { self.a = a }
}

private final class NamedValue {
    let tag: String
    init(tag: String) { self.tag = tag }
}

private final class CycleLeft {}
private final class CycleRight {}

private protocol Greeting {
    var greeting: String { get }
}

private final class GreetingImpl: Greeting {
    var greeting: String { "hello" }
}
