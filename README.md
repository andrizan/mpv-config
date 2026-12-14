# mpv-config

Konfigurasi [mpv](https://mpv.io) dengan preset untuk laptop (Linux dan Windows) dan
desktop Windows.

**Wajib mpv ≥ 0.42** ([v0.42.0](https://github.com/mpv-player/mpv/releases/tag/v0.42.0)).
OSC yang dipakai adalah OSC bawaan, dan thumbnail thumbfast serta subtitle yang naik di atas
bar baru didukung OSC bawaan mulai 0.42.

## Instalasi

Clone repo ini ke folder config mpv, lalu salin salah satu preset menjadi `mpv.conf`
(`mpv.conf` sengaja tidak di-commit).

| OS | Folder config |
|---|---|
| Linux | `~/.config/mpv` |
| Windows | `%APPDATA%\mpv` |

```sh
# Linux
cp ./mpv.conf.low.linux ~/.config/mpv/mpv.conf
```

```powershell
# Windows
Copy-Item .\mpv.conf.height "$env:APPDATA\mpv\mpv.conf"
```

## Preset

| Preset | Perangkat | Render | Decode | Upscaler default |
|---|---|---|---|---|
| `mpv.conf.height` | Desktop Windows 11: Ryzen 9 9900X, RTX 4060, DDR5 32 GB, NVMe Gen4 | Vulkan (`gpu-next`) di RTX 4060 | NVDEC, termasuk AV1 | ArtCNN C4F32 DS |
| `mpv.conf.low.linux` | Laptop HP Pavilion Gaming 15-ec0001ax (CachyOS): Ryzen 5 3550H + Vega 8, GTX 1050 3 GB | Vulkan; GPU dipilih profil daya | VA-API (Vega) / NVDEC (GTX 1050) | ArtCNN C4F16 |
| `mpv.conf.low.windows` | Laptop yang sama, di Windows | D3D11 | `d3d11va` | — |

Catatan per preset:

- **`mpv.conf.height`**: memakai `profile=gpu-hq`, `video-sync=display-resample`, dan
  interpolasi. Profil tambahan: `4k-native`, `low-quality-source`, `performance`,
  `max-quality`, `d3d11-fallback` (kalau Vulkan bermasalah), dan `streaming` (otomatis untuk
  http/https/ytdl). `power-profile.lua` dimatikan karena desktop tidak punya baterai.
- **`mpv.conf.low.linux`**: AV1 tetap di-decode CPU, karena GTX 1050 maupun Vega 8 tidak
  mendukung decode AV1 di hardware.
- **`mpv.conf.low.windows`**: profil `full-performance` memaksa
  `d3d11-adapter="NVIDIA GeForce GTX 1050"`; ubah atau kosongkan kalau nama adapter berbeda.
  Profil `vulkan-nvdec` dan `compat-auto` tersedia sebagai alternatif.

## Profil daya otomatis (laptop)

`scripts/power-profile.lua` memilih profil berdasarkan status charger, dicek tiap 10 detik
(Linux: `/sys/class/power_supply`, Windows: `GetSystemPowerStatus` lewat LuaJIT FFI, tanpa membuka
PowerShell; PowerShell hanya cadangan kalau mpv tidak memakai LuaJIT). Perpindahan profil langsung berlaku
di tengah pemutaran, tanpa perlu membuka ulang mpv.

| Status | Profil | Isi (`mpv.conf.low.linux`) |
|---|---|---|
| Charger dicabut | `battery` | Render di Vega 8 + VA-API, tanpa shader/deband, disk dibaca per blok ±10 menit supaya HDD bisa diam, `target-colorspace-hint=no` supaya KWin (EDR) tidak mengambil alih backlight selama video diputar |
| Charger dicolok | `full-performance` | Render di GTX 1050 + NVDEC, ArtCNN C4F16, deband, interpolasi (`display-resample` + `tscale=oversample`) supaya gerakan 24 fps halus di layar 60 Hz, cache lebih besar |

Opsi ada di `script-opts/power-profile.conf`. Profil juga bisa dipanggil manual, termasuk
aliasnya (`baterai`, `bateray`, `full-performa`):

```sh
mpv --profile=battery "video.mkv"
mpv --profile=full-performance "video.mkv"
```

## Shortcut

| Tombol | Fungsi |
|---|---|
| Klik kanan / `Menu` / `Shift+F10` | Context menu bawaan mpv |
| `Shift+Enter` | Buka/tutup playlist manager (`Enter` putar, `Backspace` hapus dari playlist, `←`/`→` pilih, `Esc` tutup) |
| `Del` lalu `y` | Pindahkan file yang sedang diputar ke tempat sampah |
| `c` | Tampilkan/sembunyikan daftar chapter |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+3` | Ganti shader ke NVScaler / FSR / ArtCNN C4F16 |
| `Ctrl+0` | Matikan semua shader |

Playlist dibuat otomatis dari folder file yang dibuka lewat opsi bawaan
`autocreate-playlist=same`: hanya file sejenis yang masuk (saat membuka video, gambar dan
audio di folder yang sama tidak ikut), dengan urutan natural. Dengan `prefetch-playlist=yes`, file
berikutnya sudah dibuka sebelum file sekarang selesai, jadi pindah episode lebih cepat.

## Script

| Script | Sumber | Fungsi |
|---|---|---|
| `change-OSD-media-title.lua` | lokal, terinspirasi dari [nmoorthy524](https://github.com/nmoorthy524/mpv-Change-OSD-Media-Title) | Judul berisi posisi playlist, persen, chapter, dan frame drop |
| `delete_current_file.lua` | [stax76](https://github.com/stax76/mpv-scripts/blob/main/delete_current_file.lua), dipatch | Pindahkan file ke tempat sampah (Linux: Lua murni, tanpa `trash-cli`; Windows: Recycle Bin lewat LuaJIT FFI) |
| `pause-when-minimize.lua` | [mpv TOOLS](https://github.com/mpv-player/mpv/blob/master/TOOLS/lua/pause-when-minimize.lua) | Pause saat jendela di-minimize |
| `playlistmanager.lua` | [jonniek](https://github.com/jonniek/mpv-playlistmanager), dipatch | Playlist manager |
| `power-profile.lua` | lokal | Profil daya otomatis |
| `show_chapters.lua` | [oltodosel](https://gh.ali360.cloudns.ch/oltodosel/mpv-scripts), dipatch | Daftar chapter di pojok kiri bawah |
| `sub-osc-margin.lua` | lokal | Menaikkan subtitle (termasuk ASS) di atas bar OSC selama bar tampil |
| `sub-size-normalize.lua` | lokal | Menjaga dialog ASS selalu seukuran `sub-font-size`; style catatan/papan tetap proporsional |
| `thumbfast.lua` | [po5](https://github.com/po5/thumbfast), dipatch | Thumbnail saat hover seekbar, lewat OSC Preview API |

Pengaturan script dan fitur bawaan ada di `script-opts/`: `osc.conf` (OSC bawaan, layout
bottombar), `context_menu.conf` (ukuran font menu klik kanan), `playlistmanager.conf`,
`power-profile.conf`, dan `thumbfast.conf`.

### Patch lokal di script pihak ketiga

Kalau script di bawah di-update dari sumbernya, pasang ulang patch berikut:

- `playlistmanager.lua`: perhitungan otomatis `showamount` memakai 1,1× tinggi baris, supaya
  item terakhir tidak terpotong (simbol `○●▷` memakai font cadangan yang lebih tinggi).
- `thumbfast.lua`: thumbfast upstream (sampai commit `3b02f84`) belum mendukung OSC Preview API,
  jadi blok `mp.observe_property("user-data/osc/draw-preview", ...)` di akhir script adalah
  tambahan lokal. Tanpa blok itu, thumbnail tidak muncul di OSC bawaan. Blok itu juga
  memosisikan thumbnail dengan sisi bawah di kotak preview OSC, supaya tidak menutupi bar.
  Saat update, terapkan perubahan upstream ke file ini, jangan menimpanya.
- `show_chapters.lua`: memakai `mp.create_osd_overlay` sebagai pengganti `mp.set_osd_ass`, dan
  mengenali path Windows (huruf drive, UNC, `\`) di judul chapter dan `AUTOSTART_IN_PATHS`.
- `delete_current_file.lua`: di Linux, file dipindah ke tempat sampah FreeDesktop dengan Lua murni
  (tempat sampah home untuk file di filesystem yang sama, `<drive>/.Trash-<uid>` untuk drive
  lain), jadi tidak butuh `trash-cli`. Di Windows, file dipindah ke Recycle Bin lewat
  `SHFileOperationW` (LuaJIT FFI) tanpa PowerShell; file yang tidak muat di Recycle Bin meminta
  konfirmasi sebelum dihapus permanen. Di kedua OS, file hanya dihapus dari playlist kalau
  pemindahan berhasil. Pesan diterima lewat `mp.register_script_message`.

## Shader

| Shader | Dipakai |
|---|---|
| [ArtCNN C4F32 DS](https://github.com/Artoriuz/ArtCNN) | Default `mpv.conf.height` (denoise + sharpen) |
| [ArtCNN C4F16](https://github.com/Artoriuz/ArtCNN) | Default `mpv.conf.low.linux`, `Ctrl+3` |
| [FSR](https://gist.github.com/agyild/82219c545228d70c5604f865ce0b0ce5) (AMD FidelityFX Super Resolution 1.0.2) | `Ctrl+2` |
| [NVScaler](https://gist.github.com/agyild/7e8951915b2bf24526a9343d951db214) (NVIDIA Image Scaling 1.0.2) | `Ctrl+1` |
| ArtCNN C4F32, NVSharpen | Tersedia, tidak dipakai default |

Shader ArtCNN hanya aktif kalau output ≥ 1,3× resolusi sumber, jadi video yang sudah setinggi
layar tidak ikut di-upscale.

## Subtitle dan font

Semua style subtitle memakai **Gandhi Sans** tebal dari `fonts/` dengan
`sub-ass-override=scale`, jadi ukuran dan warna style asli (catatan, papan) tetap dipertahankan.
Folder `fonts/` juga berisi Lexend, yang saat ini tidak dipakai config.

## Lisensi

`LICENSE` (Unlicense) hanya berlaku untuk file buatan repo ini: preset `mpv.conf.*`,
`input.conf`, `script-opts/`, serta `change-OSD-media-title.lua`, `power-profile.lua`,
`sub-osc-margin.lua`, dan `sub-size-normalize.lua`. File pihak ketiga tetap memakai lisensi
aslinya. Repo ini hanya menyimpan file-file itu berdampingan (tidak menggabungkan kodenya), jadi
lisensi permisif dan copyleft di bawah bisa dipakai bersama.

### Script

| Script | Lisensi | Teks lisensi |
|---|---|---|
| `delete_current_file.lua` | GPL-2.0 (stax76), dimodifikasi | [`licenses/GPL-2.0.txt`](licenses/GPL-2.0.txt) |
| `pause-when-minimize.lua` | Lisensi mpv: GPLv2+ untuk mpv secara keseluruhan (file ini tanpa header lisensi) | [`licenses/GPL-2.0.txt`](licenses/GPL-2.0.txt) |
| `show_chapters.lua` | MIT, © 2018 oltodosel, dimodifikasi | [`licenses/show_chapters-MIT.txt`](licenses/show_chapters-MIT.txt) |
| `thumbfast.lua` | MPL-2.0 (po5), dimodifikasi | [`licenses/MPL-2.0.txt`](licenses/MPL-2.0.txt) (pemberitahuan MPL juga ada di header script) |
| `playlistmanager.lua` | Unlicense (jonniek) | Tidak wajib disertakan |

Teks lisensi script disimpan di `licenses/`, bukan di `scripts/`, karena mpv mencoba memuat setiap
file di `scripts/` sebagai script.

### Shader

| Shader | Lisensi | Teks lisensi |
|---|---|---|
| `ArtCNN_C4F16.glsl`, `ArtCNN_C4F32.glsl`, `ArtCNN_C4F32_DS.glsl` | MIT, © 2024 Joao Chrisostomo, Kacper Michajłow | Di header file |
| `FSR.glsl` | MIT, © 2021 Advanced Micro Devices (port mpv oleh agyild) | Di header file |
| `NVScaler.glsl`, `NVSharpen.glsl` | MIT, © 2022 NVIDIA Corporation | Di header file |

### Font

| Font | Pembuat | Lisensi |
|---|---|---|
| Gandhi Sans | Librerías Gandhi S.A. de C.V. (desain: Cristóbal Henestrosa & Raúl Plancarte) | [`licenses/GandhiSans-LICENSE.txt`](licenses/GandhiSans-LICENSE.txt): gratis dipakai dan didistribusikan, tetapi tidak boleh dimodifikasi atau dijual |
| [Lexend](https://github.com/googlefonts/lexend) | The Lexend Project Authors (Bonnie Shaver-Troup, Thomas Jockin) | [SIL Open Font License 1.1](licenses/Lexend-OFL.txt) |

Teks lisensi font juga disimpan di `licenses/`, bukan di `fonts/`: libass mencoba memuat setiap file
di `fonts/` sebagai font dan mencatat error untuk file yang bukan font.

## Lihat juga

- [uosc](https://github.com/tomasklaen/uosc): alternatif UI yang lebih lengkap. Tidak dipakai
  config ini.
