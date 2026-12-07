import Foundation
import SwiftUI

// MARK: - Ayarlar (UserDefaults; ayar penceresi aynı anahtarları @AppStorage ile kullanır)

enum Pref {
    static let d = UserDefaults.standard
    static func int(_ k: String, _ def: Int) -> Int { d.object(forKey: k) as? Int ?? def }
    static func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }

    static var workMin: Int { int("workMin", 25) }
    static var shortMin: Int { int("shortMin", 5) }
    static var longMin: Int { int("longMin", 15) }
    static var longEvery: Int { max(1, int("longEvery", 4)) }
    static var autoBreak: Bool { bool("autoBreak", true) }
    static var autoWork: Bool { bool("autoWork", false) }
    static var sound: Bool { bool("sound", true) }
    static var wander: Bool { bool("wander", true) }
    static var onTop: Bool { bool("onTop", true) }
    static var shelfOnTop: Bool { bool("shelfOnTop", true) }
    static var showShelf: Bool { bool("showShelf", true) }
    static var hidden: Bool { bool("hidden", false) }
    /// Test için: `defaults write local.domatesbuyucusu testSecondsPerMinute 3`
    static var secondsPerMinute: Double { d.object(forKey: "testSecondsPerMinute") as? Double ?? 60 }
}

// MARK: - Pomodoro zamanlayıcısı

enum Phase: String {
    case work, shortBreak, longBreak
    var title: String {
        switch self {
        case .work: return "Odak"
        case .shortBreak: return "Kısa mola"
        case .longBreak: return "Uzun mola"
        }
    }
    var isBreak: Bool { self != .work }
}

final class Pomodoro {
    private(set) var phase: Phase = .work
    private(set) var running = false
    private(set) var cycleDone = 0           // bu turda biten odak sayısı
    private var endDate: Date?
    private var pausedRemaining: TimeInterval
    private var fresh = true                 // bu faz hiç başlatılmadı mı
    private var finishTimer: Timer?

    var onFinish: ((Phase) -> Void)?         // biten faz
    var onChange: (() -> Void)?

    init() { pausedRemaining = Pomodoro.duration(.work) }

    static func duration(_ p: Phase) -> TimeInterval {
        let m: Int
        switch p {
        case .work: m = Pref.workMin
        case .shortBreak: m = Pref.shortMin
        case .longBreak: m = Pref.longMin
        }
        return Double(max(1, m)) * Pref.secondsPerMinute
    }

    var remaining: TimeInterval {
        if running, let e = endDate { return max(0, e.timeIntervalSinceNow) }
        return pausedRemaining
    }
    var progress: Double { 1 - remaining / Pomodoro.duration(phase) }
    var isFresh: Bool { fresh && !running }

