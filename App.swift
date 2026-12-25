import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let menu = NSMenu()
    private let panel = SingleAnswerPanel()
    private var control: ControlWatcher?
    private let watcher = Watcher()
    private let d = Config.defaults
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var busy = false

    private var paused: Bool {
        get { d.bool(forKey: "paused") }
        set { d.set(newValue, forKey: "paused") }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Ожидание снимков")
        menu.delegate = self
        installEditMenu()
        watcher.onShot = { [weak self] data, mime in self?.handleShot(data, mime: mime) }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.watcher.poll(paused: self.paused)
        }
        control = ControlWatcher(
            onTap: { [weak self] in self?.capture() },
            onToggleOverlay: { [weak self] in self?.panel.toggle() }
        )
        #if !TESTING
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        #endif
        panel.orderFrontRegardless()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard NSApp.modalWindow == nil else { return true }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let f = NSScreen.main?.visibleFrame ?? .zero
            self.menu.popUp(positioning: nil, at: NSPoint(x: f.midX - 120, y: f.midY + 100), in: nil)
        }
        return false
    }

    private func capture() {
        guard !paused, !busy else { return }
        guard CGPreflightScreenCaptureAccess() else { return }
        FullScreen.capture { [weak self] shots in
            guard let self, let first = shots.first else { return }
            self.handleShot(first, mime: "image/png")
        }
    }

    private func handleShot(_ data: Data, mime: String) {
        guard !paused, !busy else { return }
        busy = true
        panel.setAnswer("...")
        VisionClient.ask(imageData: data, mime: mime) { [weak self] res in
            guard let self else { return }
            self.busy = false
            switch res {
            case .success(let text):
                self.panel.setAnswer(text)
            case .failure(let err):
                self.panel.setAnswer(err.localizedDescription)
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, panel.isVisible ? "Скрыть окно" : "Показать окно", #selector(togglePanel))
        add(menu, paused ? "Продолжить" : "Пауза", #selector(togglePause))
        menu.addItem(.separator())
        add(menu, "Задать Anthropic ключ…", #selector(setAnthropicKey))
        add(menu, "Задать OpenAI/Router ключ…", #selector(setOpenAIKey))
        menu.addItem(.separator())
        add(menu, "Выйти", #selector(quit))
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let i = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func togglePanel() { panel.toggle() }
    @objc private func togglePause() { paused.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func setAnthropicKey() { promptKey(account: "anthropic-key", title: "Anthropic API Key") }
    @objc private func setOpenAIKey() { promptKey(account: "openai-key", title: "OpenAI / Router API Key") }

    private func promptKey(account: String, title: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        a.accessoryView = field
        a.addButton(withTitle: "Сохранить")
        a.addButton(withTitle: "Отмена")
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let val = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !val.isEmpty { _ = KeyStore.save(val, account: account) }
    }

    private func installEditMenu() {
        let edit = NSMenu(title: "Правка")
        edit.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Выбрать всё", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let holder = NSMenuItem()
        holder.submenu = edit
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(holder)
        NSApp.mainMenu = main
    }
}
