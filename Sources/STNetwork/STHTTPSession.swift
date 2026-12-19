//
//  STHTTPSession.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2018/12/10.
//

import CryptoKit
import Foundation
import Network
import UIKit

public enum STParameterEncoder {

    public enum EncodingType {
        case url
        case json
        case formData
        case multipart
    }

    public static func st_encodeURL(_ parameters: [String: Any]) -> String {
        var components: [(String, String)] = []
        for (key, value) in parameters.sorted(by: { $0.key < $1.key }) {
            components += st_queryComponents(fromKey: key, value: value)
        }
        return components.map { "\($0)=\($1)" }.joined(separator: "&")
    }

    private static func st_queryComponents(fromKey key: String, value: Any) -> [(String, String)] {
        var components: [(String, String)] = []
        if let dictionary = value as? [String: Any] {
            for (nestedKey, value) in dictionary {
                components += st_queryComponents(fromKey: "\(key)[\(nestedKey)]", value: value)
            }
        } else if let array = value as? [Any] {
            for value in array {
                components += st_queryComponents(fromKey: "\(key)[]", value: value)
            }
        } else if let value = value as? NSNumber {
            components.append((st_escape(key), st_escape("\(value)")))
        } else if let bool = value as? Bool {
            components.append((st_escape(key), st_escape(bool ? "1" : "0")))
        } else {
            components.append((st_escape(key), st_escape("\(value)")))
        }
        return components
    }

    private static func st_escape(_ string: String) -> String {
        let generalDelimitersToEncode = ":#[]@"
        let subDelimitersToEncode = "!$&'()*+,;="
        var allowedCharacterSet = CharacterSet.urlQueryAllowed
        allowedCharacterSet.remove(charactersIn: "\(generalDelimitersToEncode)\(subDelimitersToEncode)")
        return string.addingPercentEncoding(withAllowedCharacters: allowedCharacterSet) ?? string
    }

    public static func st_encodeJSON(_ parameters: [String: Any]) -> Data? {
        do {
            return try JSONSerialization.data(withJSONObject: parameters)
        } catch {
            STLog("[STHTTPSession] JSON 参数编码失败: \(error.localizedDescription)", level: .warning)
            return nil
        }
    }

    public static func st_encodeFormData(_ parameters: [String: Any]) -> Data? {
        let queryString = st_encodeURL(parameters)
        return queryString.data(using: .utf8)
    }
}

public enum STHTTPError: Error, LocalizedError {
    case invalidURL
    case noData
    case decodingError
    case networkError(Error)
    case serverError(Int)
    /// 后端业务码失败（HTTP 层成功但业务码不在成功集合内）。
    /// 注意：新增 case 属 source-breaking，宿主对 STHTTPError 的 exhaustive switch 需同步更新。
    case business(code: Int, message: String)
    case timeout
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .noData: return "No data received"
        case .decodingError: return "Data decoding error"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .serverError(let code): return "Server error: \(code)"
        case .business(let code, let message): return "Business error: \(code) - \(message)"
        case .timeout: return "Request timeout"
        case .cancelled: return "Request cancelled"
        }
    }
}

public final class STNetworkReachabilityManager {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "STHTTPSession.Reachability")
    public private(set) var currentStatus: STNetworkReachabilityStatus = .unknown

    public init() {
        self.monitor.pathUpdateHandler = { [weak self] path in
            let status = Self.status(from: path)
            DispatchQueue.main.async { self?.currentStatus = status }
        }
        self.monitor.start(queue: self.queue)
    }

    private static func status(from path: NWPath) -> STNetworkReachabilityStatus {
        guard path.status == .satisfied else { return .notReachable }
        if path.usesInterfaceType(.wifi) { return .reachableViaWiFi }
        if path.usesInterfaceType(.cellular) { return .reachableViaCellular }
        return .reachableViaWiFi
    }

    deinit { self.monitor.cancel() }
}

open class STHTTPSession: NSObject {

    public static let shared = STHTTPSession()

    public var defaultRequestConfig: STRequestConfig
    public var defaultRequestHeaders: STRequestHeaders
    public let networkReachability: STNetworkReachabilityManager
    public var sslPinningConfig: STSSLPinningConfig
    public let interceptor: STInterceptor?
    public let eventMonitor: STCompositeEventMonitor

    // MARK: - 可配置扩展点
    /// 后端业务信封配置。nil 表示不解析信封，响应按裸数据处理。
    public var responseEnvelopeConfig: STResponseEnvelopeConfig? {
        get { self.withStateLock { self._responseEnvelopeConfig } }
        set { self.withStateLock { self._responseEnvelopeConfig = newValue } }
    }
    /// 业务错误/登录过期的 UI 钩子。weak 持有以避免 session ⇄ handler 循环引用；
    /// 宿主必须自行强持有 handler 实例（例如 AppCoordinator / 单例），否则赋值后立即释放。
    public weak var networkErrorHandler: (any STNetworkErrorHandler)? {
        get { self.withStateLock { self._networkErrorHandler } }
        set { self.withStateLock { self._networkErrorHandler = newValue } }
    }
    /// 公共参数注入源。设置后自动并入每条请求的 adapt 链，在自定义 interceptor 之前执行。
    public var commonParameters: STCommonParameters? {
        get { self.withStateLock { self._commonParameters } }
        set { self.withStateLock { self._commonParameters = newValue } }
    }
    /// Mock 数据源。返回 nil 表示不放行 Mock，走真实网络。
    public var mockProvider: (any STMockProvider)? {
        get { self.withStateLock { self._mockProvider } }
        set { self.withStateLock { self._mockProvider = newValue } }
    }
    /// Mock 开关。DEBUG 构建下默认开启，Release 强制关闭。
    public var isMockEnabled: Bool {
        get {
            #if DEBUG
            return self.withStateLock { self._isMockEnabled }
            #else
            return false
            #endif
        }
        set { self.withStateLock { self._isMockEnabled = newValue } }
    }

    private var _responseEnvelopeConfig: STResponseEnvelopeConfig?
    private weak var _networkErrorHandler: (any STNetworkErrorHandler)?
    private var _commonParameters: STCommonParameters?
    private var _mockProvider: (any STMockProvider)?
    private var _isMockEnabled: Bool = true

