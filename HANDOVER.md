# Handover: gabungkan Herdr Notch ke NotchPing (`../ping`)

Untuk sesi agent yang bekerja di `/Users/ircham/dev/projects/ping`. Sumber ada di
`/Users/ircham/dev/projects/herdr-notch` (baca saja, jangan diubah dari sesi ini).

## Tujuan

Herdr Notch (project terpisah) dijadikan salah satu modul di NotchPing. NotchPing sudah punya modul
**AI Agents**, tapi hanya menampilkan *pulse* di outline notch (`AgentMonitor`, `AgentSignal`,
`NotchSignal`). Yang ditambahkan: **notifikasi berupa panel yang membesar keluar dari notch**
(notch expanding) untuk alert agen, termasuk dari Herdr.

Setelah selesai, `herdr-notch` tidak lagi berdiri sendiri (satu app, satu proses, satu pengaturan).

## Apa yang dilakukan Herdr Notch

Dua bagian:

1. **Mod Herdr (JS, `mod/`)**: berjalan di dalam Herdr, polling `agents()` tiap 500 ms. `track.js`
   memutuskan alert mana yang di-*post* dan di-*clear*. `words.js` merangkai teks pesan dari layar
   agen (`hc read --lines 80`). Mod tidak menggambar apa pun, hanya memanggil app lewat
   `open -g -n HerdrNotch.app --args post|clear|settings ...`.
2. **App Swift (`Sources/`, ±900 baris)**: `NSPanel` di notch, antrean alert, IPC, settings, suara.

| File | Isi |
|---|---|
| `Sources/queue.swift` | `Alert`, `Message`, `AlertQueue`. Tanpa UI, sudah ada tes (`tests/queue_tests.swift`). **Paling mudah dipindah apa adanya.** |
| `Sources/main.swift` | `Motion` + `Player` (keyframe buka/tutup), `Model` (state, timer, hover, `activate()` yang menjalankan `herdr-app`), `NotchShape`, `AgentIcon`, `StatusGlyph`, `NotchView`, `AppDelegate` (panel + penempatan di notch) |
| `Sources/ipc.swift` | Unix socket di temp dir. Launch kedua mengirim pesan ke proses yang sudah hidup. |
| `Sources/settings.swift` | Preferensi: tampil/tidak, durasi, per jenis alert ("Needs you", "Finished") |
| `Sources/sound.swift` | Suara per jenis, volume, mute |
| `mod/*.js` | Sisi Herdr, lihat di atas |

### Perilaku yang harus dipertahankan (lihat README herdr-notch)

- "Needs you" (blocked) didahulukan dari "Finished", dan menginterupsi "Finished" yang sedang tampil.
- Dalam jenis yang sama: first come, first shown. Satu terminal hanya punya satu alert.
- Saat pointer di atas panel, alert di bawahnya tidak diganti (`held`).
- Alert ditarik kembali ketika agennya dijawab, dilihat, atau ditutup (`clear`).
- Klik panel → lompat ke agen (`herdr-app` di `~/.local/bin`). Flick ke atas → simpan. Klik kanan → mute / Settings.
- Alert dengan `terminal == "preview"` dikirim dari jendela Settings, tanpa agen di baliknya.

## Apa yang sudah ada di NotchPing (dari pembacaan sekilas, **verifikasi sendiri**)

- Xcode project (`NotchPing.xcodeproj`), macOS 15, **Swift 6** (strict concurrency, banyak
  `nonisolated`). Herdr Notch dikompilasi `swiftc -swift-version 5` di macOS 14, jadi kode yang
  dipindah hampir pasti butuh penyesuaian isolation (`@MainActor`, `Sendable`).
- `Models/AgentSignal.swift`: `AgentKind` (claude, gemini, antigravity, codex, cursor, generic),
  `AgentState` (running, attention, done, error, clear) dengan TTL.
