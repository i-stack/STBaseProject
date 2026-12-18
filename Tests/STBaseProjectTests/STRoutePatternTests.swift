//
//  STRoutePatternTests.swift
//  STBaseProjectTests
//

import XCTest
@testable import STBaseProject

final class STRoutePatternTests: XCTestCase {

    // MARK: - 字面量

    func testLiteralMatch() {
        XCTAssertEqual(match("/user/profile", "/user/profile"), [:])
    }

    func testLiteralRejectsDifferentPaths() {
        XCTAssertNil(match("/user/profile", "/user"))
        XCTAssertNil(match("/user", "/user/profile"))
    }

    func testTrailingSlashAndDuplicateSlashesIgnored() {
        XCTAssertEqual(match("/user/profile", "/user/profile/"), [:])
        XCTAssertEqual(match("//user//profile", "/user/profile"), [:])
    }

    func testLeadingSlashOptionalInPattern() {
        XCTAssertEqual(match("user/:id", "/user/42"), ["id": "42"])
    }

    // MARK: - 参数

    func testPathParameterIsCaptured() {
        XCTAssertEqual(match("/user/:id", "/user/42"), ["id": "42"])
    }

    func testMultipleParameters() {
        XCTAssertEqual(match("/user/:id/post/:postID", "/user/7/post/99"), ["id": "7", "postID": "99"])
    }

    func testParameterRequiresValue() {
        XCTAssertNil(match("/user/:id", "/user"))
    }

    func testEmptyParameterNameIsInvalid() {
        XCTAssertNil(STRoutePattern("/user/:"))
    }

    // MARK: - 通配符

    func testWildcardMatchesRemainingPath() {
        XCTAssertEqual(match("/files/*", "/files/a/b/c"), ["*": "a/b/c"])
    }

    func testWildcardCanMatchEmptyRemainder() {
        XCTAssertEqual(match("/files/*", "/files"), ["*": ""])
    }

    func testWildcardMustBeLastSegment() {
        XCTAssertNil(STRoutePattern("/files/*/x"))
    }

    // MARK: - 根路径

    func testRootPatternMatchesOnlyRoot() {
        XCTAssertEqual(match("/", "/"), [:])
        XCTAssertNil(match("/", "/user"))
    }

    // MARK: - 上下文解析

    func testDeepLinkURLIsParsed() {
        let context = makeContext("myapp://user/42?tab=profile", pathParameters: ["id": "42"])
        XCTAssertEqual(context.path, "/user/42")
        XCTAssertEqual(context["id"], "42")
        XCTAssertEqual(context["tab"], "profile")
        XCTAssertEqual(context.url?.scheme, "myapp")
    }

    func testQueryParametersOverridePathParameters() {
        let context = makeContext("/user/42?id=overridden", pathParameters: ["id": "42"])
        XCTAssertEqual(context["id"], "overridden")
    }

    func testPlainPathWithQueryIsParsed() {
        let context = makeContext("/search?q=swift&page=2", pathParameters: [:])
        XCTAssertEqual(context.path, "/search")
        XCTAssertEqual(context["q"], "swift")
        XCTAssertEqual(context["page"], "2")
    }

    func testPercentEncodedPathIsDecoded() {
        let context = makeContext("/search/hello%20world", pathParameters: [:])
        XCTAssertEqual(context.path, "/search/hello world")
    }

    func testEmptyTargetIsRejected() {
        XCTAssertNil(STRouteTarget("   "))
    }

    func testManualContextNormalizesPath() {
        let context = STRouteContext(path: "user/42/", parameters: ["id": "42"])
        XCTAssertEqual(context.path, "/user/42")
        XCTAssertEqual(context["id"], "42")
    }

    // MARK: - 工具

    private func match(_ pattern: String, _ path: String) -> [String: String]? {
        STRoutePattern(pattern)?.match(path: path)
    }

    private func makeContext(_ raw: String, pathParameters: [String: String]) -> STRouteContext {
        guard let target = STRouteTarget(raw) else {
            XCTFail("无法解析路由目标：\(raw)")
            return STRouteContext(path: "/")
        }
        return STRouteContext(target: target, pathParameters: pathParameters)
    }
}