    private let urlSessionConfiguration: URLSessionConfiguration
    /// 底层 URLSession。init 中立即创建，避免 deinit 触发 lazy 初始化时把正在析构的
    /// self 注册为新 session 的 delegate（生命周期逃逸）。使用 Optional 存储：
    /// st_invalidate() 后置 nil，下次请求经 session 访问器惰性重建。
    private var urlSession: URLSession?
    private let delegateQueue: OperationQueue
    private let stateLock = NSLock()
    private var requestsByTaskID: [Int: STRequest] = [:]
    private var dataBuffersByTaskID: [Int: Data] = [:]
    private var contextByTaskID: [Int: TaskContext] = [:]
    private var pendingDownloadResults: [Int: Result<URL, Error>] = [:]

    private struct TaskContext {
        let interceptor: STRequestRetrier?
        let config: STRequestConfig
        let originalURLRequest: URLRequest
        let restart: () -> Void
    }

    @inline(__always)
    private func withStateLock<T>(_ action: () -> T) -> T {
        self.stateLock.lock()
        defer { self.stateLock.unlock() }
        return action()
    }

    public init(
        configuration: URLSessionConfiguration = .default,
        defaultRequestConfig: STRequestConfig = STRequestConfig(),
        defaultRequestHeaders: STRequestHeaders = STRequestHeaders(),
        interceptor: STInterceptor? = nil,
        eventMonitors: [STEventMonitor] = [],
        sslPinningConfig: STSSLPinningConfig = STSSLPinningConfig(enabled: false),
        responseEnvelopeConfig: STResponseEnvelopeConfig? = nil,
        commonParameters: STCommonParameters? = nil,
        networkErrorHandler: (any STNetworkErrorHandler)? = nil,
        mockProvider: (any STMockProvider)? = nil
    ) {
        self.urlSessionConfiguration = configuration
        self.defaultRequestConfig = defaultRequestConfig
        self.defaultRequestHeaders = defaultRequestHeaders
        self.interceptor = interceptor
        self.eventMonitor = STCompositeEventMonitor(monitors: eventMonitors)
        self.networkReachability = STNetworkReachabilityManager()
        self.sslPinningConfig = sslPinningConfig
        self._responseEnvelopeConfig = responseEnvelopeConfig
        self._commonParameters = commonParameters
        self._networkErrorHandler = networkErrorHandler
        self._mockProvider = mockProvider

        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = defaultRequestConfig.timeoutInterval
        configuration.timeoutIntervalForResource = defaultRequestConfig.timeoutInterval * 2
        configuration.allowsCellularAccess = defaultRequestConfig.allowsCellularAccess
        configuration.httpShouldUsePipelining = defaultRequestConfig.httpShouldUsePipelining
        configuration.networkServiceType = defaultRequestConfig.networkServiceType

        let queue = OperationQueue()
        queue.name = "STHTTPSession.delegateQueue"
        queue.maxConcurrentOperationCount = 1
        self.delegateQueue = queue

        super.init()
        self.urlSession = URLSession(configuration: self.urlSessionConfiguration, delegate: self, delegateQueue: self.delegateQueue)
    }

    deinit {
        // 直接读取 Optional 存储，避免析构期触发 session 访问器的惰性重建。
        self.urlSession?.invalidateAndCancel()
    }

    /// 返回当前可用的 URLSession；若已被 st_invalidate() 销毁则重建。
    /// 读取/创建/赋值与 st_invalidate() 经 stateLock 互斥，避免并发首次重建
    /// 产生多个 session，或取得刚被置空的旧 session。
    private var session: URLSession {
        self.withStateLock {
            if let session = self.urlSession {
                return session
            }
            let session = URLSession(configuration: self.urlSessionConfiguration, delegate: self, delegateQueue: self.delegateQueue)
            self.urlSession = session
            return session
        }
    }

    /// 显式销毁底层 URLSession 并释放其对 self 的 delegate 强引用，
    /// 打破 self ⇄ session 循环引用。调用后再次发起请求会重建一个新的 session。
    public func st_invalidate() {
        self.withStateLock {
            self.urlSession?.invalidateAndCancel()
            self.urlSession = nil
        }
    }

    @discardableResult
    public func request(
        _ urlString: String,
        method: STHTTPMethod = .get,
        parameters: [String: Any]? = nil,
        encoding: STParameterEncoder.EncodingType = .json,
        headers: STRequestHeaders? = nil,
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) -> STDataRequest {
        let config = requestConfig ?? self.defaultRequestConfig
        let dataRequest = STDataRequest(maxRetryCount: config.retryCount, retryDelay: config.retryDelay)
        dataRequest.session = self

        Task { [weak self] in
            await self?.startData(
                dataRequest,
                urlString: urlString,
                method: method,
                parameters: parameters,
                encoding: encoding,
                headers: headers ?? self?.defaultRequestHeaders ?? STRequestHeaders(),
                interceptor: interceptor,
                config: config
            )
        }
        return dataRequest
    }

