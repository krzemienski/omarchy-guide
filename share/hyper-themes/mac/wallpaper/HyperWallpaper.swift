// HyperWallpaper.swift: play a looping video as the desktop picture on macOS.
//
// What it does
//   - one borderless window for each display, one level above the system's picture and below the desktop icons,
//     on every Space, never key or main, and clicks go through it
//   - each display has a player of its own: Apple's older guide says that only the newest of several layers on
//     one player shows a picture
//   - a window stays transparent until its first frame is there, so the still underneath is never covered by black
//   - it pauses while nobody can see it or the Mac should save power: display or system asleep, screen locked,
//     another user in front, Low Power Mode, on battery, or a window over the whole display
//
// Usage
//   hyper-wallpaper VIDEO.mp4 [--fit] [--play-when-covered] [--play-on-battery] [--status [--seconds N]]
//
// --status prints one line a second for each display, for tests and for finding out why it pauses.
// It has no Dock icon and no menu. wallpaper-ctl.sh starts and stops it. It ends with 0 when it cannot ever
// play (no such video), so that launchd leaves it off, and with anything else when a new start may help.

import AppKit
import AVFoundation
import IOKit.ps

// MARK: arguments

struct Options {
    var video = URL(fileURLWithPath: "/")
    var gravity = AVLayerVideoGravity.resizeAspectFill   // fill the display, crop the overflow
    var playWhenCovered = false
    var playOnBattery = false
    var status = false
    var seconds = 0
}

func log(_ message: String) {
    FileHandle.standardError.write(Data(("hyper-wallpaper: " + message + "\n").utf8))
}

/// It cannot work, also not when it is started again.
func giveUp(_ message: String) -> Never {
    log(message)
    exit(0)
}

func parseOptions() -> Options {
    var options = Options()
    var path: String?
    var arguments = Array(CommandLine.arguments.dropFirst())
    while !arguments.isEmpty {
        let argument = arguments.removeFirst()
        switch argument {
        case "--fit": options.gravity = .resizeAspect
        case "--play-when-covered": options.playWhenCovered = true
        case "--play-on-battery": options.playOnBattery = true
        case "--status": options.status = true
        case "--seconds":
            guard !arguments.isEmpty, let n = Int(arguments.removeFirst()) else { giveUp("--seconds needs a number") }
            options.seconds = n
        case "-h", "--help":
            print("usage: hyper-wallpaper VIDEO.mp4 [--fit] [--play-when-covered] [--play-on-battery] [--status [--seconds N]]")
            exit(0)
        default:
            if argument.hasPrefix("-") { giveUp("unknown option \(argument)") }
            if path != nil { giveUp("only one video file, got a second: \(argument)") }
            path = argument
        }
    }
    guard let given = path else { giveUp("no video file given (usage: hyper-wallpaper VIDEO.mp4)") }
    let expanded = (given as NSString).expandingTildeInPath
    guard FileManager.default.isReadableFile(atPath: expanded) else { giveUp("cannot read \(expanded)") }
    options.video = URL(fileURLWithPath: expanded)
    return options
}

// MARK: one display

/// A window that never takes focus and never shows up in any window list the user sees.
final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The level above the system's picture and below the desktop icons.
let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow)) + 1

@MainActor
final class Display {
    let id: CGDirectDisplayID
    let window: DesktopWindow
    private let options: Options
    private let layer = AVPlayerLayer()
    private(set) var player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var observations: [NSKeyValueObservation] = []
    private(set) var ready = false
    private(set) var reasons: [String] = []     // why it is paused; empty while it plays
    private var restarts = 0
    var onChange: () -> Void = {}

    init(id: CGDirectDisplayID, screen: NSScreen, options: Options) {
        self.id = id
        self.options = options
        window = DesktopWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: desktopLevel)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true
        window.canHide = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.alphaValue = 0        // on screen from the start, or no frame would be made; shown with the first one

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        layer.videoGravity = options.gravity
        layer.frame = view.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer = layer           // the view hosts this layer: first the layer, then wantsLayer
        view.wantsLayer = true
        window.contentView = view
        place(on: screen)
        load()
        window.orderFrontRegardless()
    }

    func place(on screen: NSScreen) {
        if window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
    }

    private func load() {
        observations.removeAll()
        looper?.disableLooping()
        ready = false
        player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false   // a wallpaper must not keep the display awake
        player.automaticallyWaitsToMinimizeStalling = false
        player.allowsExternalPlayback = false                    // never hand the wallpaper to AirPlay
        layer.player = player
        let loop = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: options.video))
        looper = loop
        let path = options.video.path
        observations.append(loop.observe(\.status, options: [.initial, .new]) { observed, _ in
            if observed.status == .failed { giveUp("cannot play \(path): \(observed.error?.localizedDescription ?? "unknown error")") }
        })
        observations.append(layer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] observed, _ in
            guard observed.isReadyForDisplay else { return }
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.show() } }
        })
    }

    private func show() {
        ready = true
        window.alphaValue = 1
        onChange()
    }

    func update(_ why: [String]) {
        reasons = why
        if why.isEmpty { player.play() } else { player.pause() }
    }

    /// After a wake a player can say that it plays and stand still. Look twice, and begin again when it does.
    func confirm() {
        guard reasons.isEmpty else { return }
        let before = player.currentTime().seconds, loops = looper?.loopCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.reasons.isEmpty else { return }
                if self.player.currentTime().seconds != before || self.looper?.loopCount != loops { self.restarts = 0; return }
                self.restarts += 1
                guard self.restarts <= 3 else { log("display \(self.id): the video stands still, and starting it again did not help"); return }
                log("display \(self.id): the video stood still, starting it again")
                self.load()
                self.update([])
                self.confirm()
            }
        }
    }

    func close() {
        observations.removeAll()
        looper?.disableLooping()
        player.pause()
        layer.player = nil
        window.orderOut(nil)
    }

    /// Covered only when macOS says that nothing of the window shows, and a normal window does lie over the whole
    /// display. Each alone is known to be wrong at times; when unsure it plays on.
    func isCovered(by windows: [[String: Any]], menuBar: CGFloat) -> Bool {
        guard ready, !window.occlusionState.contains(.visible) else { return false }
        var area = CGDisplayBounds(id)
        area.origin.y += menuBar
        area.size.height -= menuBar
        return windows.contains { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0 >= 1,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return rect.contains(area)
        }
    }

    var line: String {
        let f = window.frame
        let frame = "\(Int(f.origin.x)),\(Int(f.origin.y)),\(Int(f.width)),\(Int(f.height))"
        return "display=\(id) level=\(window.level.rawValue) frame=\(frame) ready=\(ready ? "yes" : "no") "
            + "playing=\(player.rate > 0 ? "yes" : "no") loops=\(looper?.loopCount ?? 0) "
            + "time=\(String(format: "%.2f", player.currentTime().seconds)) pause=\(reasons.isEmpty ? "-" : reasons.joined(separator: "+"))"
    }
}

