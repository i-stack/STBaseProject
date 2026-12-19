//
//  STNetworkMockTests.swift
//  STBaseProjectTests
//

import XCTest
@testable import STBaseProject

private final class StubMockProvider: STMockProvider {
    let response: STMockResponse?
    var capturedKey: String?

    init(response: STMockResponse?) {
        self.response = response
    }

    func mock(for request: URLRequest, mockKey: String?) -> STMockResponse? {
        self.capturedKey = mockKey
        return self.response
    }
}

final class STNetworkMockTests: XCTestCase {

    func testCompositeProviderReturnsFirstMatch() {
        let first = StubMockProvider(response: STMockResponse(data: Data("first".utf8)))
        let second = StubMockProvider(response: STMockResponse(data: Data("second".utf8)))
        let composite = STCompositeMockProvider(providers: [first, second])

        let request = URLRequest(url: URL(string: "https://example.com/user")!)
        let result = composite.mock(for: request, mockKey: "main/user")

        XCTAssertEqual(String(data: result?.data ?? Data(), encoding: .utf8), "first")
    }

    func testCompositeProviderFallsThroughWhenFirstMisses() {
        let first = StubMockProvider(response: nil)
        let second = StubMockProvider(response: STMockResponse(data: Data("second".utf8)))
        let composite = STCompositeMockProvider(providers: [first, second])

        let request = URLRequest(url: URL(string: "https://example.com/user")!)
        let result = composite.mock(for: request, mockKey: "main/user")

        XCTAssertEqual(String(data: result?.data ?? Data(), encoding: .utf8), "second")
    }

    func testCompositeProviderReturnsNilWhenAllMiss() {
        let composite = STCompositeMockProvider(providers: [
            StubMockProvider(response: nil),
            StubMockProvider(response: nil)
        ])
        let request = URLRequest(url: URL(string: "https://example.com/user")!)
        XCTAssertNil(composite.mock(for: request, mockKey: "main/user"))
    }

    func testHTTPLogDefaultRedactsAuthorization() {
        XCTAssertTrue(STHTTPLogConfig.default.redactedHeaders.contains("Authorization"))
        XCTAssertTrue(STHTTPLogConfig.default.redactedHeaders.contains("Cookie"))
        XCTAssertTrue(STHTTPLogConfig.copyPaste.redactedHeaders.isEmpty)
    }
}
