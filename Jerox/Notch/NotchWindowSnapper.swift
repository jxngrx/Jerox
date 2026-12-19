import AppKit
import ApplicationServices

enum WindowSnapPosition: String, CaseIterable, Identifiable {
    case leftHalf = "Left Half"
    case rightHalf = "Right Half"
    case leftThird = "Left Third"
    case rightThird = "Right Third"
    case center = "Center"
    case maximize = "Maximize"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .leftThird: "rectangle.leadingthird.inset.filled"
        case .rightThird: "rectangle.trailingthird.inset.filled"
        case .center: "rectangle.center.inset.filled"
        case .maximize: "rectangle.inset.filled"
        }
    }
}

enum NotchWindowSnapper {
    static func snapFrontmost(_ position: WindowSnapPosition) {
        guard AXIsProcessTrusted() else {
            AppDelegate.shared?.promptAccessibility()
            AppDelegate.shared?.showToast("Allow Accessibility to snap windows.")
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var winRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &winRef) == .success,
              let winRef else { return }
        let axWin = winRef as! AXUIElement

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let primaryH = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let topY = primaryH - vf.maxY

        let target: CGRect
        switch position {
        case .leftHalf:
            target = CGRect(x: vf.minX, y: topY, width: vf.width / 2, height: vf.height)
        case .rightHalf:
            target = CGRect(x: vf.minX + vf.width / 2, y: topY, width: vf.width / 2, height: vf.height)
        case .leftThird:
            target = CGRect(x: vf.minX, y: topY, width: vf.width / 3, height: vf.height)
        case .rightThird:
            target = CGRect(x: vf.minX + vf.width * 2 / 3, y: topY, width: vf.width / 3, height: vf.height)
        case .center:
            let w = vf.width * 0.72, h = vf.height * 0.78
            target = CGRect(x: vf.minX + (vf.width - w) / 2, y: topY + (vf.height - h) / 2, width: w, height: h)
        case .maximize:
            target = CGRect(x: vf.minX, y: topY, width: vf.width, height: vf.height)
        }

        var origin = CGPoint(x: target.origin.x, y: target.origin.y)
        var size = CGSize(width: target.width, height: target.height)
        if let posVal = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, posVal)
        }
        if let sizeVal = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sizeVal)
        }
        NotchSharePicker.performHaptic()
    }
}
