//
//  STRouterTests.swift
//  STBaseProjectTests
//

import UIKit
import XCTest
@testable import STBaseProject

@MainActor
final class STRouterTests: XCTestCase {

    private var router: STRouter!

    override func setUp() {
        super.setUp()
        router = STRouter()
        // 默认不依赖真实窗口，避免测试进程访问 UIApplication。
        router.rootViewControllerProvider = { nil }
    }

    override func tearDown() {
        router = nil
        super.tearDown()
    }

    // MARK: - 注册

    func testRegisterAndCanOpen() throws {
        try router.register("/user/:id") { _ in UIViewController() }

        XCTAssertTrue(router.canOpen("/user/42"))
        XCTAssertTrue(router.canOpen("myapp://user/42"))
        XCTAssertFalse(router.canOpen("/user"))
        XCTAssertFalse(router.canOpen(""))
    }

    func testInvalidPatternThrows() {
        XCTAssertThrowsError(try router.register("/files/*/x") { _ in UIViewController() }) { error in
            guard case STRouterError.invalidPattern(let pattern) = error else {
                XCTFail("应抛出 invalidPattern，实际为 \(error)")
                return
            }
            XCTAssertEqual(pattern, "/files/*/x")
        }
    }

    func testRouterErrorMapsToUnifiedError() {
        do {
            try router.register("/files/*/x") { _ in UIViewController() }
            XCTFail("非法模式应抛出错误")
        } catch {
            XCTAssertEqual(error.stError.domain, .router)
            XCTAssertEqual(error.stError.code, 0)
        }
    }

    func testUnregisterRemovesRoute() throws {
        try router.register("/profile") { _ in UIViewController() }
        XCTAssertTrue(router.canOpen("/profile"))

        router.unregister("/profile/")

        XCTAssertFalse(router.canOpen("/profile"))
    }

    func testRemoveAllRoutes() throws {
        try router.register("/a") { _ in UIViewController() }
        try router.register("/b") { _ in UIViewController() }

        router.removeAllRoutes()

        XCTAssertFalse(router.canOpen("/a"))
        XCTAssertFalse(router.canOpen("/b"))
    }

    // MARK: - 打开

    func testOpenUnmatchedRouteCallsHandler() {
        var unhandled: STRouteContext?
        router.unhandledHandler = { unhandled = $0 }

        XCTAssertFalse(router.open("/missing"))

        XCTAssertEqual(unhandled?.path, "/missing")
    }

    func testOpenMatchedPushWithoutNavigationControllerReturnsFalse() throws {
        try router.register("/profile") { _ in UIViewController() }

        XCTAssertTrue(router.canOpen("/profile"))
        XCTAssertFalse(router.open("/profile"))
    }

    func testOpenRootWithDetachedSourceReturnsFalse() throws {
        try router.register("/profile", transition: .root) { _ in UIViewController() }

        XCTAssertFalse(router.open("/profile", from: UIViewController()))
    }

    func testOpenPushesOntoNavigationStack() throws {
        let navigationController = UINavigationController(rootViewController: UIViewController())
        router.rootViewControllerProvider = { navigationController }
        try router.register("/profile") { _ in UIViewController() }

        XCTAssertTrue(router.open("/profile"))

        XCTAssertEqual(navigationController.viewControllers.count, 2)
    }

    func testFirstMatchingRegistrationWins() throws {
        try router.register("/user/:id") { _ in UIViewController() }
        try router.register("/user/me") { _ in UIViewController() }

        let context = router.context(for: "/user/me")

        XCTAssertEqual(context?["id"], "me")
    }

    func testDuplicatePatternReplacesFactory() throws {
        let navigationController = UINavigationController()
        router.rootViewControllerProvider = { navigationController }
        let first = UIViewController()
        let second = UIViewController()
        try router.register("/profile") { _ in first }
        try router.register("/profile") { _ in second }

        XCTAssertTrue(router.open("/profile"))

        XCTAssertTrue(navigationController.topViewController === second)
    }

    func testContextIncludesPathAndQueryParameters() throws {
        try router.register("/search/:scope") { _ in UIViewController() }

        let context = router.context(for: "/search/all?q=swift&page=2")

        XCTAssertEqual(context?.path, "/search/all")
        XCTAssertEqual(context?["scope"], "all")
        XCTAssertEqual(context?["q"], "swift")
        XCTAssertEqual(context?["page"], "2")
    }

    func testPopReturnsToRoot() throws {
        let navigationController = UINavigationController(rootViewController: UIViewController())
        router.rootViewControllerProvider = { navigationController }
        try router.register("/profile") { _ in UIViewController() }

        router.open("/profile")
        XCTAssertEqual(navigationController.viewControllers.count, 2)

        router.pop()

        XCTAssertEqual(navigationController.viewControllers.count, 1)
    }
}
