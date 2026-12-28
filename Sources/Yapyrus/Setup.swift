import AppKit
import AVFoundation
import Observation
import ServiceManagement

@MainActor @Observable
final class Setup {
    var microphone = false
    var accessibility = false
    var modelFailed = false
    @ObservationIgnored private let guide = SetupGuide()

    var ready: Bool { microphone && accessibility && !modelFailed }

    func refresh(keysRunning: Bool) {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if mic != microphone { microphone = mic }
        if keysRunning != accessibility { accessibility = keysRunning }
    }

    func openMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Task { _ = await AVCaptureDevice.requestAccess(for: .audio) }
        } else {
            Self.open("Privacy_Microphone")
            guide.show(.microphone, isOn: { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }, openPane: { Self.open("Privacy_Microphone") })
        }
    }

    /// Asking is what puts Yapyrus in the list. macOS shows its own box, and the guide takes over from there.
    func openAccessibility() {
        guard !AXIsProcessTrusted() else { return }
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        guide.show(.accessibility, isOn: { AXIsProcessTrusted() }, openPane: { Self.open("Privacy_Accessibility") })
    }

    static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

/// Opening by itself when you log in. macOS keeps the setting, and lists it in System Settings > General > Login Items.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns whether it worked.
    static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { NSLog("Yapyrus: login item: \(error)") }
        return isOn == on
    }
}
