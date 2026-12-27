// HyperWallpaper.swift: play a looping video as the desktop picture on macOS.
//
// NOT RUN. This file has never been compiled or run on a Mac: it was written on
// Linux, where there is no Swift toolchain with AppKit or AVFoundation. Every
// API below was looked up in Apple's documentation (developer.apple.com) for its
// name, signature and the macOS version that introduced it, and the highest is
// macOS 12 (ProcessInfo.isLowPowerModeEnabled). Expect to fix a compile error or a
// behavior detail on the first real build; build.sh and README.md say how.
//
// What it does
//   - one borderless window per screen, at the desktop-picture window level plus 1,
//     which is above the system wallpaper and below the desktop icons
//   - visible on every Space, never in Mission Control's window cycle, never
//     key or main, ignores the mouse, so clicks go to the desktop and icons
//   - one muted AVQueuePlayer with an AVPlayerLooper; each screen has an
//     AVPlayerLayer on that player, so the video is decoded once and every
//     screen shows the same frame
//   - pauses while the screens are asleep, while Low Power Mode ("battery
//     saver") is on, and (only with --pause-when-covered) while no window of its
//     own is visible, e.g. under a full-screen app; resumes when those end
//   - rebuilds its windows when a screen is plugged in, removed or resized
//
// Usage
//   hyper-wallpaper VIDEO.mp4 [--fit] [--pause-when-covered] [--play-on-battery-saver]
//
// It has no Dock icon and no menu. Quit it with SIGTERM (`launchctl bootout`,
// see wallpaper-ctl.sh) or Ctrl-C when run from a terminal.

import AppKit
import AVFoundation

// MARK: arguments

struct Options {
    var video: URL
    var gravity: AVLayerVideoGravity = .resizeAspectFill   // fill the screen, crop the overflow
    var pauseWhenCovered = false
    var pauseOnLowPower = true
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("hyper-wallpaper: " + message + "\n").utf8))
    exit(1)
}

func parseOptions() -> Options {
    var path: String?
    var gravity: AVLayerVideoGravity = .resizeAspectFill
    var covered = false
    var lowPower = true
    for arg in CommandLine.arguments.dropFirst() {
        switch arg {
        case "--fit": gravity = .resizeAspect
        case "--pause-when-covered": covered = true
        case "--play-on-battery-saver": lowPower = false
        case "-h", "--help":
            print("usage: hyper-wallpaper VIDEO.mp4 [--fit] [--pause-when-covered] [--play-on-battery-saver]")
            exit(0)
        default:
            if arg.hasPrefix("-") { fail("unknown option \(arg)") }
            if path != nil { fail("only one video file, got a second: \(arg)") }
            path = arg
        }
    }
    guard let given = path else { fail("no video file given (usage: hyper-wallpaper VIDEO.mp4)") }
    let expanded = (given as NSString).expandingTildeInPath
    guard FileManager.default.isReadableFile(atPath: expanded) else { fail("cannot read \(expanded)") }
    var o = Options(video: URL(fileURLWithPath: expanded))
    o.gravity = gravity
    o.pauseWhenCovered = covered
    o.pauseOnLowPower = lowPower
    return o
}

// MARK: the desktop window

/// A window that never takes focus and never shows up in any window list the user sees.
final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class WallpaperController: NSObject {
    private let options: Options
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var statusObservation: NSKeyValueObservation?
    private var windows: [DesktopWindow] = []

    init(options: Options) {
        self.options = options
        super.init()
    }

    func start() {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false   // a wallpaper must not keep the display awake
        player.automaticallyWaitsToMinimizeStalling = false
        player.allowsExternalPlayback = false                    // never hand the wallpaper to AirPlay

        let item = AVPlayerItem(url: options.video)
        let loop = AVPlayerLooper(player: player, templateItem: item)   // loops the whole item, with no gap
        looper = loop
        statusObservation = loop.observe(\.status, options: [.new]) { observed, _ in
            if observed.status == .failed {
                let why = observed.error?.localizedDescription ?? "unknown error"
                DispatchQueue.main.async { fail("cannot play \(self.options.video.path): \(why)") }
            }
        }

        rebuildWindows()

        // block observers on the main queue: ProcessInfo may post from another thread
        let nc = NotificationCenter.default
        let wc = NSWorkspace.shared.notificationCenter
        listen(nc, NSApplication.didChangeScreenParametersNotification) { [unowned self] in
            self.rebuildWindows()
            self.updatePlayback()
        }
        listen(wc, NSWorkspace.screensDidSleepNotification) { [unowned self] in self.screensAsleep = true; self.updatePlayback() }
        listen(wc, NSWorkspace.willSleepNotification) { [unowned self] in self.screensAsleep = true; self.updatePlayback() }
        listen(wc, NSWorkspace.screensDidWakeNotification) { [unowned self] in self.screensAsleep = false; self.updatePlayback() }
        listen(wc, NSWorkspace.didWakeNotification) { [unowned self] in self.screensAsleep = false; self.updatePlayback() }
        listen(nc, .NSProcessInfoPowerStateDidChange) { [unowned self] in self.updatePlayback() }
        if options.pauseWhenCovered {
            listen(nc, NSWindow.didChangeOcclusionStateNotification) { [unowned self] in self.updatePlayback() }
        }
        updatePlayback()
    }

    private var tokens: [NSObjectProtocol] = []

    private func listen(_ center: NotificationCenter, _ name: Notification.Name, _ body: @escaping () -> Void) {
        tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in body() })
    }

    // MARK: windows

    private func rebuildWindows() {
        for w in windows {
            (w.contentView?.layer as? AVPlayerLayer)?.player = nil
            w.orderOut(nil)
        }
        windows.removeAll()
        // the level above the system wallpaper and below the desktop icons
        let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        for screen in NSScreen.screens {
            let window = DesktopWindow(contentRect: screen.frame, styleMask: .borderless,
                                       backing: .buffered, defer: false, screen: screen)
            window.level = level
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.setFrame(screen.frame, display: false)

            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = options.gravity
            layer.frame = view.bounds
            layer.backgroundColor = NSColor.black.cgColor
            view.layer = layer          // layer-hosting view: set the layer first, then wantsLayer
            view.wantsLayer = true
            window.contentView = view
            window.orderBack(nil)
            windows.append(window)
        }
    }

    // MARK: pause and resume

    private var screensAsleep = false

    private func updatePlayback() {
        var reasons: [String] = []
        if screensAsleep { reasons.append("screens asleep") }
        if options.pauseOnLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled { reasons.append("low power mode") }
        if options.pauseWhenCovered && !windows.isEmpty && !windows.contains(where: { $0.occlusionState.contains(.visible) }) {
            reasons.append("covered")
        }
        if reasons.isEmpty { player.play() } else { player.pause() }
    }
}

// MARK: main

let options = parseOptions()
let app = NSApplication.shared
_ = app.setActivationPolicy(.accessory)      // no Dock icon, no menu bar
let controller = WallpaperController(options: options)
controller.start()
app.run()
