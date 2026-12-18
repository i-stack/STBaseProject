//
//  STLifecycleDispatcher.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2025/9/8.
//

import Foundation

/// 弱引用观察者集合。
///
/// 观察者销毁后自动清理，不产生循环引用；同一实例重复添加会被忽略。
/// 泛型参数类型擦除为 `AnyObject` 存储，以支持协议存在类型（`any STAppLifecycleObserver`）。
public final class STLifecycleDispatcher<Observer>: @unchecked Sendable {

    private final class WeakBox {

        weak var value: AnyObject?

        init(_ value: AnyObject) {
            self.value = value
        }
    }

    private let lock = NSLock()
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
        let object = observer as AnyObject
        lock.lock()
        defer { lock.unlock() }
        pruneLocked()
        guard !boxes.contains(where: { $0.value === object }) else { return }
        boxes.append(WeakBox(object))
    }

    /// 移除观察者。
    public func remove(_ observer: Observer) {
        let object = observer as AnyObject
        lock.lock()
        defer { lock.unlock() }
        boxes.removeAll { $0.value == nil || $0.value === object }
    }

    /// 按添加顺序遍历存活观察者。
    public func forEach(_ body: (Observer) -> Void) {
        lock.lock()
        pruneLocked()
        let alive = boxes.compactMap { $0.value as? Observer }
        lock.unlock()
        alive.forEach(body)
    }

    private func pruneLocked() {
        boxes.removeAll { $0.value == nil }
    }
}
