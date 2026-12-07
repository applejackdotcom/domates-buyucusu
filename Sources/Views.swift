import SwiftUI

// MARK: - Ortak domates çizimi

// MARK: - Kullanıcının çizimleri (Resources/*.png, tools/prepare.swift ile hazırlanır)

enum Art {
    static func load(_ n: String) -> NSImage {
        if let u = Bundle.main.url(forResource: n, withExtension: "png"), let i = NSImage(contentsOf: u) { return i }
        return NSImage(size: NSSize(width: 1, height: 1))
    }
    static let stand = load("buyucu_ayakta")      // ayakta, kollar açık (önden)
    static let wand = load("buyucu_asa")          // asayla sola işaret ediyor
    static let star = load("buyucu_yildiz")       // avucundan yıldız çıkarıyor (sola bakıyor)
    static let rest = load("buyucu_mola")         // piposuyla uzanmış (molada dinlenirken)
    static let basketBack = load("sepet_arka")    // sepetin tamamı
    static let basketFront = load("sepet_on")     // ağzın önündeki kenar (domateslerin altını örter)
    static let tomatoCount: Int = {
        var n = 0
        while Bundle.main.url(forResource: "domates\(n)_govde", withExtension: "png") != nil { n += 1 }
        return max(1, n)
    }()
    static let tomatoBodies = (0..<tomatoCount).map { load("domates\($0)_govde") }
    static let tomatoLeaves = (0..<tomatoCount).map { load("domates\($0)_yaprak") }
    static let wandTip = CGPoint(x: 0.015, y: 0.52)   // asa ucunun sprite içindeki oranı
}

/// Kiraz domates (kullanıcının görselinden); gövde istenen renge boyanır, yaprak olduğu gibi.
func drawTomato(_ ctx: inout GraphicsContext, center c: CGPoint, r: CGFloat, color: Color,
                golden: Bool = false, unripe: Double = 0, seed: Double = 0.3) {
    let k = abs(Int(seed * 1000)) % Art.tomatoBodies.count
    let body = Art.tomatoBodies[k], leaf = Art.tomatoLeaves[k]
    let aspect = body.size.width / max(1, body.size.height)
    let h = r * 2.7, w = h * aspect
    let rect = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
    let base = unripe > 0 ? mixColor(color, Color(red: 0.55, green: 0.75, blue: 0.35), unripe) : color
    var tinted = ctx
    tinted.addFilter(.colorMultiply(base))
    tinted.draw(Image(nsImage: body), in: rect)
    ctx.draw(Image(nsImage: leaf), in: rect)
    if golden {
        ctx.fill(sparkle(center: CGPoint(x: c.x + r * 0.9, y: c.y - r * 0.95), r: r * 0.55),
                 with: .color(Color(red: 1, green: 0.78, blue: 0.15)))
        ctx.stroke(sparkle(center: CGPoint(x: c.x + r * 0.9, y: c.y - r * 0.95), r: r * 0.55),
                   with: .color(.black.opacity(0.6)), lineWidth: 0.8)
    }
}

