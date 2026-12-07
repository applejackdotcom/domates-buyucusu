import AppKit
import SwiftUI
import Combine
import ServiceManagement
import UserNotifications

// MARK: - Tıklanabilir / sürüklenebilir taşıyıcı

final class BuddyContainer: NSView {
    var onClick: (() -> Void)?
    var onDragBegan: (() -> Void)?
    var onMoved: (() -> Void)?
    var menuProvider: (() -> NSMenu)?
    /// Sadece karakterin gövdesi tıklanır; balon ve boş alan tıklamayı geçirmez ama yok sayar.
    var hotRect = NSRect(x: 35, y: 0, width: 120, height: 165)

    override func hitTest(_ p: NSPoint) -> NSView? {
        let local = convert(p, from: superview)
        return hotRect.contains(local) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let win = window else { return }
        let start = NSEvent.mouseLocation, origin = win.frame.origin
        var dragged = false
        while let ev = win.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), ev.type != .leftMouseUp {
            let m = NSEvent.mouseLocation
            let dx = m.x - start.x, dy = m.y - start.y
            if !dragged, hypot(dx, dy) > 3 { dragged = true; onDragBegan?() }
            if dragged { win.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy)) }
        }
        if dragged { onMoved?() } else { onClick?() }
    }

    var onRightClick: (() -> Void)?
    override func rightMouseDown(with event: NSEvent) {
        if let r = onRightClick { r(); return }
        if let m = menuProvider?() { NSMenu.popUpContextMenu(m, with: event, for: self) }
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, checked: Bool = false, enabled: Bool = true, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
        isEnabled = enabled
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate, NSPopoverDelegate {
    let demo = CommandLine.arguments.contains("--demo")
    lazy var store = TomatoStore(demo: demo)
    let pomo = Pomodoro()
    let buddy = Buddy()
    let tasks = TaskStore()
    var taskPopover: NSPopover?
    var weekPopover: NSPopover?
    var shelfHolder: BuddyContainer!
    var buddyContainer: BuddyContainer!
    let defaults = UserDefaults.standard

    var window: NSWindow!
    var shelf: NSWindow!
    var shelfHost: NSHostingView<ShelfView>!
    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?
    var bag = Set<AnyCancellable>()

    // animasyon / gezinme durumu
    var ticker: Timer?
    var tickInterval: TimeInterval = 0
    var lastTick = Date()
    var clock: Double = 0
    var target: NSPoint?
    var restUntil = Date()
    var partyUntil = Date.distantPast
    var dragging = false
    var awaiting = false                   // mola bitti, kullanıcının tıklaması bekleniyor
    var buddyVisible = true
    var nextTomato = Tomato.make(golden: false)
    var carrying: Tomato?                 // sepete götürülmekte olan domates
    var deliverBy = Date.distantFuture
    var bubbleToken = 0

    let winSize = NSSize(width: 190, height: 212)

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupShelf()
        setupWindow()
        setupStatusItem()

        pomo.onChange = { [weak self] in self?.stateChanged() }
        pomo.onFinish = { [weak self] p in self?.finished(p) }

        let nc = UNUserNotificationCenter.current()
        nc.delegate = self
        nc.requestAuthorization(options: [.alert, .sound]) { _, _ in }

        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pomo.settingsChanged()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.layoutShelf(); self?.clampBuddy()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pomo.check(); self?.tick()
        }
        store.$items.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.layoutShelf() }
        }.store(in: &bag)

        say(demo ? "Demo modu: domatesler kaydedilmez." : "Merhaba! Ben Domates Büyücüsü 🍅\nBana tıkla, odaklanalım.", for: 6)
        stateChanged()
        if CommandLine.arguments.contains("--autostart") { pomo.start() }   // test için
        if CommandLine.arguments.contains("--log") {
            let prev = pomo.onFinish
            pomo.onFinish = { [weak self] p in
                prev?(p)
                if let self { print("bitti: \(p.rawValue) → sıradaki \(self.pomo.phase.rawValue), çalışıyor=\(self.pomo.running), domates=\(self.store.items.count)"); fflush(stdout) }
            }
        }
    }

    // MARK: Pencereler

    func setupWindow() {
        let area = walkArea()
        var origin = NSPoint(x: area.maxX - winSize.width - 40, y: area.minY)
        if let s = defaults.string(forKey: "buddyOrigin") { origin = NSPointFromString(s) }

        window = NSWindow(contentRect: NSRect(origin: origin, size: winSize), styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

        let container = BuddyContainer(frame: NSRect(origin: .zero, size: winSize))
        let host = NSHostingView(rootView: BuddyView(b: buddy))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        container.onClick = { [weak self] in self?.clicked() }
        container.onDragBegan = { [weak self] in self?.dragging = true; self?.target = nil; self?.buddy.walking = false }
        container.onMoved = { [weak self] in
            guard let self else { return }
            self.dragging = false
            self.clampBuddy()
            self.restUntil = Date().addingTimeInterval(25)
            self.savePosition()
        }
        container.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        container.onRightClick = { [weak self] in self?.showTasks() }
        buddyContainer = container
        window.contentView = container
        applyLevels()
        clampBuddy()

        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                               object: window, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.buddyVisible = self.window.occlusionState.contains(.visible)
            self.tick()
        }
        if !Pref.hidden { window.orderFrontRegardless() }
    }

    func setupShelf() {
        let screen = mainScreen()
        shelf = NSWindow(contentRect: NSRect(x: 0, y: 0, width: screen.frame.width, height: 40), styleMask: [.borderless],
                         backing: .buffered, defer: false)
        shelf.isOpaque = false
        shelf.backgroundColor = .clear
        shelf.hasShadow = false
        shelf.ignoresMouseEvents = false         // sepetler sürüklenebilir
        shelf.isReleasedWhenClosed = false
        shelf.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        shelfHost = NSHostingView(rootView: ShelfView(store: store, width: screen.frame.width))
        let holder = BuddyContainer(frame: NSRect(x: 0, y: 0, width: 400, height: 150))
        holder.hotRect = NSRect(x: 0, y: 0, width: 100_000, height: 100_000)
        shelfHost.frame = holder.bounds
        shelfHost.autoresizingMask = [.width, .height]
        holder.addSubview(shelfHost)
        holder.onMoved = { [weak self] in
            guard let self else { return }
            // sağ kenarı sabitle: yeni gün sepeti eklenince sola doğru büyüsün
            self.defaults.set(Double(self.shelf.frame.maxX), forKey: "shelfRight")
            self.defaults.set(Double(self.shelf.frame.minY), forKey: "shelfY")
            self.layoutShelf()
        }
        holder.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        holder.onRightClick = { [weak self] in self?.showWeek() }
        shelfHolder = holder
        shelf.contentView = holder
        layoutShelf()
        if Pref.showShelf { shelf.orderFrontRegardless() }
    }

    func mainScreen() -> NSScreen { NSScreen.screens.first ?? NSScreen.main! }

    /// Dock'un hemen üstü: visibleFrame'in alt kenarı.
    func layoutShelf() {
        let screen = mainScreen()
        let sw = screen.frame.width
        let w = BasketLayout.windowWidth(store.items, maxWidth: sw)
        let h = BasketLayout.height
        shelfHost.rootView = ShelfView(store: store, width: sw)
        let vf = screen.visibleFrame
        var right = vf.midX + w / 2, y = vf.minY
        if let r = defaults.object(forKey: "shelfRight") as? Double { right = r }
        if let yy = defaults.object(forKey: "shelfY") as? Double { y = yy }
        right = min(max(right, vf.minX + w), vf.maxX)
        y = min(max(y, vf.minY), vf.maxY - h)
        shelf.setFrame(NSRect(x: right - w, y: y, width: w, height: h), display: true)
    }

    func resetShelf() {
        defaults.removeObject(forKey: "shelfRight")
        defaults.removeObject(forKey: "shelfY")
        layoutShelf()
    }

    func walkArea() -> NSRect {
        var r = mainScreen().visibleFrame
        let shelfH = (Pref.showShelf && shelf != nil) ? shelf.frame.height - 14 : 0
        r.origin.y += shelfH - 22                // pencerenin altındaki boşluk: ayaklar rafın üstüne basar
        r.size.height -= shelfH
        return r
    }

    func clampBuddy() {
        guard let window else { return }
        let a = walkArea()
        var o = window.frame.origin
        o.x = min(max(o.x, a.minX - 30), a.maxX - winSize.width + 30)
        o.y = min(max(o.y, a.minY), a.maxY - winSize.height)
        window.setFrameOrigin(o)
    }

    func savePosition() { defaults.set(NSStringFromPoint(window.frame.origin), forKey: "buddyOrigin") }

    func applyLevels() {
        let desk = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
        let floating = Int(CGWindowLevelForKey(.floatingWindow))
        window?.level = NSWindow.Level(rawValue: Pref.onTop ? floating + 1 : desk + 1)
        shelf?.level = NSWindow.Level(rawValue: Pref.shelfOnTop ? floating : desk)
    }

    // MARK: Zamanlayıcı olayları

    func clicked() {
        if awaiting || pomo.isFresh && !pomo.running { awaiting = false; pomo.start(); return }
        pomo.toggle()
    }

    func stateChanged() {
        if pomo.running { awaiting = false }
        if pomo.phase == .work && pomo.isFresh { nextTomato = Tomato.make(golden: false) }
        if pomo.running {
            if pomo.phase == .work { say(Bool.random() ? "Odak zamanı. Sessizce geziniyorum 🌱" : "Hadi bakalım, bir domates büyütelim!", for: 4) }
            else { say(pomo.phase == .longBreak ? "Uzun mola! Bir kalk, su iç 💧" : "Sigara molası! 💨\nBen de pipomu yakıyorum.", for: 4) }
        } else if !pomo.isFresh {
            say("Duraklattım. Devam için tıkla.", for: 4)
        }
        restUntil = Date().addingTimeInterval(pomo.phase.isBreak ? 14 : 8)   // molanın başında önce pipo
        tick()
    }

    func finished(_ p: Phase) {
        if p == .work {
            if let c = carrying { deliver(c) }     // önceki domates hâlâ yoldaysa önce onu bırak
            var t = nextTomato
            t.date = Date()
            t.golden = pomo.phase == .longBreak
            notify("Pomodoro bitti 🍅", t.golden ? "Tur tamamlandı — uzun mola zamanı." : "Domatesin sepete gidiyor. Biraz mola ver.")
            if Pref.wander && !Pref.hidden && buddyVisible && Pref.showShelf {
                carrying = t
                deliverBy = Date().addingTimeInterval(25)
                target = deliveryPoint()
                say(t.golden ? "Altın domates! ⭐️ Sepete götürüyorum…" : "Domates hazır! 🍅 Sepete götürüyorum…", for: 0)
            } else {
                deliver(t)
            }
            if Pref.sound { NSSound(named: "Glass")?.play() }
        } else {
            partyUntil = Date().addingTimeInterval(2)
            say(Pref.autoWork ? "Mola bitti, odak başladı!" : "Mola bitti! Hazır olunca bana tıkla 👆", for: Pref.autoWork ? 5 : 0)
            notify("Mola bitti", Pref.autoWork ? "Yeni odak turu başladı." : "Hazır olduğunda büyücüye tıkla.")
            if Pref.sound { NSSound(named: "Hero")?.play() }
        }
        awaiting = !pomo.running
        nextTomato = Tomato.make(golden: false)
        tick()
    }

    /// Bugünün sepetinin hemen üstü (pencere orijini)
    func deliveryPoint() -> NSPoint {
        let cx = shelf.frame.minX + BasketLayout.todayCenterX(store.items, maxWidth: mainScreen().frame.width,
                                                              windowWidth: shelf.frame.width)
        let vf = mainScreen().visibleFrame
        // ayaklar bugünün sepetinin ağzının hemen üstüne gelsin (sepetler taşınmış olsa da)
        let y = min(max(shelf.frame.maxY - 40, vf.minY), vf.maxY - winSize.height)
        return NSPoint(x: min(max(cx - winSize.width / 2, vf.minX - 30), vf.maxX - winSize.width + 30), y: y)
    }

    func deliver(_ t: Tomato) {
        carrying = nil
        deliverBy = .distantFuture
        target = nil
        store.add(t)
        partyUntil = Date().addingTimeInterval(4)
        restUntil = Date().addingTimeInterval(14)   // kutlamadan sonra pipo molası
        say(t.golden ? "Tur tamam! Altın domates ⭐️\nUzun mola hak ettin." : "Bir domates daha! 🍅\nMola zamanı.", for: 7)
        savePosition()
        tick()
    }

    func say(_ text: String, for seconds: Double) {
        bubbleToken += 1
        let token = bubbleToken
        buddy.bubble = text
        if seconds > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                if self?.bubbleToken == token { self?.buddy.bubble = nil }
            }
        }
    }

    func notify(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    // MARK: Animasyon saati — kare hızı duruma göre

    func desiredInterval(_ now: Date) -> TimeInterval {
        if Pref.hidden || !buddyVisible { return pomo.running ? 1 : 60 }
        if partyUntil > now { return 1.0 / 24 }
        if target != nil { return carrying != nil || pomo.phase.isBreak ? 1.0 / 15 : 1.0 / 8 }
        if pomo.running && pomo.phase.isBreak { return 1.0 / 6 }    // piposuyla uzanmış: duman 6 fps
        if pomo.running || awaiting { return 1 }
        return 6                                  // boşta: uyuyor, neredeyse hiç çizim yok
    }

    func setInterval(_ iv: TimeInterval) {
        if ticker != nil && abs(iv - tickInterval) < 0.0001 { return }
        ticker?.invalidate()
        tickInterval = iv
        let t = Timer(timeInterval: iv, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = iv * 0.2
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func tick() {
        let now = Date()
        let dt = min(0.3, now.timeIntervalSince(lastTick))
        lastTick = now
        pomo.check()
        if let c = carrying, now >= deliverBy { deliver(c); return }
        clock += dt
        updateWalk(dt, now)
        syncBuddy(now)
        updateStatus()
        setInterval(desiredInterval(now))
    }

    func updateWalk(_ dt: Double, _ now: Date) {
        guard Pref.wander, !Pref.hidden, buddyVisible, !dragging, taskPopover?.isShown != true, partyUntil <= now, pomo.running || carrying != nil else {
            if target != nil { target = nil; savePosition() }
            return
        }
        let brk = pomo.phase.isBreak
        let o = window.frame.origin
        guard let tg = target else {
            if carrying != nil { target = deliveryPoint(); return }
            if now >= restUntil {
                let a = walkArea()
                let span = brk ? 600.0 : 240.0
                let minDist = brk ? 120.0 : 50.0
                var x = o.x + CGFloat.random(in: minDist...span) * (Bool.random() ? 1 : -1)
                x = min(max(x, a.minX), a.maxX - winSize.width)
                // çoğunlukla rafın üstünde gezinir, arada biraz yukarı tırmanır
                let y = Bool.random() && Bool.random() ? a.minY + CGFloat.random(in: 0...min(260, a.height - winSize.height)) : a.minY
                target = NSPoint(x: x, y: y)
            }
            return
        }
        let speed: CGFloat = carrying != nil ? 110 : (brk ? 70 : 16)
        let dx = tg.x - o.x, dy = tg.y - o.y
        let d = hypot(dx, dy)
        let step = speed * CGFloat(dt)
        if d <= step {
            window.setFrameOrigin(tg)
            if let c = carrying { deliver(c); return }
            target = nil
            restUntil = now.addingTimeInterval(brk ? Double.random(in: 20...40) : Double.random(in: 20...50))
            savePosition()
        } else {
            window.setFrameOrigin(NSPoint(x: o.x + dx / d * step, y: o.y + dy / d * step))
            if abs(dx) > 1 { buddy.facing = dx > 0 ? 1 : -1 }
        }
    }

    func syncBuddy(_ now: Date) {
        buddy.t = clock
        buddy.walking = target != nil
        let mood: Mood
        if partyUntil > now { mood = .party }
        else if carrying != nil { mood = .happy }
        else if pomo.running { mood = pomo.phase == .work ? .focus : .happy }
        else if awaiting || !pomo.isFresh { mood = .waiting }
        else { mood = .sleep }
        if buddy.mood != mood { buddy.mood = mood }
        switch mood {
        case .party: buddy.hop = abs(sin(clock * 9)) * 16
        case .happy where buddy.walking: buddy.hop = abs(sin(clock * 8)) * 7
        default: if buddy.hop != 0 { buddy.hop = 0 }
        }
        buddy.progress = pomo.phase == .work ? pomo.progress : 0
        buddy.fruit = nextTomato.color
        buddy.carrying = carrying?.color
        buddy.timeText = pomo.timeText
        if pomo.running { buddy.phaseText = pomo.phase.title }
        else if pomo.isFresh { buddy.phaseText = awaiting ? "Sırada: \(pomo.phase.title)" : (pomo.phase == .work ? "Hazır" : pomo.phase.title) }
        else { buddy.phaseText = "Duraklatıldı" }
    }

    // MARK: Menü çubuğu

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateStatus()
    }

    func updateStatus() {
        let title: String
        if pomo.running || !pomo.isFresh {
            title = "\(pomo.phase.isBreak ? "☕️" : "🍅") \(pomo.timeText)\(pomo.running ? "" : " ⏸")"
        } else {
            title = "🍅 \(store.todayCount)"
        }
        if statusItem?.button?.title != title { statusItem?.button?.title = title }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        makeMenu().items.forEach { item in item.menu?.removeItem(item); menu.addItem(item) }
    }

    func makeMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(ClosureMenuItem(tasks.openCount > 0 ? "Görevler (\(tasks.openCount) açık)…" : "Görevler…") { [weak self] in self?.showTasks() })
        m.addItem(.separator())
        let head = "\(pomo.phase.title) · \(pomo.timeText) · Tur \(min(pomo.cycleDone + (pomo.phase == .work ? 1 : 0), Pref.longEvery))/\(Pref.longEvery)"
        m.addItem(ClosureMenuItem(head, enabled: false) {})
        let startTitle = pomo.running ? "Duraklat" : (pomo.isFresh ? "Başlat" : "Devam Et")
        m.addItem(ClosureMenuItem(startTitle) { [weak self] in self?.clicked() })
        m.addItem(ClosureMenuItem("Atla (\(pomo.phase.title))") { [weak self] in self?.awaiting = false; self?.pomo.skip() })
        m.addItem(ClosureMenuItem("Sıfırla") { [weak self] in self?.awaiting = false; self?.pomo.reset() })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Haftalık Domatesler…") { [weak self] in self?.showWeek() })
        m.addItem(ClosureMenuItem("Domatesler: bugün \(store.todayCount) · toplam \(store.items.count)", enabled: false) {})
        m.addItem(ClosureMenuItem("Son Domatesi Kaldır", enabled: !store.items.isEmpty) { [weak self] in self?.store.removeLast() })
        m.addItem(ClosureMenuItem("Rafı Temizle…", enabled: !store.items.isEmpty) { [weak self] in self?.confirmClear() })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Ayarlar…") { [weak self] in self?.openSettings() })
        m.addItem(ClosureMenuItem("Büyücüyü Göster", checked: !Pref.hidden) { [weak self] in
            guard let self else { return }
            let hide = !Pref.hidden
            self.defaults.set(hide, forKey: "hidden")
            if hide { self.window.orderOut(nil) } else { self.window.orderFrontRegardless() }
            self.tick()
        })
        m.addItem(ClosureMenuItem("Masaüstünde Gezinsin", checked: Pref.wander) { [weak self] in
            self?.defaults.set(!Pref.wander, forKey: "wander"); self?.tick()
        })
        m.addItem(ClosureMenuItem("Büyücü Her Zaman Üstte", checked: Pref.onTop) { [weak self] in
            self?.defaults.set(!Pref.onTop, forKey: "onTop"); self?.applyLevels()
        })
        m.addItem(ClosureMenuItem("Domates Sepetlerini Göster", checked: Pref.showShelf) { [weak self] in
            guard let self else { return }
            self.defaults.set(!Pref.showShelf, forKey: "showShelf")
            if Pref.showShelf { self.shelf.orderFrontRegardless() } else { self.shelf.orderOut(nil) }
            self.clampBuddy()
        })
        m.addItem(ClosureMenuItem("Sepetleri Dock’un Üstüne Geri Al") { [weak self] in self?.resetShelf() })
        m.addItem(ClosureMenuItem("Sepetler Pencerelerin Üstünde", checked: Pref.shelfOnTop) { [weak self] in
            self?.defaults.set(!Pref.shelfOnTop, forKey: "shelfOnTop"); self?.applyLevels()
        })
        let login = SMAppService.mainApp.status == .enabled
        m.addItem(ClosureMenuItem("Girişte Başlat", checked: login) {
            do { if login { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } }
            catch { NSLog("Büyücü giriş öğesi: \(error)") }
        })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Domates Büyücüsü’nden Çık") { NSApp.terminate(nil) })
        return m
    }

    // MARK: Görevler

    func showTasks() {
        if taskPopover?.isShown == true { taskPopover?.close(); return }
        if Pref.hidden { defaults.set(false, forKey: "hidden"); window.orderFrontRegardless() }
        let pop = taskPopover ?? NSPopover()
        if taskPopover == nil {
            pop.behavior = .transient
            pop.delegate = self
            pop.contentViewController = NSHostingController(rootView: TaskListView(
                store: tasks,
                onChecked: { [weak self] item in
                    guard let self else { return }
                    self.partyUntil = Date().addingTimeInterval(1.6)
                    self.say(["Tık! ✔︎ Aferin.", "Bir iş daha bitti ✨", "Harika, devam! ✔︎"].randomElement()!, for: 3)
                    self.tick()
                },
                onMenu: { [weak self] in
                    guard let self else { return }
                    self.taskPopover?.close()
                    self.makeMenu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
                }))
            taskPopover = pop
        }
        target = nil
        buddy.walking = false
        NSApp.activate(ignoringOtherApps: true)
        pop.show(relativeTo: buddyContainer.hotRect, of: buddyContainer, preferredEdge: .maxY)
        tick()
    }

    /// Sepete sağ tık: haftalık domates özeti
    func showWeek() {
        if weekPopover?.isShown == true { weekPopover?.close(); return }
        let pop = weekPopover ?? NSPopover()
        if weekPopover == nil {
            pop.behavior = .transient
            pop.contentViewController = NSHostingController(rootView: WeeklyView(store: store))
            weekPopover = pop
        }
        NSApp.activate(ignoringOtherApps: true)
        pop.show(relativeTo: shelfHolder.bounds, of: shelfHolder, preferredEdge: .maxY)
    }

    func popoverDidClose(_ notification: Notification) {
        restUntil = Date().addingTimeInterval(5)
        tick()
    }

    func confirmClear() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Raftaki \(store.items.count) domates silinsin mi?"
        a.informativeText = "Bu geri alınamaz."
        a.addButton(withTitle: "Sil")
        a.addButton(withTitle: "Vazgeç")
        if a.runModal() == .alertFirstButtonReturn { store.clear() }
    }

    func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 430),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Domates Büyücüsü Ayarları"
            w.contentView = NSHostingView(rootView: SettingsView())
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
