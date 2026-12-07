//
//  FunctionKeyMode.swift
//  SlackowWall
//

import AppKit
import Combine
import IOKit
import IOKit.hidsystem

/// Temporarily enables standard function keys while a tracked instance is focused.
final class FunctionKeyMode {
    static let shared = FunctionKeyMode()

    private var observers: [Any] = []
    private var settingsObserver: AnyCancellable?
    private var instancesObserver: AnyCancellable?
    private lazy var modeSession = FunctionKeyModeSession(read: readMode, write: writeMode)

    private init() {}

    func start() {
        guard settingsObserver == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) {
                [weak self] _ in self?.update()
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) {
                [weak self] _ in self?.update()
            },
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) {
                [weak self] _ in self?.modeSession.restore()
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
                [weak self] _ in self?.update()
            },
            center.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) {
                [weak self] _ in self?.modeSession.restore()
            },
            center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) {
                [weak self] _ in self?.update()
            },
        ]
        settingsObserver = Settings.shared.$preferences.map { $0.behavior.standardFunctionKeys }
            .removeDuplicates().sink { [weak self] _ in
                DispatchQueue.main.async { [weak self] in self?.update() }
            }
        instancesObserver = TrackingManager.shared.$trackedInstances.sink { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.update() }
        }
    }

    func stop() {
        settingsObserver = nil
        instancesObserver = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        modeSession.restore()
    }

    private func update() {
        guard settingsObserver != nil else { return }
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focused =
            pid.map { pid in
                TrackingManager.shared.trackedInstances.contains { $0.pid == pid }
            } ?? false
        guard Settings[\.behavior].standardFunctionKeys && focused else {
            modeSession.restore()
            return
        }
        modeSession.enable()
    }

    private func withHIDSystem<T>(_ body: (io_connect_t) -> T?) -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = IO_OBJECT_NULL
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS
        else { return nil }
        defer { IOServiceClose(connection) }
        return body(connection)
    }

    private func readMode() -> Int32? {
        withHIDSystem { connection in
            var value: Int32 = 0
            var size: IOByteCount = 0
            let result = IOHIDGetParameter(
                connection, "HIDFKeyMode" as CFString, IOByteCount(MemoryLayout<Int32>.size), &value, &size)
            return result == KERN_SUCCESS && size == MemoryLayout<Int32>.size ? value : nil
        }
    }

    private func writeMode(_ mode: Int32) -> Bool {
        withHIDSystem { connection in
            var value = mode
            return IOHIDSetParameter(
                connection, "HIDFKeyMode" as CFString, &value, IOByteCount(MemoryLayout<Int32>.size)) == KERN_SUCCESS
        } ?? false
    }
}

/// Tracks only mode changes made by this app and leaves external changes alone.
final class FunctionKeyModeSession {
    private let read: () -> Int32?
    private let write: (Int32) -> Bool
    private var previousMode: Int32?

    init(read: @escaping () -> Int32?, write: @escaping (Int32) -> Bool) {
        self.read = read
        self.write = write
    }

    func enable() {
        guard previousMode == nil, let mode = read(), mode != 1 else { return }
        if write(1) { previousMode = mode }
    }

    func restore() {
        guard let previousMode, let current = read() else { return }
        if current == 1 && !write(previousMode) { return }
        self.previousMode = nil
    }
}
