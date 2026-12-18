//
//  STBootstrap.swift
//  STCore
//

import Foundation

/// 启动编排器：按优先级依次注册依赖、启动模块。
///
/// 用法：
/// ```swift
/// let bootstrap = STBootstrap()
/// try bootstrap.register(NetworkModule())
/// try bootstrap.register(StorageModule())
/// try await bootstrap.start()
/// ```
public final class STBootstrap: @unchecked Sendable {

    /// 启动失败后的处理策略。
    public enum FailurePolicy {
        /// 立即失败：停止已启动模块并抛出错误，后续模块不再启动。
        case failFast
        /// 继续启动：记录失败模块，全部执行完后统一抛错。
        case `continue`
    }

    /// 启动状态。
    public enum State {
        case idle
        case starting
        case started
        case failed
    }

    public let container: STContainer

    private let policy: FailurePolicy
    private let lock = NSRecursiveLock()
    private var modules: [any STModule] = []
    private var currentState: State = .idle

    public init(container: STContainer = .shared, failurePolicy: FailurePolicy = .failFast) {
        self.container = container
        self.policy = failurePolicy
    }

    public var state: State {
        lock.lock()
        defer { lock.unlock() }
        return currentState
    }

    /// 已注册模块的标识（按注册顺序）。
    public var registeredIdentifiers: [String] {
        lock.lock()
        defer { lock.unlock() }
        return modules.map(\.identifier)
    }

    // MARK: - 注册

    /// 注册模块；标识重复时抛出 `STBootstrapError.duplicateModule`。
    public func register(_ module: any STModule) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !modules.contains(where: { $0.identifier == module.identifier }) else {
            throw STBootstrapError.duplicateModule(module.identifier)
        }
        modules.append(module)
    }

    // MARK: - 启动

    /// 启动全部模块。重复调用无副作用。
    public func start(context: STBootstrapContext = STBootstrapContext()) async throws {
        lock.lock()
        let pending = modules
        let canStart = currentState == .idle
        if canStart { currentState = .starting }
        lock.unlock()

        guard canStart else { return }

        let ordered = pending.enumerated()
            .sorted { ($0.element.priority, $0.offset) < ($1.element.priority, $1.offset) }
            .map(\.element)

        // 阶段一：依赖注册（同步，全部模块先于任何启动）。
        for module in ordered {
            module.registerServices(in: container)
        }

        // 阶段二：按序启动。
        var started: [any STModule] = []
        var failures: [STModuleFailure] = []

        for module in ordered {
            do {
                try await module.start(context: context)
                started.append(module)
            } catch {
                failures.append(
                    STModuleFailure(identifier: module.identifier, message: error.localizedDescription)
                )
                if policy == .failFast {
                    stopInReverse(started)
                    lock.lock()
                    currentState = .failed
                    lock.unlock()
                    throw STBootstrapError.moduleFailed(failures[0])
                }
            }
        }

        lock.lock()
        currentState = failures.isEmpty ? .started : .failed
        lock.unlock()

        if !failures.isEmpty {
            throw STBootstrapError.modulesFailed(failures)
        }
    }

    // MARK: - 私有

    private func stopInReverse(_ started: [any STModule]) {
        for module in started.reversed() {
            module.stop()
        }
    }
}
