// Caffeine — F6 toggles caffeine, with a notch-extending pill indicator.
//
// The visual technique (adapted from MrKai77/DynamicNotchKit via Tuneful):
// an NSPanel covers the full screen. Inside, a black rectangle (padded -50
// for overshoot safety) is MASKED by a NotchShape whose dimensions animate
// between the physical notch size (collapsed) and an expanded pill size.
// Because the mask grows smoothly, the physical notch appears to stretch.

import Cocoa
import SwiftUI
import CoreGraphics

// MARK: - NotchShape
// A notch-pill path: top corners curve OUTWARD (they tuck into the physical
// screen corners around the notch), bottom corners curve INWARD (standard
// pill). Based on Kai Azim's DynamicNotchKit.

struct NotchShape: Shape {
    var bottomCornerRadius: CGFloat

    var topCornerRadius: CGFloat { max(bottomCornerRadius - 5, 5) }

    init(cornerRadius: CGFloat? = nil) {
        self.bottomCornerRadius = cornerRadius ?? 11
    }

    var animatableData: CGFloat {
        get { bottomCornerRadius }
        set { bottomCornerRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tcr = topCornerRadius
        let bcr = bottomCornerRadius

        path.addArc(center: CGPoint(x: rect.minX, y: tcr),
                    radius: tcr,
                    startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + tcr, y: rect.maxY - bcr))
        path.addArc(center: CGPoint(x: rect.minX + tcr + bcr, y: rect.maxY - bcr),
                    radius: bcr,
                    startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX - tcr - bcr, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.maxX - tcr - bcr, y: rect.maxY - bcr),
                    radius: bcr,
                    startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX - tcr, y: rect.minY + bcr))
        path.addArc(center: CGPoint(x: rect.maxX, y: tcr),
                    radius: tcr,
                    startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))

        return path
    }
}

// MARK: - Screen extension

extension NSScreen {
    var hasNotch: Bool {
        auxiliaryTopLeftArea?.width != nil && auxiliaryTopRightArea?.width != nil
    }

    var notchSize: NSSize? {
        guard
            let leftPad = auxiliaryTopLeftArea?.width,
            let rightPad = auxiliaryTopRightArea?.width
        else {
            return nil
        }
        let notchHeight = safeAreaInsets.top
        let notchWidth = frame.width - leftPad - rightPad + 10  // +10 for the top lips
        return NSSize(width: notchWidth, height: notchHeight)
    }
}

// MARK: - State

final class CaffeineState: ObservableObject {
    @Published var isOn: Bool = false

    private var caffeinateProcess: Process?

    func toggle() {
        isOn.toggle()
        if isOn { startCaffeinate() } else { stopCaffeinate() }
    }

    private func startCaffeinate() {
        guard caffeinateProcess == nil else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        p.arguments = ["-d", "-i", "-m", "-s", "-u"]
        do {
            try p.run()
            caffeinateProcess = p
            log("ON  (pid \(p.processIdentifier))")
        } catch {
            log("failed to start caffeinate: \(error)")
        }
        setPmset("disablesleep", enabled: true)
        setPmset("lowpowermode", enabled: true)
    }

    private func stopCaffeinate() {
        caffeinateProcess?.terminate()
        caffeinateProcess = nil
        setPmset("disablesleep", enabled: false)
        setPmset("lowpowermode", enabled: false)
        log("OFF")
    }

    func cleanup() {
        caffeinateProcess?.terminate()
        setPmset("disablesleep", enabled: false)
        setPmset("lowpowermode", enabled: false)
    }

    /// Flip a pmset -b flag on or off.
    /// Relies on passwordless sudoers rules in /etc/sudoers.d/caffeine.
    private func setPmset(_ flag: String, enabled: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", "/usr/bin/pmset", "-b", flag, enabled ? "1" : "0"]
        let errPipe = Pipe()
        p.standardError = errPipe
        p.standardOutput = Pipe()
        do {
            try p.run()
            p.waitUntilExit()
            if p.terminationStatus != 0 {
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                log("pmset \(flag) \(enabled ? 1 : 0) failed (\(p.terminationStatus)): \(err.trimmingCharacters(in: .whitespacesAndNewlines))")
            } else {
                log("\(flag) → \(enabled ? "on" : "off")")
            }
        } catch {
            log("pmset \(flag) launch failed: \(error)")
        }
    }

    private func log(_ s: String) {
        FileHandle.standardError.write(Data("[caffeine] \(s)\n".utf8))
    }
}

var globalState: CaffeineState?
var globalEventTap: CFMachPort?

// MARK: - Expanded content

struct ExpandedContent: View {
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 1.00, green: 0.88, blue: 0.52),
                            Color(red: 0.88, green: 0.62, blue: 0.22),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Text("Caffeinated")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minWidth: notchWidth)   // expanded pill is at least as wide as the notch
    }
}

// MARK: - Notch view

