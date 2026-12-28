import AppKit
import AVFoundation
import Observation

/// What still has to be switched on before dictation works.
@MainActor @Observable
final class Setup {
    var microphone = false
    var accessibility = false
    var modelFailed = false

    var ready: Bool { microphone && accessibility && !modelFailed }

    func refresh(keysRunning: Bool) {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if mic != microphone { microphone = mic }
        if keysRunning != accessibility { accessibility = keysRunning }
    }

    func openMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Task { _ = await AVCaptureDevice.requestAccess(for: .audio) }
        } else { open("Privacy_Microphone") }
    }

    func openAccessibility() { open("Privacy_Accessibility") }

    private func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
