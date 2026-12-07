# 🍅 Domates Büyücüsü

*[English below](#english)*

> Bu sadece bir hobi çalışmasıdır. · *This is just a hobby project.*

Masaüstünde dolaşan, el çizimi bir büyücü olan macOS pomodoro asistanı. Sen çalıştıkça büyücünün asasının ucunda bir domates büyür. Tur bitince büyücü domatesi alıp Dock'un üstünde duran günlük sepetine bırakır. Molada piposuyla uzanır, istersen görevlerini de tutar.

![Büyücünün hâlleri](docs/buyucu.png)

## Özellikler

- **Pomodoro zamanlayıcısı:** 25 dk odak, 5 dk mola, her 4 turda bir 15 dk uzun mola. Süreler ayarlardan değiştirilebilir.
- **Gezen büyücü:** Odakta asasıyla sakin sakin dolaşır, asanın ucundaki domates süre ilerledikçe büyüyüp kızarır. Boştayken uyur.
- **Domates sepeti:** Biten her pomodoro bir domates olur. Büyücü onu taşıyıp bugünün sepetine bırakır; her 4. domates altın yıldızlıdır. Domatesler kalıcı olarak saklanır.
- **Sigara molası:** Molada büyücü piposuyla uzanır, közü yanıp söner, dumanı yükselir. Ara sıra kalkıp zıplayarak dolaşır.
- **Haftalık özet:** Sepete sağ tıklayınca o haftanın günlük domatesleri ve toplam odak süresi görünür. Geçmiş haftalara da bakılabilir.
- **Görevler:** Büyücüye sağ tıklayınca görev listesi açılır; görev eklenir, tık tık işaretlenir.
- **Bildirim ve ses:** Tur bitince macOS bildirimi gelir ve ses çalar.
- **Menü çubuğu:** 🍅 simgesinde kalan süre görünür. Başlat/duraklat, atla, sıfırla, ayarlar ve girişte başlatma buradan yönetilir.
- **Az CPU:** Boştayken neredeyse hiç çizim yapmaz. Animasyonlar yalnızca gerektiğinde, düşük kare hızında çalışır.

| Sigara molası | Bugünün sepeti |
|---|---|
| ![Sigara molası](docs/sigara-molasi.png) | ![Sepet](docs/sepet.png) |

| Haftalık özet | Görevler |
|---|---|
| ![Haftalık](docs/haftalik.png) | ![Görevler](docs/gorevler.png) |

## Kullanım

| Ne yapınca | Ne olur |
|---|---|
| Büyücüye tıkla | Zamanlayıcıyı başlatır / duraklatır |
| Büyücüye sağ tıkla | Görev listesini açar (köşedeki **…** zamanlayıcı menüsünü açar) |
| Büyücüyü sürükle | Yerini değiştirir |
| Sepete sağ tıkla | Haftalık özeti açar |
| Sepeti sürükle | Sepeti kenara çeker (menüden Dock'un üstüne geri alınabilir) |
| Menü çubuğundaki 🍅 | Tüm kontroller ve ayarlar |

## Kurulum

Gereksinimler: macOS 14 veya üstü, Apple Silicon, Xcode Komut Satırı Araçları (Swift 5.9+).

```bash
git clone <depo-adresi>
cd Pomodoro
./build.sh
open build/DomatesBuyucusu.app
```

`build.sh` Xcode projesi kullanmadan `swiftc` ile derler ve uygulamayı ad-hoc olarak imzalar. Uygulama Dock'ta görünmez, yalnızca menü çubuğunda ve masaüstünde durur.

## Proje yapısı

```
Sources/
  App.swift      pencereler, gezinme, zamanlayıcı olayları, menüler
  Model.swift    pomodoro zamanlayıcısı, domates kaydı, ayarlar
  Views.swift    büyücü ve sepet çizimi (SwiftUI Canvas), ayarlar penceresi
  Tasks.swift    görev listesi
  Weekly.swift   haftalık özet
  main.swift     giriş noktası (+ --render önizleme modu)
Art/             kaynak çizimler (jpg)
Resources/       şeffaf sprite'lar (tools/prepare.swift üretir)
tools/prepare.swift  çizimleri sprite'a çeviren betik
docs/            README görselleri
```

Çizimleri değiştirdiysen sprite'ları yeniden üretmek için:

```bash
swiftc -O tools/prepare.swift -o /tmp/prepare && /tmp/prepare "$PWD"
```

## Veriler

- Domatesler: `~/Library/Application Support/DomatesBuyucusu/domatesler.json`
- Görevler: `~/Library/Application Support/DomatesBuyucusu/gorevler.json`
- Ayarlar: `defaults read local.domatesbuyucusu`

## Geliştirici notları

- **Hızlı test modu:** `defaults write local.domatesbuyucusu testSecondsPerMinute -float 1` ile 1 dakika 1 saniye sayılır. Kapatmak için `defaults delete local.domatesbuyucusu testSecondsPerMinute`.
- **Ekran dışı önizleme:** `build/DomatesBuyucusu.app/Contents/MacOS/DomatesBuyucusu --render <klasör>` karakterin tüm hâllerini, sepeti, görev listesini ve haftalık özeti PNG olarak çizer.
- **Diğer bayraklar:** `--demo` örnek domateslerle açar (kaydetmez), `--autostart` açılışta zamanlayıcıyı başlatır.

## Görseller hakkında

Büyücü, domates ve sepet çizimleri bana ait değil; hepsini Pinterest'te buldum. Tüm hakları çizimlerin sahiplerine aittir. Bu proje sadece bir hobi çalışmasıdır; ticari bir amacı yoktur.

**Çizimlerden biri sana aitse** lütfen bu depoda bir [issue aç](https://github.com/applejackdotcom/domates-buyucusu/issues/new), hemen yayından kaldırayım. Şimdiden özür dilerim. İstersen kaldırmak yerine adını ve bağlantını buraya eklerim.

---

<a id="english"></a>

# 🍅 Tomato Wizard (English)

A macOS pomodoro companion: a hand‑drawn wizard who wanders around your desktop. While you focus, a tomato grows on the tip of his wand. When a session ends, he carries the tomato to today's basket sitting right above the Dock. During breaks he lies back with his pipe, and he can keep your to‑do list too.

## Features

- **Pomodoro timer:** 25 min focus, 5 min break, a 15 min long break every 4 rounds. All durations are configurable.
- **Wandering wizard:** strolls calmly while you focus, and the tomato on his wand grows and ripens as time passes. Sleeps when idle.
- **Tomato basket:** every finished pomodoro becomes a tomato that the wizard drops into today's basket. Every 4th one gets a golden star. Tomatoes are saved permanently.
- **Smoke break:** on breaks he reclines with his pipe while the ember glows and smoke rises, getting up now and then for a little hop around.
- **Weekly view:** right‑click the basket to see this week's tomatoes per day and total focus time, and browse past weeks.
- **Tasks:** right‑click the wizard to open a to‑do list where you can add tasks and tick them off.
- **Notifications and sound** when a session ends.
- **Menu bar:** the 🍅 item shows the remaining time and holds start/pause, skip, reset, settings and launch at login.
- **Light on CPU:** almost no drawing when idle. Animations run only when needed, at a low frame rate.

## Controls

| Action | Result |
|---|---|
| Click the wizard | Start / pause the timer |
| Right‑click the wizard | Open the task list (the **…** button opens the timer menu) |
| Drag the wizard | Move him |
| Right‑click the basket | Open the weekly view |
| Drag the basket | Move it aside (reset from the menu) |
| 🍅 in the menu bar | All controls and settings |

## Build

Requirements: macOS 14+, Apple Silicon, Xcode Command Line Tools (Swift 5.9+).

```bash
git clone <repo-url>
cd Pomodoro
./build.sh
open build/DomatesBuyucusu.app
```

`build.sh` compiles with plain `swiftc` (no Xcode project) and ad‑hoc signs the app. The app has no Dock icon; it lives in the menu bar and on the desktop.

Source layout, data locations and developer flags (`--render`, `--demo`, `--autostart`, `testSecondsPerMinute`) are described in the Turkish section above.

## About the artwork

The wizard, tomato and basket drawings are not mine; I found them on Pinterest. All rights belong to their original artists. This is just a hobby project with no commercial purpose.

**If one of these drawings is yours,** please [open an issue](https://github.com/applejackdotcom/domates-buyucusu/issues/new) and I will take it down right away. I apologize in advance. If you prefer, I can credit you with your name and a link instead.
