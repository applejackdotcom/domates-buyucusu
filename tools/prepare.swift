// Art/*.jpg çizimlerini şeffaf PNG sprite'lara çevirir:  swift tools/prepare.swift
// - Büyücüler: mürekkep siyah, çizginin dışı şeffaf, cüppenin içi beyaz kalır.
// - Kiraz domatesler: her domates ayrı; gövde beyaz (uygulamada kırmızıya boyanır) + çanağın içi ayrı katman.
// - Sepet: arka katman + ağzın önündeki kenar (domateslerin altını örter).
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Bitmap {
    var w: Int, h: Int
    var px: [UInt8]   // RGBA
    init(w: Int, h: Int) { self.w = w; self.h = h; px = Array(repeating: 0, count: w * h * 4) }
    subscript(x: Int, y: Int, c: Int) -> UInt8 {
        get { px[(y * w + x) * 4 + c] }
        set { px[(y * w + x) * 4 + c] = newValue }
    }
}

func load(_ path: String) -> Bitmap {
    let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    var b = Bitmap(w: img.width, h: img.height)
    let ctx = CGContext(data: &b.px, width: b.w, height: b.h, bitsPerComponent: 8, bytesPerRow: b.w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: b.w, height: b.h))
    return b
}

/// premultiplied RGBA → PNG, en büyük kenarı maxSide olacak şekilde küçültülür
func save(_ b: Bitmap, _ path: String, maxSide: Int) {
    var copy = b.px
    let ctx = CGContext(data: &copy, width: b.w, height: b.h, bitsPerComponent: 8, bytesPerRow: b.w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let full = ctx.makeImage()!
    let k = min(1.0, Double(maxSide) / Double(max(b.w, b.h)))
    let W = max(1, Int(Double(b.w) * k)), H = max(1, Int(Double(b.h) * k))
    let out = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    out.interpolationQuality = .high
    out.draw(full, in: CGRect(x: 0, y: 0, width: W, height: H))
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, out.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("yazıldı \(path)  \(W)x\(H)")
}

func lum(_ b: Bitmap, _ x: Int, _ y: Int) -> Double {
    0.299 * Double(b[x, y, 0]) + 0.587 * Double(b[x, y, 1]) + 0.114 * Double(b[x, y, 2])
}

/// 8-bağlantılı bileşenler: etiket dizisi + her bileşenin piksel sayısı
func components(_ mask: [Bool], _ w: Int, _ h: Int) -> ([Int], [Int]) {
    var label = Array(repeating: -1, count: w * h)
    var sizes: [Int] = []
    var stack: [Int] = []
    for i in 0..<(w * h) where mask[i] && label[i] < 0 {
        let id = sizes.count
        var n = 0
        label[i] = id; stack.append(i)
        while let j = stack.popLast() {
            n += 1
            let x = j % w, y = j / w
            for dy in -1...1 { for dx in -1...1 {
                let nx = x + dx, ny = y + dy
                if nx < 0 || ny < 0 || nx >= w || ny >= h { continue }
                let k = ny * w + nx
                if mask[k] && label[k] < 0 { label[k] = id; stack.append(k) }
            } }
        }
        sizes.append(n)
    }
    return (label, sizes)
}

func dilate(_ m: [Bool], _ w: Int, _ h: Int, _ r: Int) -> [Bool] {
    var out = m
    for y in 0..<h { for x in 0..<w where m[y * w + x] {
        for dy in -r...r { for dx in -r...r {
            let nx = x + dx, ny = y + dy
            if nx >= 0, ny >= 0, nx < w, ny < h { out[ny * w + nx] = true }
        } }
    } }
    return out
}

/// Ayrılabilir kare çekirdekle hızlı genişletme
func dilateFast(_ m: [Bool], _ w: Int, _ h: Int, _ r: Int) -> [Bool] {
    var tmp = Array(repeating: false, count: w * h), out = tmp
    for y in 0..<h {
        var last = -1_000_000
        for x in 0..<w { if m[y * w + x] { last = x }; if x - last <= r { tmp[y * w + x] = true } }
        last = 1_000_000
        for x in stride(from: w - 1, through: 0, by: -1) { if m[y * w + x] { last = x }; if last - x <= r { tmp[y * w + x] = true } }
    }
    for x in 0..<w {
        var last = -1_000_000
        for y in 0..<h { if tmp[y * w + x] { last = y }; if y - last <= r { out[y * w + x] = true } }
        last = 1_000_000
        for y in stride(from: h - 1, through: 0, by: -1) { if tmp[y * w + x] { last = y }; if last - y <= r { out[y * w + x] = true } }
    }
    return out
}

func wizard(_ inPath: String, _ outPath: String, maxSide: Int, closeR: Int = 0) {
    let b = load(inPath)
    let w = b.w, h = b.h
    var ink = (0..<(w * h)).map { lum(b, $0 % w, $0 / w) < 140 }
    // küçük lekeleri at (en büyük bileşenin %1'inden küçükler)
    let (lab, sizes) = components(ink, w, h)
    let big = sizes.max() ?? 1
    for i in 0..<(w * h) where ink[i] && sizes[lab[i]] < big / 100 { ink[i] = false }
    // ince, uzun çizgileri (görselin kenar çerçevesi) at
    var bb = Array(repeating: (Int.max, Int.max, Int.min, Int.min), count: sizes.count)
    for i in 0..<(w * h) where lab[i] >= 0 {
        let x = i % w, y = i / w, id = lab[i]
        bb[id] = (min(bb[id].0, x), min(bb[id].1, y), max(bb[id].2, x), max(bb[id].3, y))
    }
    for i in 0..<(w * h) where ink[i] {
        let r = bb[lab[i]], cw = r.2 - r.0 + 1, ch = r.3 - r.1 + 1
        if (cw > w / 3 && ch < h / 60) || (ch > h / 3 && cw < w / 60) { ink[i] = false }
        if r.0 <= 2 || r.1 <= 2 || r.2 >= w - 3 || r.3 >= h - 3 { ink[i] = false }   // kenara değen çerçeve
    }
    // dış alanı kenarlardan doldur (çizgideki küçük boşluklardan sızmasın diye çizgi kalınlaştırılmış)
    var wall = dilate(ink, w, h, max(2, w / 300))
    if closeR > 0 {   // morfolojik kapama: tarama çizgileri arasındaki boşlukları kapat (sepet gövdesi)
        let d = dilateFast(ink, w, h, closeR)
        let e = dilateFast(d.map { !$0 }, w, h, closeR).map { !$0 }
        for i in 0..<(w * h) where e[i] {
            let x = i % w, y = i / w   // görsel kenarına yapışık dolgu oluşmasın
            if x > closeR && x < w - closeR && y > closeR && y < h - closeR { wall[i] = true }
        }
    }
    var outside = Array(repeating: false, count: w * h)
    var stack: [Int] = []
    for x in 0..<w { stack.append(x); stack.append((h - 1) * w + x) }
    for y in 0..<h { stack.append(y * w); stack.append(y * w + w - 1) }
    while let j = stack.popLast() {
        if outside[j] || wall[j] { continue }
        outside[j] = true
        let x = j % w, y = j / w
        if x > 0 { stack.append(j - 1) }; if x < w - 1 { stack.append(j + 1) }
        if y > 0 { stack.append(j - w) }; if y < h - 1 { stack.append(j + w) }
    }
    // dilate'in yuttuğu dış şeridi geri kazan: dış alana komşu, mürekkep olmayan duvar pikselleri de dış
    var ext = outside
    for _ in 0..<(max(2, w / 300) + 1) {
        var grow = ext
        for i in 0..<(w * h) where !ext[i] && !ink[i] {
            let x = i % w, y = i / w
            if (x > 0 && ext[i - 1]) || (x < w - 1 && ext[i + 1]) || (y > 0 && ext[i - w]) || (y < h - 1 && ext[i + w]) { grow[i] = true }
        }
        ext = grow
    }
    let near = dilate(ink, w, h, 2)
    var o = Bitmap(w: w, h: h)
    var minX = w, minY = h, maxX = 0, maxY = 0
    for i in 0..<(w * h) {
        let x = i % w, y = i / w
        let L = lum(b, x, y)
        var a: Double, v: Double
        if ink[i] { a = 1; v = 18 }
        else if ext[i] { a = max(0, min(1, (225 - L) / 120)); v = 18 }   // yumuşak kenar
        else { a = 1; v = min(252, L * 1.02) }                            // içi: kâğıt beyazı
        if ext[i] && !near[i] { a = 0 }
        let A = UInt8(a * 255), V = UInt8(v * a)
        o[x, y, 0] = V; o[x, y, 1] = V; o[x, y, 2] = V; o[x, y, 3] = A
        if a > 0.5 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
    }
    // kırp (CGContext belleği alttan üste: y ekseni ters değil; bitmap üstten satır sırası)
    let pad = 4
    minX = max(0, minX - pad); minY = max(0, minY - pad); maxX = min(w - 1, maxX + pad); maxY = min(h - 1, maxY + pad)
    var c = Bitmap(w: maxX - minX + 1, h: maxY - minY + 1)
    for y in 0..<c.h { for x in 0..<c.w { for k in 0..<4 { c[x, y, k] = o[x + minX, y + minY, k] } } }
    save(c, outPath, maxSide: maxSide)
}

/// Sepet: tam çizim (arka katman) + ağzın önündeki kenar (ön katman; domateslerin altını örter)
func basket(_ inPath: String, _ outDir: String, maxSide: Int) {
    let tmp = "\(outDir)/.sepet_tam.png"
    wizard(inPath, tmp, maxSide: 4000, closeR: 28)
    let full = load(tmp)
    try? FileManager.default.removeItem(atPath: tmp)
    let src = load(inPath)
    // ağız elipsi (orijinal görsel oranlarıyla); kırpma çok küçük olduğundan oranlar yeterince yakın
    let sx = Double(full.w) / Double(src.w), sy = Double(full.h) / Double(src.h)
    let cx = 600 * sx, cy = 480 * sy, a = 505 * sx, b = 345 * sy
    var front = full
    for y in 0..<full.h { for x in 0..<full.w {
        let dx = (Double(x) - cx) / a, dy = (Double(y) - cy) / b
        if !(dx * dx + dy * dy > 1 && Double(y) > cy) { for k in 0..<4 { front[x, y, k] = 0 } }
    } }
    save(full, "\(outDir)/sepet_arka.png", maxSide: maxSide)
    save(front, "\(outDir)/sepet_on.png", maxSide: maxSide)
}

/// Kiraz domatesler (bej zemin, kırmızı disk + kontur çanak): gövde ve kontur tek renk (uygulamada boyanır),
/// çanağın içi krem (ayrı katman). Yalnızca tek başına duran domatesler alınır.
func cherryTomatoes(_ inPath: String, _ outDir: String) -> Int {
    let b = load(inPath)
    let w = b.w, h = b.h
    func alpha(_ x: Int, _ y: Int) -> Double { max(0, min(1, (200 - Double(b[x, y, 1])) / 130)) }
    let mask = (0..<(w * h)).map { alpha($0 % w, $0 / w) > 0.25 }
    let (lab, sizes) = components(mask, w, h)
    var bb = Array(repeating: (Int.max, Int.max, Int.min, Int.min), count: sizes.count)
    for i in 0..<(w * h) where lab[i] >= 0 {
        let x = i % w, y = i / w, id = lab[i]
        bb[id] = (min(bb[id].0, x), min(bb[id].1, y), max(bb[id].2, x), max(bb[id].3, y))
    }
    let singles = (0..<sizes.count).filter { id in
        let r = bb[id], cw = r.2 - r.0, ch = r.3 - r.1
        return sizes[id] > 800 && cw > 40 && ch > 40 && cw < 115 && ch < 115
    }.sorted { bb[$0].1 * 10000 + bb[$0].0 < bb[$1].1 * 10000 + bb[$1].0 }
    var n = 0
    for id in singles {
        let r = bb[id], pad = 3
        let x0 = max(0, r.0 - pad), y0 = max(0, r.1 - pad), x1 = min(w - 1, r.2 + pad), y1 = min(h - 1, r.3 + pad)
        let cw = x1 - x0 + 1, ch = y1 - y0 + 1
        var m = Array(repeating: false, count: cw * ch)
        for y in 0..<ch { for x in 0..<cw { m[y * cw + x] = lab[(y + y0) * w + x + x0] == id } }
        // kapalı bej bölgeler = çanağın içi
        var outside = Array(repeating: false, count: cw * ch)
        var st: [Int] = []
        for x in 0..<cw { st.append(x); st.append((ch - 1) * cw + x) }
        for y in 0..<ch { st.append(y * cw); st.append(y * cw + cw - 1) }
        while let j = st.popLast() {
            if outside[j] || m[j] { continue }
            outside[j] = true
            let x = j % cw, y = j / cw
            if x > 0 { st.append(j - 1) }; if x < cw - 1 { st.append(j + 1) }
            if y > 0 { st.append(j - cw) }; if y < ch - 1 { st.append(j + cw) }
        }
        var body = Bitmap(w: cw, h: ch), leaf = body
        for y in 0..<ch { for x in 0..<cw {
            let j = y * cw + x
            let gl = lab[(y + y0) * w + x + x0]
            let a = (gl >= 0 && gl != id) ? 0 : alpha(x + x0, y + y0)
            if !outside[j] && !m[j] {
                // krem iç; altına da gövde rengi gelmesin diye yalnızca yaprak katmanı
                leaf[x, y, 0] = 240; leaf[x, y, 1] = 233; leaf[x, y, 2] = 216; leaf[x, y, 3] = 255
            } else if m[j] || (a > 0 && !outside[j]) || a > 0.05 {
                let v = 250 * a
                body[x, y, 0] = UInt8(v); body[x, y, 1] = UInt8(v); body[x, y, 2] = UInt8(v); body[x, y, 3] = UInt8(a * 255)
            }
        } }
        save(body, "\(outDir)/domates\(n)_govde.png", maxSide: 120)
        save(leaf, "\(outDir)/domates\(n)_yaprak.png", maxSide: 120)
        n += 1
    }
    print("kiraz domates sayısı: \(n)")
    return n
}

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
wizard("\(root)/Art/buyucu_ayakta.jpg", "\(root)/Resources/buyucu_ayakta.png", maxSide: 400)
wizard("\(root)/Art/buyucu_asa.jpg", "\(root)/Resources/buyucu_asa.png", maxSide: 400)
wizard("\(root)/Art/buyucu_yildiz.jpg", "\(root)/Resources/buyucu_yildiz.png", maxSide: 400)
wizard("\(root)/Art/buyucu_mola.jpg", "\(root)/Resources/buyucu_mola.png", maxSide: 400)
let nTom = cherryTomatoes("\(root)/Art/domatesler_kiraz.jpg", "\(root)/Resources")
for k in nTom..<12 {   // önceki çizimlerden kalan fazla domatesleri sil
    for part in ["govde", "yaprak"] { try? FileManager.default.removeItem(atPath: "\(root)/Resources/domates\(k)_\(part).png") }
}
basket("\(root)/Art/sepet.jpg", "\(root)/Resources", maxSide: 360)
