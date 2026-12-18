//
//  STLifecycleDispatcher.swift
//  STBaseProject
//

import Foundation

/// 弱引用观察者集合。
///
/// 观察者销毁后自动清理，不产生循环引用；同一实例重复添加会被忽略。
public final class STLifecycleDispatcher<Observer: AnyObject>: @unchecked Sendable {

    private final class WeakBox {

        weak var value: Observer?

        init(_ value: Observer) {
            self.value = value
        }
    }

    private let lock = NSRecursiveLock()
    private var boxes: [WeakBox] = []

    public init() {}

    /// 存活观察者数量。
    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        pruneLocked()
        return boxes.count
    }

    /// 添加观察者；重复添加同一实例会被忽略。
    public func add(_ observer: Observer) {
        lock.lock()
        defer { lock.unlock() }
        pruneLocked()
        guard !boxes.contains(where: { $0.value === observer }) else { return }
        boxes.append(WeakBox(observer))
    }

    /// 移除观察者。
    public func remove(_ observer: Observer) {
        lock.lock()
        defer { lock.unlock() }
        boxes.removeAll { $0.value == nil || $0.value === observer }
    }

    /// 按添加顺序遍历存活观察者。
    public func forEach(_ body: (Observer) -> Void) {
        lock.lock()
        pruneLocked()
        let alive = boxes.compactMap(\.value)
        lock.unlock()
        alive.forEach(body)
    }

    // MARK: - 私有

    private func pruneLocked() {
        boxes.removeAll { $0.value == nil }
    }
}