// MARK: all of them

func onBattery() -> Bool {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
    return (source as String) == "Battery Power"
}

@MainActor
final class WallpaperController {
    private let options: Options
    private var displays: [CGDirectDisplayID: Display] = [:]
    private var tokens: [NSObjectProtocol] = []
    private var systemAsleep = false, displaysAsleep = false, inBackground = false, locked = false
    private var pendingScreens: DispatchWorkItem?

    init(options: Options) { self.options = options }

    func start() {
        arrange()
        let app = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let everyone = DistributedNotificationCenter.default()
        // The notice comes several times when a display is plugged in; one answer is enough.
        listen(app, NSApplication.didChangeScreenParametersNotification) { $0.arrangeSoon() }
        // The system and its displays sleep and wake apart from each other.
        listen(workspace, NSWorkspace.willSleepNotification) { $0.systemAsleep = true; $0.update() }
        listen(workspace, NSWorkspace.didWakeNotification) { $0.systemAsleep = false; $0.woke() }
        listen(workspace, NSWorkspace.screensDidSleepNotification) { $0.displaysAsleep = true; $0.update() }
        listen(workspace, NSWorkspace.screensDidWakeNotification) { $0.displaysAsleep = false; $0.woke() }
        listen(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.inBackground = true; $0.update() }
        listen(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.inBackground = false; $0.woke() }
        listen(everyone, Notification.Name("com.apple.screenIsLocked")) { $0.locked = true; $0.update() }
        listen(everyone, Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false; $0.woke() }
        listen(app, .NSProcessInfoPowerStateDidChange) { $0.update() }
        if !options.playWhenCovered {
            listen(app, NSWindow.didChangeOcclusionStateNotification) { $0.update() }
            listen(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.update() }
            listen(workspace, NSWorkspace.didActivateApplicationNotification) { $0.update() }
        }
        if !options.playOnBattery {
            let context = Unmanaged.passUnretained(self).toOpaque()
            if let source = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let controller = Unmanaged<WallpaperController>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { controller.update() }
            }, context)?.takeRetainedValue() {
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            }
        }
        if options.status { report(second: 0) }
    }

    private func listen(_ center: NotificationCenter, _ name: Notification.Name, _ body: @escaping @MainActor (WallpaperController) -> Void) {
        tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { body(self) } }
        })
    }

    private func arrangeSoon() {
        pendingScreens?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.arrange() } }
        pendingScreens = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// One window for each display. Those that stay are only moved, so nothing flashes.
    private func arrange() {
        var gone = displays
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let id = CGDirectDisplayID(number.uint32Value)
            if let display = gone.removeValue(forKey: id) { display.place(on: screen); continue }
            let display = Display(id: id, screen: screen, options: options)
            display.onChange = { [weak self] in self?.update() }
            displays[id] = display
        }
        for (id, display) in gone {
            display.close()
            displays[id] = nil
        }
        update()
    }

    private func woke() {
        update()
        for display in displays.values { display.confirm() }
    }

    private func update() {
        var everywhere: [String] = []
        if systemAsleep { everywhere.append("system-asleep") }
        if displaysAsleep { everywhere.append("display-asleep") }
        if inBackground { everywhere.append("other-user") }
        if locked { everywhere.append("locked") }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { everywhere.append("low-power-mode") }
        if !options.playOnBattery && onBattery() { everywhere.append("battery") }
        var windows: [[String: Any]] = []
        if !options.playWhenCovered && everywhere.isEmpty {
            windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        }
        for (id, display) in displays {
            var why = everywhere
            if !windows.isEmpty {
                let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }
                let menuBar = screen.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 0
                if display.isCovered(by: windows, menuBar: menuBar) { why.append("covered") }
            }
            display.update(why)
        }
    }

    private func report(second: Int) {
        for display in displays.values.sorted(by: { $0.id < $1.id }) { print("second=\(second) \(display.line)") }
        fflush(nil)
        if options.seconds > 0 && second >= options.seconds { exit(0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in MainActor.assumeIsolated { self?.report(second: second + 1) } }
    }
}

// MARK: main

let options = parseOptions()
MainActor.assumeIsolated {
    let app = NSApplication.shared
    _ = app.setActivationPolicy(.accessory)      // no Dock icon, no menu bar
    let controller = WallpaperController(options: options)
    controller.start()
    withExtendedLifetime(controller) { app.run() }
}