    var timeText: String {
        let s = Int(remaining.rounded(.up))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    func start() {
        guard !running else { return }
        running = true
        fresh = false
        endDate = Date().addingTimeInterval(pausedRemaining)
        scheduleFinish()
        onChange?()
    }

    func pause() {
        guard running else { return }
        pausedRemaining = remaining
        running = false
        endDate = nil
        finishTimer?.invalidate()
        onChange?()
    }

    func toggle() { running ? pause() : start() }

    func skip() { advance(completed: false) }

    func reset() {
        finishTimer?.invalidate()
        running = false
        endDate = nil
        phase = .work
        cycleDone = 0
        fresh = true
        pausedRemaining = Pomodoro.duration(.work)
        onChange?()
    }

    /// Ayar değişince, henüz başlamamış fazın süresini yenile.
    func settingsChanged() {
        if isFresh { pausedRemaining = Pomodoro.duration(phase); onChange?() }
    }

    /// Uyku/uyanma sonrası ya da ticker çağırdığında süre dolmuş mu bak.
    func check() {
        if running, let e = endDate, e.timeIntervalSinceNow <= 0 { finish() }
    }

    private func scheduleFinish() {
        finishTimer?.invalidate()
        guard let e = endDate else { return }
        let t = Timer(fire: e, interval: 0, repeats: false) { [weak self] _ in self?.check() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        finishTimer = t
    }

    private func finish() {
        let done = phase
        advance(completed: true)
        onFinish?(done)
    }

    private func advance(completed: Bool) {
        finishTimer?.invalidate()
        running = false
        endDate = nil
        let next: Phase
        switch phase {
        case .work:
            if completed { cycleDone += 1 }
            next = cycleDone >= Pref.longEvery ? .longBreak : .shortBreak
        case .longBreak:
            cycleDone = 0
            next = .work
        case .shortBreak:
            next = .work
        }
        phase = next
        fresh = true
        pausedRemaining = Pomodoro.duration(next)
        if completed, (next.isBreak && Pref.autoBreak) || (next == .work && Pref.autoWork) {
            start()
        } else {
            onChange?()
        }
    }
}

// MARK: - Domatesler

struct Tomato: Codable, Equatable {
    var date: Date
    var hue: Double
    var sat: Double
    var bri: Double
    var golden: Bool          // bir turun son (uzun molayı kazandıran) domatesi

    /// Domatesler hep kırmızı (görseldeki ton); kayıtlı değerlerden yalnızca hafif bir ton farkı türetilir.
    private var shade: Double { (hue * 13 + bri * 7 + sat * 3).truncatingRemainder(dividingBy: 1) }
    var color: Color { Color(hue: 0.008 + shade * 0.016, saturation: 0.74 + shade * 0.08, brightness: 0.70 + (1 - shade) * 0.1) }
    var nsColor: NSColor { NSColor(hue: 0.008 + shade * 0.016, saturation: 0.74 + shade * 0.08, brightness: 0.70 + (1 - shade) * 0.1, alpha: 1) }

    /// Her günün kendi rengi var (Pazartesi kırmızı … Pazar mavi); aynı gün içinde hafif ton farkı.
    static let weekdayPalette: [(h: Double, s: Double, b: Double, name: String)] = [
        (0.60, 0.55, 0.88, "Pazar · mavi"),        // Calendar weekday 1 = Pazar
        (0.00, 0.80, 0.90, "Pazartesi · kırmızı"),
        (0.07, 0.85, 0.96, "Salı · turuncu"),
        (0.135, 0.80, 0.97, "Çarşamba · sarı"),
        (0.30, 0.62, 0.78, "Perşembe · yeşil"),
        (0.78, 0.50, 0.80, "Cuma · mor"),
        (0.93, 0.52, 0.96, "Cumartesi · pembe"),
    ]

    static func make(date: Date = Date(), golden: Bool) -> Tomato {
        let wd = Calendar.current.component(.weekday, from: date)
        let p = weekdayPalette[(wd - 1) % 7]
        var h = p.h + Double.random(in: -0.018...0.018)
        if h < 0 { h += 1 }
        return Tomato(date: date, hue: h,
                      sat: min(1, p.s + Double.random(in: -0.08...0.06)),
                      bri: min(1, p.b + Double.random(in: -0.08...0.03)),
                      golden: golden)
    }
}

final class TomatoStore: ObservableObject {
    @Published private(set) var items: [Tomato] = []
    @Published var popping = false             // yeni domates "pıt" diye beliriyor
    private let url: URL?

    init(demo: Bool) {
        if demo {
            url = nil
            let cal = Calendar.current
            var list: [Tomato] = []
            for dayBack in stride(from: 6, through: 0, by: -1) {
                let day = cal.date(byAdding: .day, value: -dayBack, to: Date())!
                let n = [3, 5, 2, 6, 4, 1, 3][dayBack]
                for i in 0..<n { list.append(.make(date: day, golden: (i + 1) % 4 == 0)) }
            }
            items = list
            return
        }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DomatesBuyucusu", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("domatesler.json")
        if let u = url, let data = try? Data(contentsOf: u) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            items = (try? dec.decode([Tomato].self, from: data)) ?? []
        }
    }

    var todayCount: Int { items.filter { Calendar.current.isDateInToday($0.date) }.count }

    func add(_ t: Tomato) {
        items.append(t)
        save()
        popping = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.popping = false }
    }

    func removeLast() { if !items.isEmpty { items.removeLast(); save() } }
    func clear() { items.removeAll(); save() }

    private func save() {
        guard let u = url else { return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(items) { try? data.write(to: u, options: .atomic) }
    }
}
