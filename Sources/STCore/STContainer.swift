//
//  STContainer.swift
//  STCore
//

import Foundation

/// 轻量依赖注入容器。
///
/// 用法：
/// ```swift
/// STContainer.shared.register(UserRepository.self) { _ in UserRepositoryImpl() }
/// let repo = try STContainer.shared.resolve(UserRepository.self)
/// ```
///
/// 并发说明：内部状态由 `NSRecursiveLock` 保护，允许在工厂闭包中继续 `resolve` 其它依赖；
/// 注册的工厂闭包应保持无副作用。
public final class STContainer: @unchecked Sendable {

    /// 对象生命周期。
    public enum Scope {
        /// 单例：首次解析时创建，之后复用。
        case singleton
        /// 瞬态：每次解析都创建新实例。
        case transient
    }

    private struct Key: Hashable {
        let type: ObjectIdentifier
        let typeName: String
        let name: String?

        var displayName: String {
            guard let name else { return typeName }
            return "\(typeName)#\(name)"
        }
    }

    private final class Entry {
        let scope: Scope
        let factory: (STContainer) throws -> Any

        init(scope: Scope, factory: @escaping (STContainer) throws -> Any) {
            self.scope = scope
            self.factory = factory
        }
    }

    /// 全局共享容器。
    public static let shared = STContainer()

    private let lock = NSRecursiveLock()
    private var entries: [Key: Entry] = [:]
    private var instances: [Key: Any] = [:]
    /// 线程内的解析路径，用于检测循环依赖。
    private let resolutionStackKey: String

    public init() {
        resolutionStackKey = "STContainer.resolutionStack.\(UUID().uuidString)"
    }

    // MARK: - 注册

    /// 注册类型与其工厂。
    /// - Parameters:
    ///   - type: 用于解析的键类型，默认为工厂返回类型本身。
    ///   - name: 同一类型多份注册时的区分标识。
    ///   - scope: 生命周期，默认单例。
    ///   - factory: 实例工厂，可在此解析其它依赖。
    public func register<T>(
        _ type: T.Type = T.self,
        name: String? = nil,
        scope: Scope = .singleton,
        factory: @escaping (STContainer) throws -> T
    ) {
        let key = Key(type: ObjectIdentifier(type), typeName: String(describing: type), name: name)
        lock.lock()
        defer { lock.unlock() }
        entries[key] = Entry(scope: scope, factory: factory)
        instances[key] = nil
    }

    /// 注册一个现成实例（等价于单例）。
    public func register<T>(_ instance: T, as type: T.Type = T.self, name: String? = nil) {
        register(type, name: name, scope: .singleton) { _ in instance }
    }

    // MARK: - 解析

    /// 解析依赖；未注册或工厂抛错时抛出 `STContainerError`。
    public func resolve<T>(_ type: T.Type = T.self, name: String? = nil) throws -> T {
        let key = Key(type: ObjectIdentifier(type), typeName: String(describing: type), name: name)
        lock.lock()
        defer { lock.unlock() }

        if let cached = instances[key] {
            guard let typed = cached as? T else {
                throw STContainerError.typeMismatch(key.displayName)
            }
            return typed
        }

        guard let entry = entries[key] else {
            throw STContainerError.notRegistered(key.displayName)
        }

        let path = resolutionPath()
        if path.contains(key.displayName) {
            throw STContainerError.circularDependency(path + [key.displayName])
        }

        Thread.current.threadDictionary[resolutionStackKey] = path + [key.displayName]
        defer {
            if path.isEmpty {
                Thread.current.threadDictionary.removeObject(forKey: resolutionStackKey)
            } else {
                Thread.current.threadDictionary[resolutionStackKey] = path
            }
        }

        let value = try entry.factory(self)
        guard let typed = value as? T else {
            throw STContainerError.typeMismatch(key.displayName)
        }
        if entry.scope == .singleton {
            instances[key] = typed
        }
        return typed
    }

    /// 解析依赖；未注册时返回 `nil`，工厂抛错同样吞掉（仅用于可选依赖场景）。
    public func resolveOptional<T>(_ type: T.Type = T.self, name: String? = nil) -> T? {
        try? resolve(type, name: name)
    }

    // MARK: - 查询与清理

    public func isRegistered<T>(_ type: T.Type = T.self, name: String? = nil) -> Bool {
        let key = Key(type: ObjectIdentifier(type), typeName: String(describing: type), name: name)
        lock.lock()
        defer { lock.unlock() }
        return entries[key] != nil
    }

    /// 移除注册及其已缓存实例。
    public func unregister<T>(_ type: T.Type = T.self, name: String? = nil) {
        let key = Key(type: ObjectIdentifier(type), typeName: String(describing: type), name: name)
        lock.lock()
        defer { lock.unlock() }
        entries[key] = nil
        instances[key] = nil
    }

    /// 清空所有注册与实例（多见于测试与热重启场景）。
    public func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
        instances.removeAll()
    }

    // MARK: - 私有

    private func resolutionPath() -> [String] {
        Thread.current.threadDictionary[resolutionStackKey] as? [String] ?? []
    }
}
