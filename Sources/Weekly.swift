import SwiftUI

// MARK: - Haftalık görünüm (bugünün sepetine sağ tıklayınca açılır)

struct WeeklyView: View {
    @ObservedObject var store: TomatoStore
    @State private var weekOffset = 0            // 0 = bu hafta, -1 = geçen hafta …

    static let dayNames = ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2                       // hafta Pazartesi başlar
        c.locale = Locale(identifier: "tr_TR")
        return c
    }

    private var weekStart: Date {
        let start = cal.dateInterval(of: .weekOfYear, for: Date())!.start
        return cal.date(byAdding: .weekOfYear, value: weekOffset, to: start)!
    }

    private func tomatoes(on day: Date) -> [Tomato] { store.items.filter { cal.isDate($0.date, inSameDayAs: day) } }

    var body: some View {
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: weekStart)! }
        let counts = days.map { tomatoes(on: $0).count }
        let total = counts.reduce(0, +)
        let best = counts.max() ?? 0
        let fmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "tr_TR"); f.dateFormat = "d MMM"; return f }()

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }.buttonStyle(.borderless)
                VStack(spacing: 1) {
                    Text(weekOffset == 0 ? "Bu hafta" : (weekOffset == -1 ? "Geçen hafta" : "\(-weekOffset) hafta önce"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text("\(fmt.string(from: days[0])) – \(fmt.string(from: days[6]))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless).disabled(weekOffset >= 0)
            }
            VStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let day = days[i]
                    let isToday = cal.isDateInToday(day)
                    let future = day > Date() && !isToday
                    let list = tomatoes(on: day)
                    HStack(spacing: 8) {
                        Text(WeeklyView.dayNames[i])
                            .font(.system(size: 12, weight: isToday ? .bold : .regular, design: .rounded))
                            .foregroundStyle(future ? .tertiary : .primary)
                            .frame(width: 70, alignment: .leading)
                        Canvas { ctx, size in
                            let r: CGFloat = 7, step: CGFloat = 19
                            let fit = Int((size.width - 4) / step)
                            for (k, t) in list.prefix(fit).enumerated() {
                                drawTomato(&ctx, center: CGPoint(x: r + 2 + CGFloat(k) * step, y: size.height / 2 + 1),
                                           r: r, color: t.color, golden: t.golden,
                                           seed: (t.hue * 97 + t.bri * 13).truncatingRemainder(dividingBy: 1))
                            }
                            if list.count > fit {
                                ctx.draw(Text("+\(list.count - fit)").font(.caption2.bold()).foregroundColor(.secondary),
                                         at: CGPoint(x: size.width - 10, y: size.height / 2))
                            }
                        }
                        .frame(height: 22)
                        Text(list.isEmpty ? (future ? "" : "–") : "\(list.count)")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(list.count == best && best > 0 ? Color(red: 0.75, green: 0.22, blue: 0.16) : .secondary)
                            .frame(width: 24, alignment: .trailing)
                    }
                    .padding(.vertical, 3).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isToday ? Color.red.opacity(0.08) : .clear))
                }
            }
            Divider()
            HStack {
                Text("Haftalık toplam").font(.callout)
                Spacer()
                Text("\(total) domates · \(total * Pref.workMin / 60) sa \(total * Pref.workMin % 60) dk odak")
                    .font(.callout.bold())
            }
            Text("Tüm zamanlar: \(store.items.count) domates")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 380)
    }
}