- `Services/AgentSocketServer.swift`: socket `0600` di `~/Library/Application Support/NotchPing/agent.sock`
  (HTTP POST dan raw JSON lines). `Services/AgentMonitor.swift` mengolahnya jadi sinyal.
  `Services/AgentHookInstaller.swift` memasang hook Claude/Gemini/Antigravity/Codex.
- `UI/NotchOverlayController` + `NotchOverlayPanel` (`ignoresMouseEvents = true`, level statusBar+1,
  sama seperti panel Herdr Notch tapi **tidak interaktif**) + `NotchOverlayView` + `NotchGeometry`.
- `Services/NotchHoverMonitor.swift`, `FullscreenDetector.swift`, `SkyLightSpaceHost.swift`.
- Settings sidebar: Overview, Ping, AI Agents, Appearance, Updates (`SettingsView`, `AgentSettingsView`).
- Rilis lewat Sparkle, versi sekarang 1.2.1. Ada `CHANGELOG.md` dan `scripts/`.

## Keputusan desain yang perlu Anda ambil (rekomendasi di tiap poin)

1. **Panel kedua, bukan mengubah overlay yang ada.** Overlay pulse itu `ignoresMouseEvents = true`
   dan hanya outline; panel expanding perlu menerima klik, hover, dan flick. Buat
   `NotchAlertPanel` + controller sendiri (turunan `ClickHostingView` / `.nonactivatingPanel` dari
   `main.swift`), pakai ulang `NotchGeometry` untuk ukuran notch dan observer layar yang sudah ada.
   Pulse dan panel jalan berdampingan: pulse tetap jadi indikator ambient, panel jadi alert eksplisit.
2. **Hapus IPC sendiri, pakai `AgentSocketServer`.** Herdr Notch butuh `ipc.swift` dan single-instance
   lock hanya karena mod meluncurkan app per pesan. Di NotchPing app sudah resident dengan socket.
   Mod Herdr sebaiknya mengirim ke socket itu (atau lewat `notchctl`) alih-alih `open -n`. Itu
   berarti **protokol socket perlu diperluas** untuk membawa: `kind` (blocked/done), `agent`,
   `space`, `tab`, `message`, `terminal` (id untuk dedup/clear), dan `stamp`. Cek dulu apakah
   payload sekarang sudah cukup; kalau belum, tambah field opsional agar hook lama tidak rusak.
3. **Satu sumber kebenaran status.** Hook Claude/Gemini/dll. yang sudah dipasang NotchPing juga bisa
   memicu alert expanding (state `attention` ≈ "Needs you", `done` ≈ "Finished"), tidak hanya Herdr.
   Rekomendasi: `AgentMonitor` jadi satu-satunya pintu, dan alert panel adalah *consumer* dari
   perubahan state di sana. Hindari dua jalur yang bisa menampilkan alert ganda untuk agen yang sama.
4. **Pengaturan masuk ke tab AI Agents** (bagian baru "Alerts"), bukan jendela Settings terpisah:
   tampil/tidak, durasi, suara per jenis, volume, mute. Pindahkan ke `AppSettings` (bukan
   `UserDefaults` mentah seperti `settings.swift`), dan ganti item "Settings" di menu klik-kanan
   alert dengan membuka tab itu.
5. **Mod Herdr tetap hidup di repo `herdr-notch` atau dipindah ke `ping/integrations/herdr/`?**
   Rekomendasi: pindah ke `ping`, dan tambahkan tombol "Install Herdr mod" di AI Agents (mirip
   `AgentHookInstaller`: salin ke `~/.config/herdr-app/mods/notch-alerts`, jangan timpa `mod.json`
   yang sudah ada). Lisensi: `mod/` adalah turunan `better-alerts` (Apache-2.0), sertakan
   `mod/LICENSE` dan `mod/NOTICE` dan jelaskan di README. Kode Swift-nya MIT; pastikan lisensi
   `ping` kompatibel.

## Urutan kerja yang disarankan

