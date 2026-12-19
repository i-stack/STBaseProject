//
//  STMockProvider.swift
//  STBaseProject
//

import Foundation

/// 单条 Mock 响应。`error` 优先于 `data`；`statusCode` 用于构造 HTTPURLResponse。
public struct STMockResponse: Sendable {
    public let data: Data?
    public let statusCode: Int
    public let headers: [String: String]
    public let delay: TimeInterval
    public let error: Error?

    public init(
        data: Data? = nil,
        statusCode: Int = 200,
        headers: [String: String] = [:],
        delay: TimeInterval = 0,
        error: Error? = nil
    ) {
        self.data = data
        self.statusCode = statusCode
        self.headers = headers
        self.delay = delay
        self.error = error
    }
}

/// Mock 数据源。返回 nil 表示不接管，交由链式下一个来源处理。
public protocol STMockProvider: AnyObject {
    func mock(for request: URLRequest, mockKey: String?) -> STMockResponse?
}

/// 从 Bundle 加载 `<mockResourceName>.json` 的零代码兜底来源。
public final class STBundleJSONMockProvider: STMockProvider {

    private let bundle: Bundle
    private let subdirectory: String?

    public init(bundle: Bundle = .main, subdirectory: String? = nil) {
        self.bundle = bundle
        self.subdirectory = subdirectory
    }

    public func mock(for request: URLRequest, mockKey: String?) -> STMockResponse? {
        guard let resource = mockKey, !resource.isEmpty else { return nil }
        // 保留完整 key 作为资源名，避免不同服务下同名 path 串数据；
        // 同时兼容 key 中含 "/"（子目录）与显式 mockResourceName 两种形态。
        let candidates = [resource, (resource as NSString).lastPathComponent]
        for name in candidates {
            guard let url = self.bundle.url(
                forResource: name,
                withExtension: "json",
                subdirectory: self.subdirectory
            ), let data = try? Data(contentsOf: url) else { continue }
            return STMockResponse(data: data)
        }
        return nil
    }
}

/// 按注入顺序查找：命中第一个非 nil 结果即返回。
public final class STCompositeMockProvider: STMockProvider {

    private let providers: [STMockProvider]

    public init(providers: [STMockProvider]) {
        self.providers = providers
    }

    public func mock(for request: URLRequest, mockKey: String?) -> STMockResponse? {
        for provider in self.providers {
            if let response = provider.mock(for: request, mockKey: mockKey) {
                return response
            }
        }
        return nil
    }
}