    /// 声明式端点请求。使用宿主注入的配置快照解析 BaseURL 并拼接 path。
    /// 解析失败（如缺少命名端点）时直接以 error 完成返回的 dataRequest。
    @discardableResult
    public func request<E: STEndpoint>(
        _ endpoint: E,
        configuration: STAppConfiguration,
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) -> STDataRequest {
        var config = requestConfig ?? self.defaultRequestConfig
        if let timeout = endpoint.timeoutInterval {
            config.timeoutInterval = timeout
        }
        let dataRequest = STDataRequest(maxRetryCount: config.retryCount, retryDelay: config.retryDelay)
        dataRequest.session = self

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let url = try endpoint.makeURL(configuration: configuration)
                let headers = endpoint.headers ?? self.defaultRequestHeaders
                let initial = self.buildURLRequest(
                    url: url,
                    method: endpoint.method,
                    parameters: endpoint.parameters,
                    encoding: endpoint.parameterEncoding,
                    headers: headers,
                    config: config
                )
                await self.executeData(
                    dataRequest,
                    initial: initial,
                    interceptor: interceptor,
                    config: config,
                    mockKey: endpoint.mockResourceName ?? endpoint.mockKey
                )
            } catch {
                dataRequest.didComplete(with: STHTTPResponse(data: nil, response: nil, error: error))
            }
        }
        return dataRequest
    }

    /// 类型安全的 async 便捷入口：直接解码为端点的 Response 类型。
    public func st_request<E: STEndpoint>(
        _ endpoint: E,
        configuration: STAppConfiguration,
        decoder: JSONDecoder = JSONDecoder(),
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) async throws -> E.Response {
        let dataRequest = self.request(
            endpoint,
            configuration: configuration,
            interceptor: interceptor,
            requestConfig: requestConfig
        )
        return try await dataRequest.serializingDecodable(E.Response.self, decoder: decoder)
    }

    @discardableResult
    public func request(
        _ request: URLRequest,
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) -> STDataRequest {
        let config = requestConfig ?? self.defaultRequestConfig
        let dataRequest = STDataRequest(maxRetryCount: config.retryCount, retryDelay: config.retryDelay)
        dataRequest.session = self

        Task { [weak self] in
            await self?.executeData(
                dataRequest,
                initial: request,
                interceptor: interceptor,
                config: config
            )
        }
        return dataRequest
    }

    @discardableResult
    public func upload(
        _ urlString: String,
        files: [STUploadFile],
        parameters: [String: Any]? = nil,
        headers: STRequestHeaders? = nil,
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) -> STUploadRequest {
        let config = requestConfig ?? self.defaultRequestConfig
        let uploadRequest = STUploadRequest(maxRetryCount: config.retryCount, retryDelay: config.retryDelay)
        uploadRequest.session = self

        Task { [weak self] in
            await self?.startUpload(
                uploadRequest,
                urlString: urlString,
                files: files,
                parameters: parameters,
                headers: headers ?? self?.defaultRequestHeaders ?? STRequestHeaders(),
                interceptor: interceptor,
                config: config
            )
        }
        return uploadRequest
    }

    @discardableResult
    public func download(
        _ urlString: String,
        to destinationURL: URL,
        method: STHTTPMethod = .get,
        parameters: [String: Any]? = nil,
        encoding: STParameterEncoder.EncodingType = .url,
        headers: STRequestHeaders? = nil,
        dispatch: STDownloadDispatch = .default
    ) -> STDownloadRequest {
        let config = dispatch.requestConfig ?? self.defaultRequestConfig
        let destination: STDownloadRequest.Destination = { _, _ in destinationURL }
        let downloadRequest = STDownloadRequest(
            destination: destination,
            downloadOptions: dispatch.options,
            maxRetryCount: config.retryCount,
            retryDelay: config.retryDelay
        )
        downloadRequest.session = self
        if let resumeData = dispatch.resumeData {
            downloadRequest.didReceiveResumeData(resumeData)
        }

        Task { [weak self] in
            await self?.startDownload(
                downloadRequest,
                urlString: urlString,
                method: method,
                parameters: parameters,
                encoding: encoding,
                headers: headers ?? self?.defaultRequestHeaders ?? STRequestHeaders(),
                interceptor: dispatch.interceptor,
                config: config,
                resumeData: dispatch.resumeData
            )
        }
        return downloadRequest
    }

    @discardableResult
    public func stream(
        _ urlString: String,
        method: STHTTPMethod = .get,
        parameters: [String: Any]? = nil,
        encoding: STParameterEncoder.EncodingType = .url,
        headers: STRequestHeaders? = nil,
        interceptor: STInterceptor? = nil,
        requestConfig: STRequestConfig? = nil
    ) -> STDataStreamRequest {
        let config = requestConfig ?? self.defaultRequestConfig
        let streamRequest = STDataStreamRequest(maxRetryCount: config.retryCount, retryDelay: config.retryDelay)
        streamRequest.session = self

        Task { [weak self] in
            await self?.startStream(
                streamRequest,
                urlString: urlString,
                method: method,
                parameters: parameters,
                encoding: encoding,
                headers: headers ?? self?.defaultRequestHeaders ?? STRequestHeaders(),
                interceptor: interceptor,
                config: config
            )
        }
        return streamRequest
    }

    private func startData(
        _ request: STDataRequest,
        urlString: String,
        method: STHTTPMethod,
        parameters: [String: Any]?,
        encoding: STParameterEncoder.EncodingType,
        headers: STRequestHeaders,
        interceptor: STInterceptor?,
        config: STRequestConfig
    ) async {
        guard !request.isCancelled else { return }
        guard let url = URL(string: urlString) else {
            request.didComplete(with: STHTTPResponse(data: nil, response: nil, error: STHTTPError.invalidURL))
            return
        }
        let initial = self.buildURLRequest(url: url, method: method, parameters: parameters, encoding: encoding, headers: headers, config: config)
        await self.executeData(request, initial: initial, interceptor: interceptor, config: config)
    }

    private func executeData(
        _ request: STDataRequest,
        initial: URLRequest,
        interceptor: STInterceptor?,
        config: STRequestConfig,
        mockKey: String? = nil
    ) async {
        guard !request.isCancelled else { return }
        request.urlRequest = initial
        self.eventMonitor.request(request, didCreateURLRequest: initial)

        let adapted: URLRequest
        do {
            adapted = try await self.adapt(initial, interceptor: interceptor)
        } catch {
            request.didComplete(with: STHTTPResponse(data: nil, response: nil, error: error))
            return
        }
        if adapted != initial {
            self.eventMonitor.request(request, didAdaptURLRequest: initial, to: adapted)
        }
        request.urlRequest = adapted

        // Mock 拦截：宿主 provider 优先，Bundle JSON 作为零代码兜底（Q3 默认装配）。
        let providers: [STMockProvider] = self.mockProvider.map { [$0, STBundleJSONMockProvider()] }
            ?? [STBundleJSONMockProvider()]
        let effectiveProvider = STCompositeMockProvider(providers: providers)
        if self.isMockEnabled,
           let mock = effectiveProvider.mock(for: adapted, mockKey: mockKey) {
            if mock.delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(mock.delay * 1_000_000_000))
                guard !request.isCancelled else { return }
            }
            var response: HTTPURLResponse?
            if let url = adapted.url {
                response = HTTPURLResponse(url: url, statusCode: mock.statusCode, httpVersion: nil, headerFields: mock.headers)
            }
            // 与真实路径共用 classifyError：mock.error 为传输错误优先，否则按 statusCode 归类。
            let mockError = self.classifyError(error: mock.error, response: response)
            self.deliver(
                request: request,
                response: response,
                data: mock.data,
                error: mockError,
                downloadResult: nil
            )
            return
        }

        let task = self.session.dataTask(with: adapted)
        request.task = task
        let restart: () -> Void = { [weak self] in
            Task { await self?.executeData(request, initial: initial, interceptor: interceptor, config: config, mockKey: mockKey) }
        }
        self.register(request, task: task, interceptor: interceptor, config: config, originalURLRequest: initial, restart: restart)
        self.logOutgoing(adapted, requestKind: "data")
        request.resume()
    }

    private func startUpload(
        _ request: STUploadRequest,
        urlString: String,
        files: [STUploadFile],
        parameters: [String: Any]?,
        headers: STRequestHeaders,
        interceptor: STInterceptor?,
        config: STRequestConfig
    ) async {
        guard !request.isCancelled else { return }
        guard let url = URL(string: urlString) else {
            request.didComplete(with: STHTTPResponse(data: nil, response: nil, error: STHTTPError.invalidURL))
            return
        }
        let boundary = "Boundary-\(UUID().uuidString)"
        let body = self.buildMultipartBody(boundary: boundary, files: files, parameters: parameters)
        var initial = URLRequest(url: url)
        initial.httpMethod = STHTTPMethod.post.rawValue
        self.applyConfig(config, to: &initial)
        self.applyHeaders(headers, to: &initial)
        initial.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        await self.executeUpload(request, initial: initial, body: body, interceptor: interceptor, config: config)
    }

    private func executeUpload(
        _ request: STUploadRequest,
        initial: URLRequest,
        body: Data,
        interceptor: STInterceptor?,
        config: STRequestConfig
    ) async {
        guard !request.isCancelled else { return }
        request.urlRequest = initial
        self.eventMonitor.request(request, didCreateURLRequest: initial)

        let adapted: URLRequest
        do {
            adapted = try await self.adapt(initial, interceptor: interceptor)
        } catch {
            request.didComplete(with: STHTTPResponse(data: nil, response: nil, error: error))
            return
        }
        if adapted != initial {
            self.eventMonitor.request(request, didAdaptURLRequest: initial, to: adapted)
        }
        request.urlRequest = adapted

        let task = self.session.uploadTask(with: adapted, from: body)
        request.task = task
        let restart: () -> Void = { [weak self] in
            Task { await self?.executeUpload(request, initial: initial, body: body, interceptor: interceptor, config: config) }
        }
        self.register(request, task: task, interceptor: interceptor, config: config, originalURLRequest: initial, restart: restart)
        self.logOutgoing(adapted, requestKind: "upload")
        request.resume()
    }

    private func startDownload(
        _ request: STDownloadRequest,
        urlString: String,
        method: STHTTPMethod,
        parameters: [String: Any]?,
        encoding: STParameterEncoder.EncodingType,
        headers: STRequestHeaders,
        interceptor: STInterceptor?,
        config: STRequestConfig,
        resumeData: Data? = nil
    ) async {
        guard !request.isCancelled else { return }
        guard let url = URL(string: urlString) else {
            request.didComplete(with: .failure(STHTTPError.invalidURL))
            return
        }
        let initial = self.buildURLRequest(url: url, method: method, parameters: parameters, encoding: encoding, headers: headers, config: config)
        await self.executeDownload(request, initial: initial, interceptor: interceptor, config: config, resumeData: resumeData)
    }

    private func executeDownload(
        _ request: STDownloadRequest,
        initial: URLRequest,
        interceptor: STInterceptor?,
        config: STRequestConfig,
        resumeData: Data? = nil
    ) async {
        guard !request.isCancelled else { return }
        request.urlRequest = initial
        self.eventMonitor.request(request, didCreateURLRequest: initial)

        let adapted: URLRequest
        do {
            adapted = try await self.adapt(initial, interceptor: interceptor)
        } catch {
            request.didComplete(with: .failure(error))
            return
        }
        if adapted != initial {
            self.eventMonitor.request(request, didAdaptURLRequest: initial, to: adapted)
        }
        request.urlRequest = adapted

        let task: URLSessionDownloadTask
        if let resumeData = resumeData {
            task = self.session.downloadTask(withResumeData: resumeData)
        } else {
            task = self.session.downloadTask(with: adapted)
        }
        request.task = task
        let restart: () -> Void = { [weak self, weak request] in
            Task {
                guard let self = self, let request = request else { return }
                await self.executeDownload(request, initial: initial, interceptor: interceptor, config: config, resumeData: request.resumeData)
            }
        }
        self.register(request, task: task, interceptor: interceptor, config: config, originalURLRequest: initial, restart: restart)
        self.logOutgoing(adapted, requestKind: "download")
        request.resume()
    }

    private func startStream(
        _ request: STDataStreamRequest,
        urlString: String,
        method: STHTTPMethod,
        parameters: [String: Any]?,
        encoding: STParameterEncoder.EncodingType,
        headers: STRequestHeaders,
        interceptor: STInterceptor?,
        config: STRequestConfig
    ) async {
        guard !request.isCancelled else { return }
        guard let url = URL(string: urlString) else {
            request.didFinish(error: STHTTPError.invalidURL)
            return
        }
        var initial = self.buildURLRequest(url: url, method: method, parameters: parameters, encoding: encoding, headers: headers, config: config)
        // 流式响应不应被本地缓存
        initial.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        await self.executeStream(request, initial: initial, interceptor: interceptor, config: config)
    }

    private func executeStream(
        _ request: STDataStreamRequest,
        initial: URLRequest,
        interceptor: STInterceptor?,
        config: STRequestConfig
    ) async {
        guard !request.isCancelled else { return }
        request.urlRequest = initial
        self.eventMonitor.request(request, didCreateURLRequest: initial)

        let adapted: URLRequest
        do {
            adapted = try await self.adapt(initial, interceptor: interceptor)
        } catch {
            request.didFinish(error: error)
            return
        }
        if adapted != initial {
            self.eventMonitor.request(request, didAdaptURLRequest: initial, to: adapted)
        }
        request.urlRequest = adapted

        let task = self.session.dataTask(with: adapted)
        request.task = task
        let restart: () -> Void = { [weak self, weak request] in
            Task {
                guard let self = self, let request = request else { return }
                await self.executeStream(request, initial: initial, interceptor: interceptor, config: config)
            }
        }
        self.register(request, task: task, interceptor: interceptor, config: config, originalURLRequest: initial, restart: restart)
        self.logOutgoing(adapted, requestKind: "stream")
        request.resume()
    }

    private func buildURLRequest(
        url: URL,
        method: STHTTPMethod,
        parameters: [String: Any]?,
        encoding: STParameterEncoder.EncodingType,
        headers: STRequestHeaders,
        config: STRequestConfig
    ) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        self.applyConfig(config, to: &request)
        self.applyHeaders(headers, to: &request)

        guard let parameters = parameters else { return request }

        switch encoding {
        case .url:
            if method == .get {
                let query = STParameterEncoder.st_encodeURL(parameters)
                if var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                    components.query = query
                    request.url = components.url
                }
            } else {
                request.httpBody = STParameterEncoder.st_encodeFormData(parameters)
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            }
        case .json:
            request.httpBody = STParameterEncoder.st_encodeJSON(parameters)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        case .formData:
            request.httpBody = STParameterEncoder.st_encodeFormData(parameters)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        case .multipart:
            break
        }
        return request
    }

    private func applyConfig(_ config: STRequestConfig, to request: inout URLRequest) {
        request.timeoutInterval = config.timeoutInterval
        request.cachePolicy = config.cachePolicy
        request.allowsCellularAccess = config.allowsCellularAccess
        request.httpShouldHandleCookies = config.httpShouldHandleCookies
        request.httpShouldUsePipelining = config.httpShouldUsePipelining
        request.networkServiceType = config.networkServiceType
    }

    private func applyHeaders(_ headers: STRequestHeaders, to request: inout URLRequest) {
        for (key, value) in headers.st_getHeaders() {
            request.setValue(value, forHTTPHeaderField: key)
        }
    }

    private func buildMultipartBody(boundary: String, files: [STUploadFile], parameters: [String: Any]?) -> Data {
        var body = Data()
        let crlf = Data("\r\n".utf8)
        for file in files {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(file.name)\"; filename=\"\(file.fileName)\"\r\n".utf8))
            body.append(Data("Content-Type: \(file.mimeType)\r\n\r\n".utf8))
            body.append(file.data)
            body.append(crlf)
        }
        if let parameters = parameters {
            for (key, value) in parameters {
                body.append(Data("--\(boundary)\r\n".utf8))
                body.append(Data("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".utf8))
                body.append(Data("\(value)\r\n".utf8))
            }
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }

    private func adapt(_ urlRequest: URLRequest, interceptor: STRequestAdapter?) async throws -> URLRequest {
        var adapted = urlRequest
        if let common = self.commonParameters {
            adapted = try await STCommonParametersAdapter(parameters: common).adapt(adapted, for: self)
        }
        if let interceptor = interceptor {
            return try await interceptor.adapt(adapted, for: self)
        }
        if let session = self.interceptor {
            return try await session.adapt(adapted, for: self)
        }
        return adapted
    }

    private func resolveRetrier(_ requestInterceptor: STRequestRetrier?, config: STRequestConfig) -> STRequestRetrier? {
        if let r = requestInterceptor { return r }
        if let r = self.interceptor { return r }
        if config.retryCount > 0 {
            return STRetryPolicy(retryLimit: config.retryCount, exponentialBackoffBase: 1, exponentialBackoffScale: config.retryDelay)
        }
        return nil
    }

    // MARK: - 任务注册
    private func register(
        _ request: STRequest,
        task: URLSessionTask,
        interceptor: STRequestRetrier?,
        config: STRequestConfig,
        originalURLRequest: URLRequest,
        restart: @escaping () -> Void
    ) {
        let retrier = self.resolveRetrier(interceptor, config: config)
        let context = TaskContext(interceptor: retrier, config: config, originalURLRequest: originalURLRequest, restart: restart)
        self.withStateLock {
            self.requestsByTaskID[task.taskIdentifier] = request
            self.contextByTaskID[task.taskIdentifier] = context
        }
    }

    private func consume(taskID: Int) -> (STRequest?, TaskContext?, Data?) {
        return self.withStateLock {
            let request = self.requestsByTaskID.removeValue(forKey: taskID)
            let context = self.contextByTaskID.removeValue(forKey: taskID)
            let buffer = self.dataBuffersByTaskID.removeValue(forKey: taskID)
            return (request, context, buffer)
        }
    }

    private func peek(taskID: Int) -> STRequest? {
        return self.withStateLock {
            self.requestsByTaskID[taskID]
        }
    }

    // MARK: - 重试
    private func handleCompletion(
        request: STRequest,
        context: TaskContext,
        response: HTTPURLResponse?,
        data: Data?,
        error: Error?,
        downloadResult: Result<URL, Error>?
    ) {
        let httpError = self.classifyError(error: error, response: response)
        // 流式请求：一旦已经吐出过字节，重试就没有意义（已经回调出去的 chunk 不能撤回）。
        let streamHasBytes = (request as? STDataStreamRequest)?.hasReceivedFirstByte == true
        if let httpError = httpError, let retrier = context.interceptor, !request.isCancelled, !streamHasBytes {
            request.incrementRetryCount()
            Task { [weak self] in
                guard let strongSelf = self else { return }
                let result = await retrier.retry(request, for: strongSelf, dueTo: httpError)
                switch result {
                case .retry:
                    context.restart()
                case .retryWithDelay(let delay):
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    context.restart()
                case .doNotRetry:
                    self?.deliver(request: request, response: response, data: data, error: httpError, downloadResult: downloadResult)
                case .doNotRetryWithError(let newError):
                    self?.deliver(request: request, response: response, data: data, error: newError, downloadResult: downloadResult.map { _ in .failure(newError) })
                }
            }
            return
        }
        self.deliver(request: request, response: response, data: data, error: httpError ?? error, downloadResult: downloadResult)
    }

    private func classifyError(error: Error?, response: HTTPURLResponse?) -> Error? {
        if let error = error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain {
                switch nsError.code {
                case NSURLErrorTimedOut: return STHTTPError.timeout
                case NSURLErrorCancelled: return STHTTPError.cancelled
                default: return STHTTPError.networkError(error)
                }
            }
            return error
        }
        if let response = response, response.statusCode >= 400 {
            return STHTTPError.serverError(response.statusCode)
        }
        return nil
    }

    private func deliver(
        request: STRequest,
        response: URLResponse?,
        data: Data?,
        error: Error?,
        downloadResult: Result<URL, Error>?
    ) {
        var finalData = data
        var finalError = error
        let httpResponse = response as? HTTPURLResponse

        // 业务信封解析：仅在无传输错误且有响应体时执行，避免把 transport/server 错误误判为业务码。
        if finalError == nil, let body = finalData, !body.isEmpty,
           let config = self.responseEnvelopeConfig {
            let parsed = STEnvelopeParser.parse(data: body, config: config, httpResponse: httpResponse)
            finalData = parsed.data
            if let businessError = parsed.error {
                finalError = businessError
                if let handler = self.networkErrorHandler {
                    DispatchQueue.main.async {
                        if parsed.isAuthExpired {
                            handler.handleAuthExpired(businessError, request: request, response: httpResponse)
                        } else {
                            handler.handleBusinessError(businessError, request: request, response: httpResponse)
                        }
                    }
                }
            }
        }

        self.logCompletion(request: request, response: response, data: finalData, error: finalError, downloadResult: downloadResult)
        if let dataRequest = request as? STDataRequest {
            dataRequest.didComplete(with: STHTTPResponse(data: finalData, response: response, error: finalError))
            self.eventMonitor.requestDidFinish(dataRequest)
        } else if let uploadRequest = request as? STUploadRequest {
            uploadRequest.didComplete(with: STHTTPResponse(data: finalData, response: response, error: finalError))
            self.eventMonitor.requestDidFinish(uploadRequest)
        } else if let streamRequest = request as? STDataStreamRequest {
            streamRequest.didFinish(error: finalError)
            self.eventMonitor.requestDidFinish(streamRequest)
        } else if let downloadRequest = request as? STDownloadRequest {
            if let result = downloadResult {
                downloadRequest.didComplete(with: result)
            } else if let error = error {
                downloadRequest.didComplete(with: .failure(error))
            } else {
                downloadRequest.didComplete(with: .failure(STHTTPError.noData))
            }
            self.eventMonitor.requestDidFinish(downloadRequest)
        }
    }

    public func st_checkNetworkStatus() -> STNetworkReachabilityStatus {
        return self.networkReachability.currentStatus
    }
}

