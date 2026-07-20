//
//  Logging.swift
//  Ice
//


import OSLog

struct Logger {
    private let base: os.Logger

    init(category: String) {
        self.base = os.Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.jordanbaird.Ice", category: category)
    }

    func info(_ message: String) { base.info("\(message, privacy: .public)") }
    func debug(_ message: String) { base.debug("\(message, privacy: .public)") }
    func error(_ message: String) { base.error("\(message, privacy: .public)") }
    func warning(_ message: String) { base.warning("\(message, privacy: .public)") }
}