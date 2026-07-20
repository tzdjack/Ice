//
//  EventMonitor.swift
//  Ice
//


import Cocoa
import Combine

final class EventMonitor {
    private let mask: NSEvent.EventTypeMask
    private let handler: (NSEvent) -> NSEvent?
    private var localMonitor: Any?
    private var globalMonitor: Any?

    init(mask: NSEvent.EventTypeMask, handler: @escaping (_ event: NSEvent) -> NSEvent?) {
        self.mask = mask
        self.handler = handler
    }

    deinit {
        stop()
    }

    func start() {
        guard localMonitor == nil else {
            return
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: mask,
            handler: handler
        )
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: mask,
            handler: { _ = self.handler($0) }
        )
    }

    func stop() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
    }
}

extension EventMonitor {
    struct EventPublisher: Publisher {
        typealias Output = NSEvent
        typealias Failure = Never

        let mask: NSEvent.EventTypeMask

        func receive<S: Subscriber<Output, Failure>>(subscriber: S) {
            let subscription = EventSubscription(mask: mask, subscriber: subscriber)
            subscriber.receive(subscription: subscription)
        }
    }

    static func publisher(for mask: NSEvent.EventTypeMask) -> EventPublisher {
        EventPublisher(mask: mask)
    }
}

extension EventMonitor.EventPublisher {
    private final class EventSubscription<S: Subscriber<Output, Failure>>: Subscription {
        var subscriber: S?
        let monitor: EventMonitor

        init(mask: NSEvent.EventTypeMask, subscriber: S) {
            self.subscriber = subscriber
            self.monitor = EventMonitor(mask: mask) { event in
                _ = subscriber.receive(event)
                return event
            }
            monitor.start()
        }

        func request(_ demand: Subscribers.Demand) { }

        func cancel() {
            monitor.stop()
            subscriber = nil
        }
    }
}

extension EventMonitor {
    final class RunLoopMonitor {
        private let runLoop = CFRunLoopGetCurrent()
        private let mode: RunLoop.Mode
        private let handler: (NSEvent) -> NSEvent?
        private let observer: CFRunLoopObserver

        init(
            mask: NSEvent.EventTypeMask,
            mode: RunLoop.Mode,
            handler: @escaping (_ event: NSEvent) -> NSEvent?
        ) {
            self.mode = mode
            self.handler = handler
            self.observer = CFRunLoopObserverCreateWithHandler(
                kCFAllocatorDefault,
                CFRunLoopActivity.beforeSources.rawValue,
                true,
                0
            ) { _, _ in
                var events = [NSEvent]()

                while let event = NSApp.nextEvent(matching: .any, until: nil, inMode: .default, dequeue: true) {
                    events.append(event)
                }

                for event in events {
                    var handledEvent: NSEvent?

                    if !mask.contains(NSEvent.EventTypeMask(rawValue: 1 << event.type.rawValue)) {
                        handledEvent = event
                    } else if let eventFromHandler = handler(event) {
                        handledEvent = eventFromHandler
                    }

                    guard let handledEvent else {
                        continue
                    }

                    NSApp.postEvent(handledEvent, atStart: false)
                }
            }
        }

        deinit {
            stop()
        }

        func start() {
            CFRunLoopAddObserver(
                runLoop,
                observer,
                CFRunLoopMode(mode.rawValue as CFString)
            )
        }

        func stop() {
            CFRunLoopRemoveObserver(
                runLoop,
                observer,
                CFRunLoopMode(mode.rawValue as CFString)
            )
        }
    }

    struct RunLoopEventPublisher: Publisher {
        typealias Output = NSEvent
        typealias Failure = Never

        let mask: NSEvent.EventTypeMask
        let mode: RunLoop.Mode

        func receive<S: Subscriber<Output, Failure>>(subscriber: S) {
            let subscription = RunLoopEventSubscription(mask: mask, mode: mode, subscriber: subscriber)
            subscriber.receive(subscription: subscription)
        }
    }

    static func publisher(for mask: NSEvent.EventTypeMask, mode: RunLoop.Mode) -> RunLoopEventPublisher {
        RunLoopEventPublisher(mask: mask, mode: mode)
    }
}

extension EventMonitor.RunLoopEventPublisher {
    private final class RunLoopEventSubscription<S: Subscriber<Output, Failure>>: Subscription {
        var subscriber: S?
        let monitor: EventMonitor.RunLoopMonitor

        init(mask: NSEvent.EventTypeMask, mode: RunLoop.Mode, subscriber: S) {
            self.subscriber = subscriber
            self.monitor = EventMonitor.RunLoopMonitor(mask: mask, mode: mode) { event in
                _ = subscriber.receive(event)
                return event
            }
            monitor.start()
        }

        func request(_ demand: Subscribers.Demand) { }

        func cancel() {
            monitor.stop()
            subscriber = nil
        }
    }
}