// MARK: - URLSessionDelegate
extension STHTTPSession: URLSessionDelegate, URLSessionDataDelegate, URLSessionTaskDelegate, URLSessionDownloadDelegate {
    public func urlSession(_ session: URLSession,
                           didReceive challenge: URLAuthenticationChallenge,
                           completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard self.sslPinningConfig.enabled else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        if self.sslPinningConfig.allowInvalidCertificates {
            #if DEBUG
            // 仅 DEBUG 构建放行无效证书，便于本地联调；Release 构建忽略此开关，避免成为中间人攻击入口。
            STLog("[STHTTPSession] ⚠️ allowInvalidCertificates 已启用（仅 DEBUG 生效）：\(challenge.protectionSpace.host)")
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
            return
            #else
            assertionFailure("allowInvalidCertificates 在 Release 构建中被忽略；请勿在生产环境依赖此开关。")
            #endif
        }
        if self.sslPinningConfig.validateHost {
            let host = challenge.protectionSpace.host as CFString
            let policy = SecPolicyCreateSSL(true, host)
            SecTrustSetPolicies(serverTrust, policy)
        }
        var trustError: CFError?
        let trusted = SecTrustEvaluateWithError(serverTrust, &trustError)
        guard trusted else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let hasCertificatePins = !self.sslPinningConfig.certificates.isEmpty
        let hasPublicKeyPins = !self.sslPinningConfig.publicKeyHashes.isEmpty

        guard hasCertificatePins || hasPublicKeyPins else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        let serverCertificates = self.serverCertificates(from: serverTrust)
        if hasCertificatePins {
            for serverCertificate in serverCertificates where self.sslPinningConfig.certificates.contains(serverCertificate) {
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
                return
            }
        }

        if hasPublicKeyPins {
            let expectedPublicKeyHashes = Set(self.sslPinningConfig.publicKeyHashes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
            let serverPublicKeyHashes = self.serverPublicKeyHashes(from: serverTrust)
            if !serverPublicKeyHashes.isDisjoint(with: expectedPublicKeyHashes) {
                completionHandler(.useCredential, URLCredential(trust: serverTrust))
                return
            }
        }

        completionHandler(.cancelAuthenticationChallenge, nil)
    }

    private func serverCertificates(from trust: SecTrust) -> [Data] {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] else { return [] }
        return chain.map { SecCertificateCopyData($0) as Data }
    }