1. Baca file NotchPing di atas dan `Sources/main.swift` + `Sources/queue.swift` dari herdr-notch.
2. Pindahkan `queue.swift` apa adanya (tambah ke target, sesuaikan Swift 6) beserta tesnya ke
   `NotchPingTests`. Tes-nya dulu harus hijau sebelum menyentuh UI.
3. Bangun `NotchAlertPanel` + `NotchAlertView` dari `NotchView`/`NotchShape`/`Motion`/`Player`.
   Hapus bagian yang spesifik Herdr (`activate()` memanggil `herdr-app`) ke balik protokol/closure
   per jenis agen, supaya agen non-Herdr bisa punya aksi klik sendiri (atau tanpa aksi).
4. Sambungkan ke `AgentMonitor` / socket (keputusan 2 dan 3).
5. Pindahkan suara dan pengaturan (keputusan 4).
6. Pindahkan mod Herdr, ubah `send()` di `mod/main.js` dari `open -g -n ... --args` ke socket/`notchctl`
   (keputusan 2), jalankan `tests/mod.test.mjs` (`test.sh`, butuh Node 22.12+).
7. Fullscreen: panel harus ikut `FullscreenDetector` (sembunyi saat fullscreen) kecuali Anda sengaja
   ingin alert tetap muncul; putuskan dan catat di CHANGELOG.
8. Update README dan `CHANGELOG.md` ping (bahasa polos untuk pengguna, sesuai kebiasaan commit
   terakhir). Jangan bump versi; itu lewat `scripts/bump-version.sh`.

## Jebakan yang sudah diketahui

- **Alert berhenti muncul**: commit terakhir herdr-notch (`f0a71f4 chore: log panel state to diagnose
  alerts that stop showing`) menambahkan log untuk bug ini dan **penyebabnya belum ditemukan**.
  Jangan salin bug itu ke NotchPing. Lihat bagian log di README herdr-notch
  (`log show --predicate 'subsystem == "dev.ircham.herdr-notch"'`) dan `Model.show/close/reveal`
  untuk dugaan (state `Stage` tidak kembali ke `hidden` setelah animasi diinterupsi, atau `Player`
  tidak memanggil `done`). Tulis tes untuk transisi stage saat alert diganti di tengah animasi.
- Panel harus `nonactivatingPanel` dan `acceptsFirstMouse = true` agar klik pertama langsung bekerja
  tanpa mencuri fokus dari terminal.
- Penempatan memakai `safeAreaInsets.top > 0` + `auxiliaryTopLeftArea/RightArea`; pada layar tanpa
  notch ada fallback ke `NSScreen.main`. `NotchGeometry` di ping kemungkinan sudah menangani ini,
  jangan duplikasi.
- Satu terminal = satu alert; `clear` membawa `stamp` agar `clear` basi tidak menghapus alert yang
  lebih baru. Pertahankan logika `latest` di `AlertQueue`.
- Sub-agent tidak memposting alert (induknya yang bicara). Itu ada di `track.js`, jangan hilang.
- Ikon agen dibaca dari `~/.config/herdr-app/icons/*.svg` (`AgentIcon`). Untuk agen non-Herdr perlu
  ikon bawaan; NotchPing belum punya.
- Build herdr-notch memakai `codesign --sign -` ad hoc dan `pkill -x HerdrNotch`. Tidak relevan
  setelah digabung; hapus asumsi itu.

## Selesai kalau

- Alert Herdr muncul sebagai panel yang tumbuh dari notch di NotchPing, dengan perilaku antrean di atas.
- Minimal satu agen non-Herdr (mis. Claude Code lewat hook yang sudah ada) memicu alert yang sama.
- Pulse yang lama tetap bekerja tanpa regresi.
- Tes antrean dan tes mod hijau; `xcodebuild test` hijau.
- Satu app, satu pengaturan; `herdr-notch` tinggal diarsipkan (jangan dihapus oleh sesi ini).
