# Sela untuk macOS

Sela adalah aplikasi SwiftUI untuk mencatat rapat. Tampilan **Workspace** menempatkan transkrip di kiri, dengan saran jawaban, catatan, tindak lanjut dan ringkasan di kanan. Bahasa antarmuka Indonesia. Versi awal untuk Apple Silicon dengan macOS 14 atau lebih baru.

## Menjalankan di Mac

Gunakan Xcode 16.4 atau lebih baru dengan toolchain Swift 6.1+. Pastikan Xcode sudah pernah dibuka dan dipilih di **Settings → Locations → Command Line Tools**.

```sh
git clone https://github.com/andri1-7/sela-ai.git
cd sela-ai
swift test
./Scripts/build.sh
open dist/Sela.app
```

Script membuat aplikasi dengan tanda tangan lokal dan arsip ZIP. Belum ada notarization Apple. Gunakan bundle aplikasi untuk izin mikrofon dan Keychain. Saat memperbarui build, macOS mungkin meminta izin ulang. File [index.html](index.html) adalah demo web lama dengan contoh statis.

## Mulai menggunakan Sela

1. Klik judul untuk menamai rapat. Di pengaturan, pilih model WhisperKit multilingual. Mulai dari **Base** di Mac dengan RAM 8 GB. Coba Tiny jika tertinggal atau Small untuk membandingkan akurasi.
2. Pilih **Mikrofon** untuk suara sendiri, **Sistem** untuk suara Mac, atau keduanya. Pengaturan juga bisa membatasi audio sistem ke satu aplikasi yang sedang berjalan. Jika memakai Teams Web atau Google Meet, pilih browser atau seluruh sistem. Filter browser bisa mencakup tab lain. Gunakan headphone untuk mengurangi gema.
3. Setelah peserta setuju, klik **Mulai rapat**. Izinkan Mikrofon dan Perekaman Layar & Audio Sistem bila diminta. Jika macOS meminta membuka ulang aplikasi, tutup dan jalankan kembali Sela. ScreenCaptureKit menerima audio saja. Tidak ada video atau rekaman mentah yang disimpan. Unduhan awal model dan tokenizer memerlukan internet dan dapat memakan waktu.
4. **Otomatis** mendeteksi bahasa per potongan audio. Jeda untuk mengubah bahasa atau sumber, lalu lanjutkan. Dua orang di satu panggilan berbagi label sumber yang sama. Label menunjukkan sumber audio, bukan identitas orang. Klik **Selesai** dan tunggu potongan terakhir diproses sebelum keluar.
5. Impor file audio/video yang didukung AVFoundation lewat ⌘O. Impor membuka rapat baru, membaca trek audio pertama, dan mematikan AI. Tanpa model atau mikrofon, kamu juga bisa menambahkan kutipan manual, menulis catatan, dan membuat tugas.
6. Ikon arsip membuka pencarian riwayat. Unduh transkrip TXT dari atas, atau ekspor seluruh catatan Markdown dengan ⌘E. Rapat baru memakai ⌘N. Untuk melanjutkan rapat lama, buka dari arsip lalu mulai lagi.

## AI opsional dan privasi

- **AI mati secara default.** Tanpa AI, transkripsi tetap di Mac. Teks, tugas dan terjemahan yang sudah dibuat disimpan otomatis di SQLite lokal di `~/Library/Application Support/Sela/meetings.sqlite`. Database tidak dienkripsi oleh aplikasi. Hapus rapat lewat Riwayat. File ekspor terpisah.
- Pilih Gemini atau OpenAI dan simpan kuncinya lewat ⌘, di Keychain. Model dapat diganti. Untuk penggunaan lokal pilih Ollama dan jalankan model yang sesuai di 127.0.0.1:11434. Biaya, ketersediaan model, dan kebijakan data bergantung pada penyedia.
- Aktifkan AI untuk meminta saran dengan ⌘Return, pertanyaan yang diketik, atau menu per baris. Penyedia menerima pertanyaan, hingga delapan baris terakhir dan referensi sesi bila diisi. Jawaban perlu diperiksa. Sela tidak berbicara atau mengirim pesan ke peserta.
- **Deteksi otomatis** memakai kunci [Jev](https://docs.typesafe.ai/) terpisah. Saat diaktifkan, teks sistem baru dikirim ke TypeSafe untuk menilai pertanyaan. Ambang awal 0,75. Hanya pertanyaan terdeteksi yang memicu saran otomatis. Jev tetap layanan cloud meski memakai Ollama.
- Terjemahan opsional memakai penyedia AI untuk baris baru. Menu per baris bisa menerjemahkan teks sebelumnya secara manual. Ringkasan atas permintaan mencakup seluruh transkrip, termasuk teks saat AI mati. Mematikan AI membatalkan pekerjaan AI yang berjalan dan mematikan mode otomatis serta terjemahan baru. Data yang sudah terkirim tidak dapat ditarik kembali.
- Ikuti aturan rapat dan interview. Aplikasi lain, peramban, audio terlindungi, atau kebijakan perangkat dapat membatasi capture. Belum ada pemisahan per tab, identifikasi otomatis setiap pembicara, atau sinkronisasi kalender.

## Pengujian

`swift test` menguji segmentasi, SQLite, ekspor, data Jev, dan pemisahan penyedia tanpa kunci atau audio sungguhan. Di Linux hanya SelaCore dan tes dibangun, dengan Swift 6.1 dan libsqlite3-dev. SwiftUI, ScreenCaptureKit, dan WhisperKit memerlukan Mac.

Uji di Mac dengan rapat percobaan. Bandingkan mikrofon saja, audio sistem saja, kedua sumber lewat headphone, dan aplikasi terpilih. Periksa jeda, ganti bahasa, lanjutkan, ekspor, dan buka ulang riwayat. Validasi izin ditolak dan jaringan terputus sebelum mengandalkan aplikasi untuk rapat penting.