    private func serverPublicKeyHashes(from trust: SecTrust) -> Set<String> {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] else { return [] }

        var hashes: Set<String> = []
        for certificate in chain {
            guard let key = SecCertificateCopyKey(certificate) else {
                continue
            }
            var error: Unmanaged<CFError>?
            guard let publicKeyData = SecKeyCopyExternalRepresentation(key, &error) as Data? else {
                continue
            }

            let digest = SHA256.hash(data: publicKeyData)
            let digestData = Data(digest)
            hashes.insert(digestData.base64EncodedString().lowercased())
            hashes.insert(digestData.map { String(format: "%02x", $0) }.joined())
        }
        return hashes
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let request = self.peek(taskID: dataTask.taskIdentifier),
           let httpResponse = response as? HTTPURLResponse {
            self.eventMonitor.request(request, didReceiveHTTPResponse: httpResponse)
            if let stream = request as? STDataStreamRequest {
                stream.didReceiveHTTPResponse(httpResponse)
            }
        }
        completionHandler(.allow)
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if let stream = self.peek(taskID: dataTask.taskIdentifier) as? STDataStreamRequest {
            stream.didReceive(data)
            return
        }

        let request: STRequest? = self.withStateLock {
            var buffer = self.dataBuffersByTaskID[dataTask.taskIdentifier] ?? Data()
            buffer.append(data)
            self.dataBuffersByTaskID[dataTask.taskIdentifier] = buffer
            return self.requestsByTaskID[dataTask.taskIdentifier]
        }