/// Dört köşeli çizim yıldızı (cüppedeki desen)
func sparkle(center c: CGPoint, r: CGFloat) -> Path {
    var p = Path()
    for i in 0..<8 {
        let a = Double(i) / 8 * 2 * .pi - .pi / 2
        let rr = i % 2 == 0 ? r : r * 0.28
        let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath()
    return p
}

func star(center c: CGPoint, r: CGFloat) -> Path {
    var p = Path()
    for i in 0..<10 {
        let a = Double(i) / 10 * 2 * .pi - .pi / 2
        let rr = i % 2 == 0 ? r : r * 0.45
        let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath()
    return p
}

func mixColor(_ a: Color, _ b: Color, _ t: Double) -> Color {
    let x = NSColor(a).usingColorSpace(.sRGB) ?? .red, y = NSColor(b).usingColorSpace(.sRGB) ?? .green
    return Color(red: x.redComponent * (1 - t) + y.redComponent * t,
                 green: x.greenComponent * (1 - t) + y.greenComponent * t,
                 blue: x.blueComponent * (1 - t) + y.blueComponent * t)
}

extension Color {
    func lighter(_ k: Double) -> Color { mixColor(self, .white, k) }
    func darker(_ k: Double) -> Color { mixColor(self, .black, k) }
}

// MARK: - Büyücü karakteri

enum Mood { case sleep, focus, happy, party, waiting }

final class Buddy: ObservableObject {
    @Published var t: Double = 0             // animasyon saati (saniye)
    @Published var walking = false
    @Published var facing: CGFloat = 1
    @Published var mood: Mood = .sleep
    @Published var progress: Double = 0
    @Published var fruit: Color = .red
    @Published var timeText = ""
    @Published var phaseText = ""
    @Published var bubble: String?
    @Published var hop: CGFloat = 0
    @Published var carrying: Color?           // sepete götürülen domates
}

struct BuddyView: View {
    @ObservedObject var b: Buddy

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if let text = b.bubble {
                    Text(text)
                        .font(.custom("Helvetica-Bold", size: 12))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(red: 0.25, green: 0.18, blue: 0.14))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(red: 1, green: 0.98, blue: 0.93))
                                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 170)
                }
            }
            .frame(height: 50, alignment: .bottom)
            Canvas { ctx, size in drawBuddy(&ctx, size) }
                .frame(width: 180, height: 140)
            Text(b.phaseText.isEmpty ? b.timeText : "\(b.phaseText) · \(b.timeText)")
                .font(.custom("Helvetica-Bold", size: 11))
                .foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(pillColor.opacity(0.92)))
                .opacity(b.timeText.isEmpty ? 0 : 1)
        }
        .frame(width: 190, height: 212, alignment: .top)
    }

    var pillColor: Color {
        switch b.mood {
        case .happy, .party: return Color(red: 0.22, green: 0.6, blue: 0.4)
        case .focus: return Color(red: 0.78, green: 0.3, blue: 0.22)
        default: return Color(white: 0.35)
        }
    }

    /// Kullanıcının çizdiği büyücü: odakta asalı poz, kutlamada yıldızlı poz, diğer hâllerde ayakta.
    func drawBuddy(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let t = b.t, cx = size.width / 2
        let ground = size.height - 4
        let lively = b.mood == .happy || b.mood == .party
        let resting = b.mood == .happy && !b.walking && b.carrying == nil
        let H: CGFloat = resting ? 92 : 120

        let img: NSImage
        var flipX: CGFloat = 1
        switch b.mood {
        case .focus: img = Art.wand; flipX = b.walking && b.facing > 0 ? -1 : 1      // çizim sola bakıyor
        case .party: img = Art.star; flipX = b.facing > 0 ? -1 : 1
        default: img = resting ? Art.rest : Art.stand; if resting { flipX = b.facing > 0 ? 1 : -1 }
        }
        let w = H * img.size.width / max(1, img.size.height)

        // gölge
        let sw = min(w, 80) - b.hop * 0.8
        ctx.fill(Path(ellipseIn: CGRect(x: cx - sw / 2, y: ground - 4, width: sw, height: 8)),
                 with: .color(.black.opacity(0.18)))

        var g = ctx
        g.translateBy(x: cx, y: ground - b.hop)
        // yürürken paytak paytak sallanma; uykuda hafif nefes
        if b.walking { g.rotate(by: .radians(sin(t * (lively ? 14 : 7)) * (lively ? 0.09 : 0.05))) }
        else if lively && !resting { g.rotate(by: .radians(sin(t * 5) * 0.04)) }
        if resting { g.scaleBy(x: 1, y: 1 + sin(t * 1.2) * 0.012) }
        let restW = w
        if b.mood == .sleep { g.scaleBy(x: 1, y: 1 + sin(t * 0.9) * 0.012) }
        g.scaleBy(x: flipX, y: 1)
        g.draw(Image(nsImage: img), in: CGRect(x: -w / 2, y: -H, width: w, height: H))
        if resting {
            // piponun közü yanıp söner, dumanı kıvrılarak yükselir (çizim tarzında bulutlar)
            let bowl = CGPoint(x: -restW / 2 + restW * 0.30, y: -H + H * 0.27)
            let puff = (sin(t * 1.7) + 1) / 2                 // nefes çekiş ritmi
            g.fill(Path(ellipseIn: CGRect(x: bowl.x - 2.6, y: bowl.y - 3.2, width: 5.2, height: 3.6)),
                   with: .color(Color(red: 1, green: 0.45 + puff * 0.25, blue: 0.1).opacity(0.55 + puff * 0.45)))
            for i in 0..<5 {
                let k = (t * 0.28 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
                let p = CGPoint(x: bowl.x - 3 + sin(k * 6 + Double(i) * 1.3) * (3 + k * 6) - k * 10,
                                y: bowl.y - 6 - k * 46)
                let rr = 2.2 + k * 7
                let cloud = Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr * 0.75, width: rr * 2, height: rr * 1.5))
                g.fill(cloud, with: .color(Color(white: 0.96).opacity(0.85 * (1 - k))))
                g.stroke(cloud, with: .color(.black.opacity(0.7 * (1 - k))), lineWidth: 1.1)
            }
        }

        switch b.mood {
        case .focus:
            // asanın ucunda domates büyür
            let tip = CGPoint(x: -w / 2 + Art.wandTip.x * w, y: -H + Art.wandTip.y * H)
            let r = 3 + 9 * b.progress
            drawTomato(&g, center: CGPoint(x: tip.x - r * 0.7, y: tip.y - r * 0.6), r: r, color: b.fruit,
                       unripe: max(0, 1 - b.progress * 1.5), seed: 0.05)
        case .party:
            drawTomato(&g, center: CGPoint(x: -w / 2 + 4, y: -H * 0.78), r: 12, color: b.fruit, seed: 0.05)
            let colors: [Color] = [.yellow, .pink, .orange, .mint, .red, .purple]
            for i in 0..<6 {
                let a = Double(i) / 6 * 2 * .pi + t * 2.5
                let d = 26 + sin(t * 6 + Double(i)) * 5
                let p = CGPoint(x: -w / 2 + 4 + cos(a) * d, y: -H * 0.78 + sin(a) * d * 0.8)
                g.fill(sparkle(center: p, r: 5), with: .color(colors[i]))
                g.stroke(sparkle(center: p, r: 5), with: .color(.black.opacity(0.7)), lineWidth: 0.8)
            }
        case .happy, .waiting:
            // açık avuçlarda pırıltılar (uzanırken yok)
            let gold = Color(red: 1, green: 0.78, blue: 0.15)
            for (hx, ph) in resting ? [] : [(-0.45, 0.0), (0.45, 1.7)] {
                let s = 4.5 + sin(t * 5 + ph) * (lively ? 1.5 : 0.3)
                let p = CGPoint(x: hx * w, y: -H * 0.46 + (lively ? sin(t * 4 + ph) * 3 : 0))
                g.fill(sparkle(center: p, r: s), with: .color(gold))
                g.stroke(sparkle(center: p, r: s), with: .color(.black.opacity(0.7)), lineWidth: 0.8)
            }
            if let c = b.carrying {
                // sepete götürdüğü domates avucunun üstünde süzülür
                drawTomato(&g, center: CGPoint(x: 0.42 * w, y: -H * 0.6 + sin(t * 6) * 2.5), r: 11, color: c, seed: 0.05)
            }
        case .sleep:
            for i in 0..<3 {
                let k = Double(i)
                g.draw(Text("z").font(.system(size: 10 + k * 3, weight: .heavy, design: .serif))
                          .foregroundColor(.black.opacity(0.75)),
                       at: CGPoint(x: w * 0.22 + k * 9, y: -H * 0.8 - k * 11))
            }
        }
    }
}

