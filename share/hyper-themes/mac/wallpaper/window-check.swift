// For the tests on GitHub: are the player's windows where they belong? window-check PID
// Each display must have one window of that process, with the display's own frame, one level above the desktop.
import AppKit

let pid = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 0
let level = Int(CGWindowLevelForKey(.desktopWindow)) + 1
let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
let ours = all.filter { ($0[kCGWindowOwnerPID as String] as? NSNumber)?.intValue == pid }

var count: UInt32 = 0
_ = CGGetActiveDisplayList(0, nil, &count)
var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
_ = CGGetActiveDisplayList(count, &displays, &count)

var bad = displays.isEmpty || level >= icons
for display in displays {
    let bounds = CGDisplayBounds(display)
    let fits = ours.filter { info in
        guard let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: dictionary as CFDictionary) else { return false }
        return rect == bounds && (info[kCGWindowLayer as String] as? NSNumber)?.intValue == level
    }
    print("display \(display) \(bounds): \(fits.count) window at level \(level), the icons are at \(icons)")
    if fits.count != 1 { bad = true }
}
exit(bad ? 1 : 0)
