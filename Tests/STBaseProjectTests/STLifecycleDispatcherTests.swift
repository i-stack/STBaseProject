//
//  STLifecycleDispatcherTests.swift
//  STBaseProjectTests
//

import XCTest
@testable import STBaseProject

final class STLifecycleDispatcherTests: XCTestCase {

    func testForEachReceivesObserversInAddOrder() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        let first = EventSink(name: "first")
        let second = EventSink(name: "second")
        dispatcher.add(first)
        dispatcher.add(second)

        var received: [String] = []
        dispatcher.forEach { received.append($0.name) }

        XCTAssertEqual(received, ["first", "second"])
    }

    func testDuplicateAddIsIgnored() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        let sink = EventSink(name: "sink")
        dispatcher.add(sink)
        dispatcher.add(sink)

        var count = 0
        dispatcher.forEach { _ in count += 1 }

        XCTAssertEqual(dispatcher.count, 1)
        XCTAssertEqual(count, 1)
    }

    func testRemoveObserver() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        let sink = EventSink(name: "sink")
        dispatcher.add(sink)

        dispatcher.remove(sink)

        var count = 0
        dispatcher.forEach { _ in count += 1 }
        XCTAssertEqual(count, 0)
        XCTAssertEqual(dispatcher.count, 0)
    }

    func testDeallocatedObserverIsDropped() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        weak var weakSink: EventSink?

        do {
            let sink = EventSink(name: "temporary")
            weakSink = sink
            dispatcher.add(sink)
            XCTAssertEqual(dispatcher.count, 1)
        }

        XCTAssertNil(weakSink, "观察者应被弱引用")

        var count = 0
        dispatcher.forEach { _ in count += 1 }
        XCTAssertEqual(count, 0)
        XCTAssertEqual(dispatcher.count, 0)
    }

    func testCountTracksAliveObservers() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        XCTAssertEqual(dispatcher.count, 0)

        let first = EventSink(name: "first")
        let second = EventSink(name: "second")
        dispatcher.add(first)
        dispatcher.add(second)
        XCTAssertEqual(dispatcher.count, 2)

        dispatcher.remove(first)
        XCTAssertEqual(dispatcher.count, 1)
    }

    func testForEachAllowsObserverMutationFromCallback() {
        let dispatcher = STLifecycleDispatcher<EventSink>()
        let first = EventSink(name: "first")
        let second = EventSink(name: "second")
        let third = EventSink(name: "third")
        dispatcher.add(first)
        dispatcher.add(second)

        var firstPass: [String] = []
        dispatcher.forEach { observer in
            firstPass.append(observer.name)
            if observer === first {
                dispatcher.remove(second)
                dispatcher.add(third)
            }
        }

        var secondPass: [String] = []
        dispatcher.forEach { secondPass.append($0.name) }

        XCTAssertEqual(firstPass, ["first", "second"])
        XCTAssertEqual(secondPass, ["first", "third"])
    }
}

// MARK: - 测试替身

private final class EventSink {

    let name: String

    init(name: String) {
        self.name = name
    }
}