        if let dataRequest = request as? STDataRequest {
            self.eventMonitor.request(dataRequest, didReceiveData: data)
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard let request = self.peek(taskID: task.taskIdentifier) as? STUploadRequest else { return }
        let progress = STUploadProgress(bytesWritten: totalBytesSent, totalBytes: totalBytesExpectedToSend)
        request.didUpdateProgress(progress)
        self.eventMonitor.request(request, didSendBytes: bytesSent, totalBytesSent: totalBytesSent, totalBytesExpected: totalBytesExpectedToSend)
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let request = self.peek(taskID: downloadTask.taskIdentifier) as? STDownloadRequest else { return }
        let progress = STDownloadProgress(bytesWritten: bytesWritten, totalBytesWritten: totalBytesWritten, totalBytesExpectedToWrite: totalBytesExpectedToWrite)
        request.didUpdateProgress(progress)
        self.eventMonitor.request(request, didWriteData: bytesWritten, totalWritten: totalBytesWritten, totalExpected: totalBytesExpectedToWrite)
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let request = self.peek(taskID: downloadTask.taskIdentifier) as? STDownloadRequest else { return }
        guard let httpResponse = downloadTask.response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            return
        }
        let destination = request.destination?(location, httpResponse) ?? location
        let options = request.downloadOptions
        let result: Result<URL, Error>
        do {
            if options.createIntermediateDirectories {
                let dir = destination.deletingLastPathComponent()
                if !FileManager.default.fileExists(atPath: dir.path) {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                }
            }
            if options.removePreviousFile, FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: location, to: destination)
            result = .success(destination)
        } catch {
            result = .failure(error)
        }
        self.withStateLock {
            self.dataBuffersByTaskID[downloadTask.taskIdentifier] = nil
            self.pendingDownloadResults[downloadTask.taskIdentifier] = result
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let taskID = task.taskIdentifier
        if let nsError = error as NSError?,
           let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
           let downloadRequest = self.peek(taskID: taskID) as? STDownloadRequest {
            downloadRequest.didReceiveResumeData(resumeData)
        }
        let pendingDownload = self.withStateLock {
            self.pendingDownloadResults.removeValue(forKey: taskID)
        }
        let (request, context, buffer) = self.consume(taskID: taskID)
        guard let request = request, let context = context else { return }
        let httpResponse = task.response as? HTTPURLResponse
        self.handleCompletion(request: request, context: context, response: httpResponse, data: buffer, error: error, downloadResult: pendingDownload)
    }
}

