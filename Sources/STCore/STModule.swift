//
//  STModule.swift
//  STCore
//

import Foundation

/// 模块启动上下文，由宿主在 `STBootstrap.start` 时注入。
public struct STBootstrapContext: Sendable {

    /// 启动参数（`ProcessInfo.processInfo.arguments`）。
    public let launchArguments: [String]
    /// 环境变量（`ProcessInfo.processInfo.environment`）。
    public let environment: [String: String]
    /// 是否 Debug 构建。
    public let isDebugBuild: Bool
    /// 宿主注入的环境配置。nil 表示由 `STBootstrap.start` 在宿主已安装配置时解析；
    /// 未安装时保持 nil，不阻断无配置的启动路径。
    public let configuration: STAppConfiguration?

    /// 非 throwing：构造本身不解析配置，避免未安装配置时破坏既有调用方。
    public init(
        launchArguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDebugBuild: Bool = {
            #if DEBUG
            return true
            #else
            return false
            #endif
        }(),
        configuration: STAppConfiguration? = nil
    ) {
        self.launchArguments = launchArguments
        self.environment = environment
        self.isDebugBuild = isDebugBuild
        self.configuration = configuration
    }
}

/// 可插拔的启动模块。
///
/// 生命周期由 `STBootstrap` 驱动，分两阶段：
/// 1. `registerServices(in:)`：同步注册依赖，此时应只做容器写入；
/// 2. `start(context:container:)`：异步启动，按 `priority` 升序依次执行，
///    可在此解析前序模块注册的依赖。
///
/// 启动失败时 `stop()` 会被逆序调用，用于释放已占用的资源。
public protocol STModule {

    /// 唯一标识，用于去重与错误上报，默认取类型名。
    var identifier: String { get }

    /// 启动优先级，数值越小越先启动，默认 0。
    var priority: Int { get }

    /// 注册依赖。
    func registerServices(in container: STContainer)

    /// 启动模块。
    func start(context: STBootstrapContext, container: STContainer) async throws

    /// 停止模块，默认无操作。
    func stop()
}

public extension STModule {

    var identifier: String { String(describing: Self.self) }

    var priority: Int { 0 }

    func registerServices(in container: STContainer) {}

    func start(context: STBootstrapContext, container: STContainer) async throws {}

    func stop() {}
}
