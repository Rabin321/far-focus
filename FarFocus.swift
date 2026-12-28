import AppKit
import Foundation

struct Prompt {
    let symbol: String
    let title: String
    let detail: String
}

final class EyeBreak: NSObject, NSApplicationDelegate {
    let prompts = [
        Prompt(symbol: "🌿", title: "Find a little green", detail: "Find a distant plant or tree and let your gaze rest there."),
        Prompt(symbol: "☁️", title: "Cloud watch", detail: "Look toward the sky or a far wall and notice a soft edge."),
        Prompt(symbol: "🌙", title: "A quieter corner", detail: "Find a faraway corner and let your shoulders drop."),
        Prompt(symbol: "🪟", title: "Window seat", detail: "Look out a window and pick something farther away than the glass."),
        Prompt(symbol: "🧭", title: "Spot the farthest thing", detail: "Look for the farthest visible object. Let your eyes settle on it."),
        Prompt(symbol: "🎨", title: "Color hunt", detail: "Find a color in the distance and see if you can name its shade."),
        Prompt(symbol: "🪶", title: "Light as a feather", detail: "Rest your gaze on a distant object and blink gently a few times."),
        Prompt(symbol: "⛰️", title: "Find a horizon", detail: "Look for a distant roofline or a long edge across the room."),
        Prompt(symbol: "🌊", title: "Slow tide", detail: "Pick a point in the distance and take two unhurried breaths."),
        Prompt(symbol: "🦉", title: "Quiet observer", detail: "Find a distant shape and notice its outline."),
        Prompt(symbol: "🧩", title: "Find a pattern", detail: "Look for a repeating shape in the distance, like windows or tiles."),
        Prompt(symbol: "✨", title: "Find a glint", detail: "Look for a soft patch of light in the distance.")
    ]

    private var deck: [Int] = []
    private var lastPrompt: Int?
    private var status: NSStatusItem!
    private let nextItem = NSMenuItem()
    private let pauseItem = NSMenuItem()
    private static let intervalKey = "reminderIntervalMinutes"
    private static let allowedMinutes = 1...1440
    private var intervalMinutes: Int = {
        let saved = UserDefaults.standard.integer(forKey: intervalKey)
        return allowedMinutes.contains(saved) ? saved : 20
    }()
    private let intervalItem = NSMenuItem()
    private var nextBreak = Date()
    private var editingInterval = false
    private var endOfBreak: Date?
    private var paused = false
    private var panel: NSPanel?
    private var countdown: NSTextField?
    private var ticker: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        scheduleNextBreak()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Far Focus")
        status.button?.toolTip = "Far Focus"
        let menu = NSMenu()
        nextItem.isEnabled = false
        menu.addItem(nextItem)
        menu.addItem(item("Take a break now", #selector(showBreak)))
        pauseItem.target = self
        pauseItem.action = #selector(togglePause)
        menu.addItem(pauseItem)
        intervalItem.target = self
        intervalItem.action = #selector(setInterval)
        menu.addItem(intervalItem)
        menu.addItem(.separator())
        menu.addItem(item("Quit Far Focus", #selector(quit)))
        status.menu = menu
        ticker = Timer(timeInterval: 0.25, target: self, selector: #selector(update), userInfo: nil, repeats: true)
        RunLoop.main.add(ticker!, forMode: .common)
        update()
        if CommandLine.arguments.contains("--preview") { showBreak() }
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func scheduleNextBreak() {
        nextBreak = Date().addingTimeInterval(TimeInterval(intervalMinutes * 60))
    }

    @objc private func setInterval() {
        let alert = NSAlert()
        alert.messageText = "Reminder interval"
        alert.informativeText = "Enter a whole number from 1 to 1,440 minutes."
        alert.addButton(withTitle: "Save")
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\u{1b}"
        let input = NSTextField(string: String(intervalMinutes))
        input.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
        input.setAccessibilityLabel("Minutes between reminders")
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        editingInterval = true
        defer {
            editingInterval = false
            update()
        }
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            let value = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let minutes = Int(value), Self.allowedMinutes.contains(minutes) else {
                alert.informativeText = "Please enter a whole number from 1 to 1,440 minutes."
                continue
            }
            intervalMinutes = minutes
            UserDefaults.standard.set(minutes, forKey: Self.intervalKey)
            scheduleNextBreak()
            return
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func togglePause() {
        paused.toggle()
        if paused {
            finishBreak()
        } else {
            scheduleNextBreak()
        }
        update()
    }

    @objc private func update() {
        if let endOfBreak {
            let seconds = Int(ceil(endOfBreak.timeIntervalSinceNow))
            if seconds <= 0 { finishBreak(); return }
            countdown?.stringValue = "0:" + String(format: "%02d", seconds)
            nextItem.title = "Eye break in progress"
        } else if paused {
            nextItem.title = "Reminders paused"
        } else {
            let seconds = max(0, Int(ceil(nextBreak.timeIntervalSinceNow)))
            nextItem.title = String(format: "Next break in %d:%02d", seconds / 60, seconds % 60)
            if seconds == 0 && !editingInterval { showBreak() }
        }
        intervalItem.title = "Set reminder interval… (\(intervalMinutes) min)"
        pauseItem.title = paused ? "Resume reminders" : "Pause reminders"
        status.button?.appearsDisabled = paused
    }

    @objc private func finishBreak() {
        panel?.orderOut(nil)
        panel = nil
        countdown = nil
        endOfBreak = nil
        scheduleNextBreak()
    }

    @objc private func showBreak() {
        guard panel == nil else { return }
        if deck.isEmpty {
            deck = Array(prompts.indices).shuffled()
            if deck.last == lastPrompt { deck.swapAt(0, deck.count - 1) }
        }
        let index = deck.removeLast()
        lastPrompt = index
        let prompt = prompts[index]

        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 340),
                             styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.title = "Far Focus"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.08, green: 0.15, blue: 0.17, alpha: 1)

        let icon = label(prompt.symbol, size: 42, weight: .regular)
        let title = label(prompt.title, size: 29, weight: .semibold)
        let instruction = label("Look about 20 feet (6 m) away for 20 seconds.", size: 14, weight: .medium)
        let detail = label(prompt.detail, size: 14, weight: .regular)
        detail.textColor = .secondaryLabelColor
        let timerLabel = label("0:20", size: 32, weight: .medium)
        timerLabel.font = .monospacedDigitSystemFont(ofSize: 32, weight: .medium)
        timerLabel.textColor = NSColor(srgbRed: 0.56, green: 0.89, blue: 0.77, alpha: 1)
        let skip = NSButton(title: "Skip break", target: self, action: #selector(finishBreak))
        skip.bezelStyle = .rounded
        skip.keyEquivalent = "\u{1b}"

        let stack = NSStackView(views: [icon, title, instruction, detail, timerLabel, skip])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(18, after: detail)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = window.contentView!
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            stack.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -46),
            detail.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])

        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2,
                                          y: frame.midY - window.frame.height / 2))
        } else {
            window.center()
        }
        panel = window
        countdown = timerLabel
        endOfBreak = Date().addingTimeInterval(20)
        window.orderFrontRegardless()
    }

    private func label(_ title: String, size: CGFloat, weight: NSFont.Weight) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: title)
        field.alignment = .center
        field.font = .systemFont(ofSize: size, weight: weight)
        return field
    }
}

let delegate = EyeBreak()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
