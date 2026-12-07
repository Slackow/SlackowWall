//
//  MinecraftMouseFixes.swift
//  SlackowWall
//

import AppKit
import Combine
import CoreGraphics

/// Prevents macOS from changing Minecraft's click and scroll behavior.
final class MinecraftMouseFixes {
    static let shared = MinecraftMouseFixes()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var settingsObserver: AnyCancellable?

    private init() {}

    func start() {
        guard settingsObserver == nil else { return }
        settingsObserver = Settings.shared.$preferences
            .map { $0.behavior }
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { [weak self] in self?.update() }
            }
    }

    func update() {
        guard settingsObserver != nil else { return }
        let settings = Settings[\.behavior]
        guard settings.fixControlClick || settings.fixShiftScroll else {
            stopTap()
            return
        }
        guard eventTap == nil else { return }

        let mask = CGEventMask(
            (1 << CGEventType.leftMouseDown.rawValue)
                | (1 << CGEventType.leftMouseUp.rawValue)
                | (1 << CGEventType.scrollWheel.rawValue))
        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    let manager = Unmanaged<MinecraftMouseFixes>.fromOpaque(context).takeUnretainedValue()
                    return manager.handle(type: type, event: event)
                },
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            LogManager.shared.appendLog("Could not enable Minecraft mouse fixes; check Accessibility permission")
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        settingsObserver = nil
        stopTap()
    }

    private func stopTap() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            TrackingManager.shared.trackedInstances.contains(where: { $0.pid == pid })
        else { return Unmanaged.passUnretained(event) }

        let settings = Settings[\.behavior]
        Self.apply(to: event, type: type, controlClick: settings.fixControlClick, shiftScroll: settings.fixShiftScroll)
        return Unmanaged.passUnretained(event)
    }

    static func apply(to event: CGEvent, type: CGEventType, controlClick: Bool, shiftScroll: Bool) {
        if controlClick && (type == .leftMouseDown || type == .leftMouseUp) {
            event.flags.remove(.maskControl)
        } else if shiftScroll && type == .scrollWheel {
            event.flags.remove(.maskShift)
        }
    }
}