// MARK: - Sepetler (Dock'un hemen üstü): her günün domatesleri kendi sepetinde

enum BasketLayout {
    static let basketW: CGFloat = 120
    static var basketH: CGFloat { basketW * Art.basketBack.size.height / max(1, Art.basketBack.size.width) }
    static let gap: CGFloat = 16
    static let topRoom: CGFloat = 30          // ağzın üstünden taşan yığın için
    static let labelH: CGFloat = 18
    static var height: CGFloat { topRoom + basketH + labelH }
    static let tomatoR: CGFloat = 10.5
    static let rows = [4, 5, 4, 3, 2, 1]       // alttan üste yığın
    static var capacity: Int { rows.reduce(0, +) }

    /// Günlere göre grupla; bugün her zaman en sonda (boş olsa da)
    static func days(_ items: [Tomato]) -> [(day: Date, idx: [Int])] {
        let cal = Calendar.current
        var out: [(Date, [Int])] = []
        for (i, t) in items.enumerated() {
            let d = cal.startOfDay(for: t.date)
            if let last = out.last, last.0 == d { out[out.count - 1].1.append(i) } else { out.append((d, [i])) }
        }
        let today = cal.startOfDay(for: Date())
        if out.last?.0 != today { out.append((today, [])) }
        return out.map { (day: $0.0, idx: $0.1) }
    }

