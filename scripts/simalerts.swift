import ApplicationServices
import Foundation
// simalerts.swift: presses OK on the alerts the simulator leaves on screen
// ("There is no data connection", "ADB Disconnected"): each one sits over
// whatever is being worked on and holds the simulated watch still until it is
// answered. They belong to the system's UserNotificationCenter, not to the
// simulator's windows. scripts/simdo.py runs it during and after each run.
func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    AXUIElementCopyAttributeValue(e, name as CFString, &v)
    return v
}
func texts(_ e: AXUIElement) -> [String] {
    let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
    return ([attr(e, kAXValueAttribute) as? String, attr(e, kAXTitleAttribute) as? String].compactMap { $0 }) + kids.flatMap(texts)
}
func buttons(_ e: AXUIElement) -> [AXUIElement] {
    let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
    return ((attr(e, kAXRoleAttribute) as? String) == "AXButton" ? [e] : []) + kids.flatMap(buttons)
}
guard AXIsProcessTrusted() else { FileHandle.standardError.write("not allowed under Privacy > Accessibility\n".data(using: .utf8)!); exit(2) }
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
task.arguments = ["-x", "UserNotificationCenter"]
let pipe = Pipe()
task.standardOutput = pipe
try task.run()
task.waitUntilExit()
let pids = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)!.split(separator: "\n").compactMap { pid_t($0) }
var pressed = 0
for pid in pids {
    for window in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        let said = texts(window).joined(separator: " ")
        // only the simulator's own two alerts, whatever else is on screen
        guard said.contains("ADB") else { continue }
        for b in buttons(window) where (attr(b, kAXTitleAttribute) as? String) == "OK" {
            if AXUIElementPerformAction(b, kAXPressAction as CFString) == .success { pressed += 1 }
        }
    }
}
print("alerts answered:", pressed)