// MARK: - cURL 调试输出
/// 接口日志策略。默认 `.off`，需要时显式开启：
/// `STHTTPSession.shared.logging = .default`
public struct STHTTPLogConfig {
    public enum Verbosity {
        /// 完全关闭。
        case off
        /// 仅 method + url + status + 耗时。
        case basic
        /// + 请求 / 响应头。
        case headers
        /// + 请求体（cURL 形式）+ 失败响应体（截断）。
        case body
    }

    public var verbosity: Verbosity
    /// 单条日志中 body 的最大字节数，超出截断。
    public var maxBodyLength: Int
    /// 这些请求头的值会被替换为 ***。
    public var redactedHeaders: Set<String>
    /// 成功响应是否打印响应体（默认 false，避免 PII 落盘）。
    public var logResponseBodyOnSuccess: Bool

    public static let off = STHTTPLogConfig(verbosity: .off)
    /// 开箱即用配置：打印 cURL + 请求头 + 失败响应体，并默认脱敏认证信息。
    /// 成功响应体默认不打印（见 `logResponseBodyOnSuccess`），需时显式开启。
    public static let `default` = STHTTPLogConfig(
        verbosity: .body,
        redactedHeaders: ["Authorization", "Cookie", "Set-Cookie"]
    )
    /// 需要把 cURL 原样复制到终端复现请求时使用；不脱敏任何 header。
    public static let copyPaste = STHTTPLogConfig(verbosity: .body)

    public init(
        verbosity: Verbosity,
        maxBodyLength: Int = 4096,
        redactedHeaders: Set<String> = [],
        logResponseBodyOnSuccess: Bool = false
    ) {
        self.verbosity = verbosity
        self.maxBodyLength = maxBodyLength
        self.redactedHeaders = redactedHeaders
        self.logResponseBodyOnSuccess = logResponseBodyOnSuccess
    }
}

public extension URLRequest {
    /// 生成 cURL 命令字符串
    /// - Parameters:
    ///   - redactedHeaders: 这些 header 的值替换为 ***。大小写不敏感。
    ///   - maxBodyLength: body 最大长度，超出截断。
    func st_cURLDescription(redactedHeaders: Set<String> = [], maxBodyLength: Int = 4096) -> String {
        guard let url = self.url else { return "$ curl <invalid request>" }
        var lines: [String] = ["$ curl -v"]
        let method = self.httpMethod ?? "GET"
        if method != "GET" {
            lines.append("-X \(method)")
        }
        let redactedLower = Set(redactedHeaders.map { $0.lowercased() })
        if let headers = self.allHTTPHeaderFields, !headers.isEmpty {
            for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
                let display = redactedLower.contains(key.lowercased()) ? "***" : value
                let escaped = display.replacingOccurrences(of: "\"", with: "\\\"")
                lines.append("-H \"\(key): \(escaped)\"")
            }
        }
        if let body = self.httpBody, !body.isEmpty {
            let slice = body.prefix(maxBodyLength)
            if let str = String(data: slice, encoding: .utf8) {
                let escaped = str
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                let suffix = body.count > maxBodyLength ? "...<truncated \(body.count - maxBodyLength) bytes>" : ""
                lines.append("-d \"\(escaped)\(suffix)\"")
            } else {
                lines.append("--data-binary <\(body.count) bytes>")
            }
        }
        lines.append("\"\(url.absoluteString)\"")
        return lines.joined(separator: " \\\n\t")
    }
}

