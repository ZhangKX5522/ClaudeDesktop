import Foundation
import AppKit
import IOKit.pwr_mgt
import Observation

/// Prevents macOS display dimming and idle system sleep while the app is active in the foreground.
/// Immediately releases all assertions when the app resigns active, hides, or terminates.
@Observable
@MainActor
final class SleepPreventionManager {
    private(set) var isForegroundActive: Bool = false
    private(set) var isPreventingSleep: Bool = false
    private(set) var activeAssertionID: IOPMAssertionID?
    private(set) var lastStateChangedAt: Date = Date()

    var isEnabled: Bool = true {
        didSet {
            reconcileAssertionState()
        }
    }

    private final class CleanupResources: @unchecked Sendable {
        var assertionID: IOPMAssertionID?
        var processActivityToken: NSObjectProtocol?
        var observers: [NSObjectProtocol] = []

        func releaseAll(removeObservers: Bool) {
            if removeObservers {
                let nc = NotificationCenter.default
                for observer in observers {
                    nc.removeObserver(observer)
                }
                observers.removeAll()
            }
            if let id = assertionID {
                IOPMAssertionRelease(id)
                assertionID = nil
            }
            if let token = processActivityToken {
                ProcessInfo.processInfo.endActivity(token)
                processActivityToken = nil
            }
        }
    }

    private let resources = CleanupResources()

    init() {
        setupLifecycleObservers()
        isForegroundActive = NSApplication.shared.isActive
        reconcileAssertionState()
    }

    deinit {
        resources.releaseAll(removeObservers: true)
    }

    private func setupLifecycleObservers() {
        let nc = NotificationCenter.default

        resources.observers.append(
            nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isForegroundActive = true
                    self?.reconcileAssertionState()
                }
            }
        )

        resources.observers.append(
            nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isForegroundActive = false
                    self?.reconcileAssertionState()
                }
            }
        )

        resources.observers.append(
            nc.addObserver(forName: NSApplication.didHideNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isForegroundActive = false
                    self?.reconcileAssertionState()
                }
            }
        )

        resources.observers.append(
            nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isForegroundActive = false
                    self?.releaseAssertions()
                }
            }
        )
    }

    func refreshForegroundStatus() {
        isForegroundActive = NSApplication.shared.isActive
        reconcileAssertionState()
    }

    private func reconcileAssertionState() {
        if isEnabled && isForegroundActive {
            acquireAssertionsIfNeeded()
        } else {
            releaseAssertions()
        }
    }

    private func acquireAssertionsIfNeeded() {
        guard !isPreventingSleep else { return }

        var newAssertionID: IOPMAssertionID = 0
        let reason = "Claude Desktop is active in the foreground" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &newAssertionID
        )

        if result == kIOReturnSuccess {
            activeAssertionID = newAssertionID
            resources.assertionID = newAssertionID
        }

        let token = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled, .userInitiated],
            reason: "Claude Desktop foreground session active"
        )
        resources.processActivityToken = token

        isPreventingSleep = (activeAssertionID != nil || resources.processActivityToken != nil)
        lastStateChangedAt = Date()
    }

    func releaseAssertions() {
        resources.releaseAll(removeObservers: false)
        activeAssertionID = nil
        if isPreventingSleep {
            isPreventingSleep = false
            lastStateChangedAt = Date()
        }
    }
}