struct NotchContainer: View {
    @ObservedObject var state: CaffeineState
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    private var animation: Animation {
        .timingCurve(0.16, 1, 0.3, 1, duration: 0.55)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer()

                VStack(spacing: 0) {
                    // Reserve the physical-notch region at the very top
                    Spacer()
                        .frame(width: notchWidth, height: notchHeight)

                    if state.isOn {
                        ExpandedContent(notchWidth: notchWidth)
                            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 12) }
                            .safeAreaInset(edge: .leading, spacing: 0) { Color.clear.frame(width: 12) }
                            .safeAreaInset(edge: .trailing, spacing: 0) { Color.clear.frame(width: 12) }
                            .blur(radius: state.isOn ? 0 : 10)
                            .scaleEffect(state.isOn ? 1 : 0.85)
                            .offset(y: state.isOn ? 0 : 5)
                            .padding(.horizontal, 14)  // room for the top lip radius
                            .transition(.blur.animation(animation))
                    }
                }
                .fixedSize()
                .frame(minWidth: notchWidth)
                .background {
                    // Huge black block so the mask always has material to reveal
                    Rectangle()
                        .foregroundStyle(.black)
                        .padding(-50)
                }
                .mask {
                    GeometryReader { _ in
                        HStack {
                            Spacer(minLength: 0)
                            NotchShape(cornerRadius: state.isOn ? 20 : nil)
                                .frame(
                                    width: state.isOn ? nil : notchWidth,
                                    height: state.isOn ? nil : notchHeight
                                )
                            Spacer(minLength: 0)
                        }
                    }
                }
                .shadow(color: .black.opacity(0.55), radius: state.isOn ? 10 : 0)
                .animation(animation, value: state.isOn)

                Spacer()
            }
            Spacer()
        }
    }
}

// MARK: - Blur transition helper

extension AnyTransition {
    static var blur: AnyTransition {
        .modifier(
            active: BlurModifier(radius: 10, opacity: 0),
            identity: BlurModifier(radius: 0, opacity: 1)
        )
    }
}

struct BlurModifier: ViewModifier {
    let radius: CGFloat
    let opacity: Double
    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity)
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    var state: CaffeineState!
    var windowController: NSWindowController?
    var eventTap: CFMachPort?

    func applicationDidFinishLaunching(_ notification: Notification) {
        state = CaffeineState()
        globalState = state

        initializeWindow()
        setupEventTap()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParamsChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.cleanup()
    }

    @objc private func screenParamsChanged() {
        initializeWindow()
    }

    // MARK: Window

    private func pickScreen() -> NSScreen {
        NSScreen.screens.first(where: { $0.hasNotch })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    private func initializeWindow() {
        // Tear down any existing window first
        windowController?.close()
        windowController = nil

        let screen = pickScreen()

        let notchW: CGFloat
        let notchH: CGFloat
        if let size = screen.notchSize {
            notchW = size.width
            notchH = size.height
        } else {
            notchW = 220
            notchH = screen.frame.maxY - screen.visibleFrame.maxY
        }

        let root = NotchContainer(state: state, notchWidth: notchW, notchHeight: notchH)
            .foregroundStyle(.white)
        let hosting = NSHostingView(rootView: root)

        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.fullSizeContentView, .borderless, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isMovable = false
        panel.isOpaque = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = .clear
        panel.contentView = hosting
        panel.orderFrontRegardless()
        panel.setFrame(screen.frame, display: false)
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.level = .mainMenu + 3
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]

        windowController = NSWindowController(window: panel)
    }

    // MARK: Event tap

    private func setupEventTap() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for attempt in 1...120 {
                let mask: CGEventMask =
                    (1 << CGEventType.keyDown.rawValue) |
                    (1 << CGEventType.keyUp.rawValue)

                let tap = CGEvent.tapCreate(
                    tap: .cghidEventTap,
                    place: .headInsertEventTap,
                    options: .defaultTap,
                    eventsOfInterest: mask,
                    callback: eventTapCallback,
                    userInfo: nil
                )

                if let tap = tap {
                    DispatchQueue.main.async {
                        self?.eventTap = tap
                        globalEventTap = tap
                        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
                        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
                        CGEvent.tapEnable(tap: tap, enable: true)
                        FileHandle.standardError.write(Data("[caffeine] daemon started — F6 toggles caffeine\n".utf8))
                    }
                    return
                }

                if attempt == 1 {
                    FileHandle.standardError.write(Data("[caffeine] event tap creation failed — Accessibility permission needed\n".utf8))
                    FileHandle.standardError.write(Data("[caffeine] add Caffeine.app in System Settings → Privacy & Security → Accessibility\n".utf8))
                }
                Thread.sleep(forTimeInterval: 5)
            }
            FileHandle.standardError.write(Data("[caffeine] giving up waiting for Accessibility; exiting\n".utf8))
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

// MARK: - CGEventTap callback

private let eventTapCallback: CGEventTapCallBack = { _, type, event, _ in
    // If macOS disabled the tap (timeout or user input), re-enable it
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = globalEventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    // Only inspect actual keyboard events
    guard type == .keyDown || type == .keyUp else {
        return Unmanaged.passUnretained(event)
    }

    let code = event.getIntegerValueField(.keyboardEventKeycode)
    guard code == 178 else {  // F6 on modern MacBooks
        return Unmanaged.passUnretained(event)
    }
    if type == .keyDown {
        DispatchQueue.main.async {
            withAnimation {
                globalState?.toggle()
            }
        }
    }
    return nil  // swallow F6
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)

signal(SIGTERM) { _ in globalState?.cleanup(); exit(0) }
signal(SIGINT)  { _ in globalState?.cleanup(); exit(0) }

app.run()