    static func visibleCount(_ width: CGFloat) -> Int { max(1, Int((width - 40 + gap) / (basketW + gap))) }

    /// Görünen sepetlerin orta x'leri (pencere içinde), sağdaki bugün
    static func centers(count: Int, width: CGFloat) -> [CGFloat] {
        let total = CGFloat(count) * basketW + CGFloat(max(0, count - 1)) * gap
        let x0 = (width - total) / 2 + basketW / 2
        return (0..<count).map { x0 + CGFloat($0) * (basketW + gap) }
    }

    /// Sepet penceresinin genişliği: ekrana sığan kadar gün (maxWidth = ekran genişliği)
    /// Masaüstünde yalnızca bugünün sepeti durur; geçmiş günler sağ tıkla açılan haftalık görünümde.
    static func shownCount(_ items: [Tomato], maxWidth: CGFloat) -> Int { 1 }
    static func windowWidth(_ items: [Tomato], maxWidth: CGFloat) -> CGFloat {
        let n = CGFloat(shownCount(items, maxWidth: maxWidth))
        return n * basketW + (n - 1) * gap + 24
    }
    static func todayCenterX(_ items: [Tomato], maxWidth: CGFloat, windowWidth: CGFloat) -> CGFloat {
        centers(count: shownCount(items, maxWidth: maxWidth), width: windowWidth).last ?? windowWidth / 2
    }

    /// Sepet ağzındaki yığın yerleri (sepetin sol-üst köşesine göre)
    static func slots(_ n: Int) -> [CGPoint] {
        let W = basketW, H = basketH, r = tomatoR
        let cy = H * 0.396, a = W * 0.40
        let y0 = H * 0.70 - r * 1.15
        var pts: [CGPoint] = []
        for (k, cnt) in rows.enumerated() {
            let y = y0 - CGFloat(k) * r * 1.35
            let dy = min(1, abs(y - cy) / (H * 0.313))
            let half = min(a * sqrt(max(0.2, 1 - dy * dy)), CGFloat(cnt) * r * 0.95)
            for j in 0..<cnt {
                let f = cnt == 1 ? 0.5 : CGFloat(j) / CGFloat(cnt - 1)
                let jitter = CGFloat((k * 7 + j * 13) % 5) - 2
                pts.append(CGPoint(x: W / 2 - half + f * half * 2 + jitter, y: y + jitter * 0.6))
                if pts.count == n { return pts }
            }
        }
        return pts
    }
}

