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
    private var isAwake = true
    private var isSessionActive = true
    private var restoreRetry: DispatchWorkItem?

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
                [weak self] _ in
                self?.isAwake = false
                self?.update()
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
                [weak self] _ in
                self?.isAwake = true
                self?.update()
            },
            center.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) {
                [weak self] _ in
                self?.isSessionActive = false
                self?.update()
            },
            center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) {
                [weak self] _ in
                self?.isSessionActive = true
                self?.update()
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
        restoreRetry?.cancel()
        restoreRetry = nil
        settingsObserver = nil
        instancesObserver = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        if !modeSession.restore() {
            LogManager.shared.appendLog("Could not restore the previous function key mode")
        }
    }

    private func update() {
        guard settingsObserver != nil else { return }
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focused =
            pid.map { pid in
                TrackingManager.shared.trackedInstances.contains { $0.pid == pid }
            } ?? false
        guard isAwake && isSessionActive && Settings[\.behavior].standardFunctionKeys && focused else {
            if !modeSession.restore() { scheduleRestoreRetry() }
            return
        }
        restoreRetry?.cancel()
        restoreRetry = nil
        modeSession.enable()
    }

    private func scheduleRestoreRetry() {
        guard restoreRetry == nil else { return }
        let retry = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.restoreRetry = nil
            self.update()
        }
        restoreRetry = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: retry)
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
            var value: Unmanaged<CFTypeRef>?
            guard IOHIDCopyCFTypeParameter(connection, "HIDFKeyMode" as CFString, &value) == KERN_SUCCESS,
                let number = value?.takeRetainedValue() as? NSNumber
            else { return nil }
            return number.int32Value
        }
    }

    private func writeMode(_ mode: Int32) -> Bool {
        withHIDSystem { connection in
            IOHIDSetCFTypeParameter(connection, "HIDFKeyMode" as CFString, NSNumber(value: mode)) == KERN_SUCCESS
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

    @discardableResult func restore() -> Bool {
        guard let previousMode else { return true }
        guard let current = read() else { return false }
        if current == 1 && !write(previousMode) { return false }
        self.previousMode = nil
        return true
    }
}
