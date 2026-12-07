import AppKit
import SwiftUI

// Ekran izni olmadan görsel kontrol için: DomatesBuyucusu --render <klasör>
// Her ruh hâli için karakteri ve demo rafı PNG olarak çizer.
if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count {
    let dir = CommandLine.arguments[i + 1]
    MainActor.assumeIsolated {
        @MainActor func write<V: View>(_ v: V, _ name: String) {
            let r = ImageRenderer(content: v)
            r.scale = 2
            guard let cg = r.cgImage else { print("çizilemedi: \(name)"); return }
            let rep = NSBitmapImageRep(cgImage: cg)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
            print("yazıldı \(name).png")
        }
        let moods: [(Mood, String, Double, String?)] = [
            (.sleep, "uyku", 0, "Merhaba! Ben Domates Büyücüsü 🍅\nBana tıkla, odaklanalım."),
            (.focus, "odak", 0.7, nil), (.party, "kutlama", 1, "Bir domates daha! 🍅\nMola zamanı."),
            (.happy, "mola", 0, nil), (.happy, "mola_yuruyus", 0, nil), (.happy, "tasiyor", 0, "Domates hazır! 🍅 Sepete götürüyorum…"), (.waiting, "bekliyor", 0, nil)]
        for (m, name, p, bubble) in moods {
            let b = Buddy()
            b.walking = name == "mola_yuruyus" || name == "tasiyor"
            if name == "tasiyor" { b.carrying = Tomato.make(golden: false).color }
            b.mood = m; b.progress = p; b.t = 1.3; b.fruit = Tomato.make(golden: false).color
            b.timeText = "17:32"; b.phaseText = m == .focus ? "Odak" : (m == .sleep ? "Hazır" : "Kısa mola")
            b.bubble = bubble
            write(BuddyView(b: b).background(Color(red: 0.35, green: 0.45, blue: 0.6)), "karakter_\(name)")
        }
        for (i, tt) in [0.0, 0.9, 1.8, 2.7].enumerated() {   // sigara molası kareleri
            let b = Buddy()
            b.mood = .happy; b.t = tt; b.timeText = "04:12"; b.phaseText = "Kısa mola"
            if i == 0 { b.bubble = "Sigara molası! 💨\nBen de pipomu yakıyorum." }
            write(BuddyView(b: b).background(Color(red: 0.35, green: 0.45, blue: 0.6)), "sigara_\(i)")
        }
        let store = TomatoStore(demo: true)
        for _ in 0..<6 { store.add(Tomato.make(golden: false)) }   // bugünün sepeti dolu görünsün
        store.popping = false
        write(ShelfView(store: store, width: 1100).frame(width: 1100, height: BasketLayout.height)
                .background(Color(red: 0.35, green: 0.45, blue: 0.6)), "raf")
        // görev penceresi örneği (eklenen örnekler hemen silinir)
        let ts = TaskStore()
        let before = Set(ts.items.map(\.id))
        ["Sunum slaytlarını bitir", "E-postaları yanıtla", "Kitaptan 20 sayfa oku"].forEach { ts.add($0) }
        if let first = ts.items.first(where: { !before.contains($0.id) }) { ts.toggle(first.id) }
        // AppKit denetimleri ImageRenderer ile çizilmez: ekran dışı pencerede çizdir
        let host = NSHostingView(rootView: TaskListView(store: ts, onChecked: { _ in }, onMenu: {}))
        let size = host.fittingSize
        let win = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: size.height),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        win.contentView = host
        win.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/gorevler.png"))
            print("yazıldı gorevler.png")
        }
        win.orderOut(nil)
        // haftalık görünüm (demo verisi)
        let wh = NSHostingView(rootView: WeeklyView(store: store))
        let wsz = wh.fittingSize
        let ww = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: wsz.width, height: wsz.height),
                          styleMask: [.borderless], backing: .buffered, defer: false)
        ww.contentView = wh
        ww.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        if let rep = wh.bitmapImageRepForCachingDisplay(in: wh.bounds) {
            wh.cacheDisplay(in: wh.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/haftalik.png"))
            print("yazıldı haftalik.png")
        }
        ww.orderOut(nil)
        ts.items.filter { !before.contains($0.id) }.forEach { ts.delete($0.id) }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