public extension STHTTPSession {
    /// 接口日志开关。DEBUG 默认 `.default`（cURL + 响应体，认证头脱敏），
    /// Release 强制 `.off` 且忽略显式赋值。宿主可在 App 启动时按需覆盖。
    var logging: STHTTPLogConfig {
        get { STHTTPSessionLogStorage.shared.config(for: self) }
        set {
            #if DEBUG
            STHTTPSessionLogStorage.shared.set(newValue, for: self)
            #else
            _ = newValue
            #endif
        }
    }
}

/// 用关联存储承载 logging 配置，避免在 STHTTPSession 主体里再加可变状态。
final class STHTTPSessionLogStorage {
    static let shared = STHTTPSessionLogStorage()
    private let lock = NSLock()
    private var configs: [ObjectIdentifier: STHTTPLogConfig] = [:]

    func config(for session: STHTTPSession) -> STHTTPLogConfig {
        self.lock.lock(); defer { self.lock.unlock() }
        #if DEBUG
        return self.configs[ObjectIdentifier(session)] ?? .default
        #else
        return .off
        #endif
    }

    func set(_ config: STHTTPLogConfig, for session: STHTTPSession) {
        self.lock.lock()
        self.configs[ObjectIdentifier(session)] = config
        self.lock.unlock()
    }
}

extension STHTTPSession {

    /// 在 adapt 完成、即将提交 task 之前调用。
    func logOutgoing(_ urlRequest: URLRequest, requestKind: String) {
        let config = self.logging
        guard config.verbosity != .off else { return }
        let url = urlRequest.url?.absoluteString ?? ""
        let method = urlRequest.httpMethod ?? "GET"
        let metadata: STLogger.Metadata = [
            "kind": requestKind,
            "method": method,
            "url": url
        ]
        let body: String
        switch config.verbosity {
        case .off:
            return
        case .basic:
            body = "→ [\(method)] \(url)"
        case .headers:
            var lines = ["→ [\(method)] \(url)"]
            let redacted = Set(config.redactedHeaders.map { $0.lowercased() })
            for (k, v) in (urlRequest.allHTTPHeaderFields ?? [:]).sorted(by: { $0.key < $1.key }) {
                let display = redacted.contains(k.lowercased()) ? "***" : v
                lines.append("  \(k): \(display)")
            }
            body = lines.joined(separator: "\n")
        case .body:
            body = urlRequest.st_cURLDescription(redactedHeaders: config.redactedHeaders, maxBodyLength: config.maxBodyLength)
        }
        STPersistentLog(body, level: .debug, metadata: metadata)
    }

    /// 在 deliver 之前调用，统一打印请求结果。
    func logCompletion(request: STRequest, response: URLResponse?, data: Data?, error: Error?, downloadResult: Result<URL, Error>?) {
        let config = self.logging
        guard config.verbosity != .off else { return }
        let httpResponse = response as? HTTPURLResponse
        let status = httpResponse?.statusCode ?? -1
        let url = request.urlRequest?.url?.absoluteString ?? httpResponse?.url?.absoluteString ?? ""
        let method = request.urlRequest?.httpMethod ?? "GET"
        let isFailure = error != nil || (httpResponse.map { $0.statusCode >= 400 } ?? true)

        var metadata: STLogger.Metadata = [
            "method": method,
            "url": url,
            "status": String(status)
        ]
        if let data = data {
            metadata["bytes"] = String(data.count)
        }
        if case .success(let fileURL)? = downloadResult {
            metadata["file"] = fileURL.path
        }

        var lines: [String] = ["← [\(status >= 0 ? String(status) : "ERR")] \(method) \(url)"]

        if config.verbosity == .headers || config.verbosity == .body, let httpResponse = httpResponse {
            let redacted = Set(config.redactedHeaders.map { $0.lowercased() })
            for (rawKey, rawValue) in httpResponse.allHeaderFields {
                guard let k = rawKey as? String, let v = rawValue as? String else { continue }
                let display = redacted.contains(k.lowercased()) ? "***" : v
                lines.append("  \(k): \(display)")
            }
        }

        if let error = error {
            lines.append("  error: \(error.localizedDescription)")
            metadata["error"] = String(describing: error)
        }

        if config.verbosity == .body {
            // 失败：截断后落盘；成功：默认不打印 body，除非用户显式开启。
            // 先用完整 data 解析 JSON 再截断格式化结果，避免截断后的半截 JSON 解析失败。
            let shouldLogBody = isFailure || config.logResponseBodyOnSuccess
            if shouldLogBody, let data = data, !data.isEmpty {
                if let pretty = Self.st_prettyPrintedJSON(data) {
                    let truncated = pretty.count > config.maxBodyLength
                        ? String(pretty.prefix(config.maxBodyLength)) + "...<truncated>"
                        : pretty
                    lines.append("  body (json):\n\(truncated)")
                } else {
                    let suffix = data.count > config.maxBodyLength ? "...<truncated \(data.count - config.maxBodyLength) bytes>" : ""
                    let slice = data.prefix(config.maxBodyLength)
                    if let str = String(data: slice, encoding: .utf8) {
                        lines.append("  body: \(str)\(suffix)")
                    } else {
                        lines.append("  body: <\(data.count) bytes binary>")
                    }
                }
            }
        }

        let level: STLogLevel = isFailure ? .error : .info
        STPersistentLog(lines.joined(separator: "\n"), level: level, metadata: metadata)
    }

    /// 把 JSON 响应体格式化输出；非 JSON 时返回 nil 走原始字符串分支。
    private static func st_prettyPrintedJSON(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let string = String(data: pretty, encoding: .utf8) else { return nil }
        return string
    }
}