struct ShelfView: View {
    @ObservedObject var store: TomatoStore
    let width: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !store.popping)) { tl in
            Canvas { ctx, size in draw(&ctx, size, now: tl.date) }
        }
    }

    static let dayNames = ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"]

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, now: Date) {
        let items = store.items
        let all = BasketLayout.days(items)
        let shown = Array(all.suffix(1))          // yalnızca bugün
        let xs = BasketLayout.centers(count: shown.count, width: size.width)
        let W = BasketLayout.basketW, H = BasketLayout.basketH
        let top = BasketLayout.topRoom
        let cal = Calendar.current
        for (bi, day) in shown.enumerated() {
            let rect = CGRect(x: xs[bi] - W / 2, y: top, width: W, height: H)
            ctx.fill(Path(ellipseIn: CGRect(x: rect.minX + 10, y: rect.maxY - 12, width: W - 20, height: 12)),
                     with: .color(.black.opacity(0.18)))
            ctx.draw(Image(nsImage: Art.basketBack), in: rect)
            let n = day.idx.count
            let shownIdx = Array(day.idx.suffix(BasketLayout.capacity))
            let slots = BasketLayout.slots(shownIdx.count)
            for (si, i) in shownIdx.enumerated() {
                let t = items[i]
                var p = CGPoint(x: rect.minX + slots[si].x, y: rect.minY + slots[si].y)
                var r = BasketLayout.tomatoR
                if store.popping && i == items.count - 1 {
                    // yeni domates yukarıdan sepete düşer, hafifçe zıplar
                    let k = min(1, max(0, now.timeIntervalSince(t.date) / 0.9))
                    let fall = k < 0.6 ? (1 - k / 0.6) : 0
                    let bounce = k >= 0.6 ? sin((k - 0.6) / 0.4 * .pi) * 0.25 : 0
                    p.y -= fall * fall * 70 + bounce * 12
                    r *= 1 + bounce * 0.3
                }
                drawTomato(&ctx, center: p, r: r, color: t.color, golden: t.golden,
                           seed: (t.hue * 97 + t.bri * 13).truncatingRemainder(dividingBy: 1))
            }
            ctx.draw(Image(nsImage: Art.basketFront), in: rect)

            // etiket: gün + sayı
            let isToday = cal.isDateInToday(day.day)
            let wd = cal.component(.weekday, from: day.day)
            let name = isToday ? "Bugün" : ShelfView.dayNames[(wd - 1) % 7]
            let extra = n > BasketLayout.capacity ? " (+\(n - BasketLayout.capacity))" : ""
            _ = wd
            let chip = Color(red: 0.62, green: 0.20, blue: 0.15)
            let label = Text("\(name) · \(n)\(extra)").font(.custom("Helvetica-Bold", size: 10)).foregroundColor(.white)
            let lr = ctx.resolve(label)
            let ls = lr.measure(in: CGSize(width: 200, height: 20))
            let pill = CGRect(x: xs[bi] - ls.width / 2 - 7, y: top + H + 1, width: ls.width + 14, height: 15)
            ctx.fill(Path(roundedRect: pill, cornerRadius: 7.5), with: .color(chip.opacity(0.92)))
            ctx.draw(lr, at: CGPoint(x: pill.midX, y: pill.midY))
        }
    }

    static func height(for items: [Tomato], width: CGFloat) -> CGFloat { BasketLayout.height }
}

// MARK: - Ayarlar penceresi

struct SettingsView: View {
    @AppStorage("workMin") var workMin = 25
    @AppStorage("shortMin") var shortMin = 5
    @AppStorage("longMin") var longMin = 15
    @AppStorage("longEvery") var longEvery = 4
    @AppStorage("autoBreak") var autoBreak = true
    @AppStorage("autoWork") var autoWork = false
    @AppStorage("sound") var sound = true

    var body: some View {
        Form {
            Section("Süreler") {
                Stepper("Odak: \(workMin) dk", value: $workMin, in: 1...120)
                Stepper("Kısa mola: \(shortMin) dk", value: $shortMin, in: 1...60)
                Stepper("Uzun mola: \(longMin) dk", value: $longMin, in: 1...90)
                Stepper("Uzun mola her \(longEvery) turda", value: $longEvery, in: 2...10)
            }
            Section("Davranış") {
                Toggle("Odak bitince molayı otomatik başlat", isOn: $autoBreak)
                Toggle("Mola bitince odağı otomatik başlat", isOn: $autoWork)
                Toggle("Tur bitince ses çal", isOn: $sound)
            }
            Section("Domatesler") {
                Text("Domatesler kırmızı; her günün kendi sepeti var, bir turun son domatesi altın yıldızlı.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 360, height: 430)
    }
}
