# Sela untuk macOS

Sela adalah aplikasi SwiftUI untuk mencatat rapat. Tampilan **Workspace** menempatkan transkrip di kiri, dengan saran jawaban, catatan, tindak lanjut dan ringkasan di kanan. Bahasa antarmuka Indonesia. Versi awal untuk Apple Silicon dengan macOS 14 atau lebih baru.

## Unduh Sela

Unduh [Sela-macOS.zip v0.3.0](https://github.com/andri1-7/sela-ai/releases/tag/v0.3.0), ekstrak, lalu pindahkan Sela.app ke Applications. Mac Apple Silicon, macOS 14+. Aplikasi memakai tanda tangan ad hoc tanpa notarisasi Apple. Node.js sudah termasuk dalam arsip.

**Rilis eksperimen pribadi nonkomersial.** [Lisensi DevKit OpenAI](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE) mengecualikan penggunaan atau pengembangan untuk kepentingan bisnis, pemberi kerja, atau klien tanpa perjanjian tertulis terpisah. Lisensi dan pemberitahuan dependensi disertakan dalam `Contents/Resources/Licenses`.

## Strict Free

Pada pemasangan baru dan pembaruan dari versi sebelumnya, Strict Free aktif dan Asisten AI mati. Pengaturan penyedia lama, kunci dan sesi ChatGPT tetap tersimpan. Sela mengingat pilihan mode yang dikonfirmasi.

DevKit belum dapat memastikan permintaan hanya memakai kuota langganan. Dalam Strict Free, Sela memblokir ChatGPT, termasuk akun Pro, serta Gemini, API OpenAI, dan Jev. Saran, ringkasan, dan terjemahan memakai Ollama lokal. Pengenalan pertanyaan memakai tanda tanya dan pola bahasa Indonesia atau Inggris di Mac. Tanpa Ollama kamu tetap dapat memakai WhisperKit, catatan, riwayat, dan ekspor.

1. Instal [Ollama untuk Mac](https://ollama.com/download/mac) versi terbaru. Tutup aplikasi Ollama bila sedang berjalan. Di Terminal jalankan `OLLAMA_NO_CLOUD=1 ollama serve`. Biarkan proses ini berjalan saat menggunakan AI. Alternatif permanen tersedia di [pengaturan cloud Ollama](https://docs.ollama.com/faq#how-do-i-disable-ollama-cloud-features).
2. Di tab Terminal lain jalankan `ollama pull qwen3:1.7b` sekali. Model ini pilihan awal. Untuk menghemat memori coba `ollama pull qwen3:0.6b`. Ollama dan model diunduh terpisah. Unduhan awal WhisperKit juga membutuhkan internet.
3. Buka **Pengaturan (⌘,) → Asisten → Strict Free → Periksa ulang**, lalu pilih model lokal yang sudah diunduh. Tutup pengaturan dan nyalakan **Asisten AI**. Jika model tidak tersedia, Sela tetap dapat mencatat rapat.
4. Gunakan server Ollama resmi tepercaya di `127.0.0.1:11434`. Sebelum AI menyala dan sebelum setiap permintaan, Sela memeriksa `/api/status` untuk memastikan `cloud.disabled` bernilai benar dan memeriksa model terpasang melalui `/api/tags`. Sela hanya mengirim teks ke `/api/chat` dengan akhiran model `:local`. Server lama yang tidak mendukung pemeriksaan ini, model jarak jauh dan respons tak dikenal diblokir. Aplikasi bergantung pada kejujuran server lokal.

## Mode standar dan ChatGPT

1. Buka **Pengaturan (⌘,) → Asisten**, matikan Strict Free dan konfirmasi kemungkinan biaya. Pilih ChatGPT. Mengganti mode mematikan AI dan membatalkan tugas AI. Data yang sudah dikirim tidak bisa ditarik kembali.
2. Klik **Sign in with ChatGPT**, masuk dengan akun Pro di browser, setujui akses paket, lalu kembali ke Sela. Bila izin belum aktif, pilih **Izinkan akses paket**. OpenAI menentukan kelayakan akun dan aplikasi. Login saja belum menjamin hak memakai model.
3. Pilih model dari daftar akun dan periksa [pemakaian ChatGPT](https://chatgpt.com/settings/usage). Pastikan tidak ada pemakaian kredit berbayar atau isi ulang otomatis. Jika tidak dapat memastikan, biarkan AI mati. Sela tidak bisa memverifikasi sumber kuota atau menjamin biaya nol. Konfirmasi di Sela hanya berlaku di sesi aplikasi ini. Sela tidak membeli kredit.
4. Tutup pengaturan dan nyalakan **Asisten AI**. Coba ketik pertanyaan tanpa informasi pribadi. Deteksi otomatis opsional memakai tanda tanya dan pola awal pertanyaan Indonesia/Inggris di Mac. Deteksi bisa keliru. Pertanyaan terdeteksi dan konteks dikirim ke ChatGPT. Terjemahan dapat memakai kuota per potongan dan ringkasan panjang dapat memerlukan beberapa permintaan.
5. Mode ChatGPT memakai OAuth tanpa kunci API Platform atau panggilan Jev. Tidak ada peralihan otomatis ke penyedia berbayar. Saat gagal atau terbentur batas, AI berhenti. Buka pengaturan dan pilih **Periksa ulang akun dan model** setelah masalah selesai.
6. **Keluar** memutus sesi dan mencoba mencabut akses. Jika gagal, periksa sambungan di ChatGPT. DevKit menyimpan label akun dan registrasi terenkripsi setelah keluar. Sesi di `~/Library/Application Support/Sela/ChatGPT` memakai AES-256-GCM dengan kunci acak dari Keychain. OAuth PKCE memakai callback lokal 127.0.0.1. Sela tidak meminta kata sandi. Saat pengaturan dibuka kembali, akun yang sudah terhubung dapat memuat daftar model tanpa mengirim transkrip.

## Membangun di Mac

Pasang Node.js 24, npm dan Git. Gunakan Xcode 16.4 atau lebih baru dengan toolchain Swift 6.1+. Pastikan Xcode sudah pernah dibuka dan dipilih di **Settings → Locations → Command Line Tools**.

```sh
git clone https://github.com/andri1-7/sela-ai.git
cd sela-ai
swift test
./Scripts/build.sh
open dist/Sela.app
```

Build mengambil [DevKit](https://github.com/openai/sign-in-with-chatgpt-devkit) pada revisi tetap, memakai lockfile npm dan memverifikasi SHA-256 arsip Node.js arm64. Script membuat aplikasi dengan tanda tangan lokal dan arsip ZIP. Belum ada notarization Apple. Gunakan bundle aplikasi untuk izin mikrofon dan Keychain. Saat memperbarui build, macOS mungkin meminta izin ulang. File [index.html](index.html) adalah demo web lama dengan contoh statis.

## Mulai menggunakan Sela

1. Klik judul untuk menamai rapat. Di pengaturan, pilih model WhisperKit multilingual. Mulai dari **Base** di Mac dengan RAM 8 GB. Coba Tiny jika tertinggal atau Small untuk membandingkan akurasi.
2. Pilih **Mikrofon** untuk suara sendiri, **Sistem** untuk suara Mac, atau keduanya. Pengaturan juga bisa membatasi audio sistem ke satu aplikasi yang sedang berjalan. Jika memakai Teams Web atau Google Meet, pilih browser atau seluruh sistem. Filter browser bisa mencakup tab lain. Gunakan headphone untuk mengurangi gema.
3. Setelah peserta setuju, klik **Mulai rapat**. Izinkan Mikrofon dan Perekaman Layar & Audio Sistem bila diminta. Jika macOS meminta membuka ulang aplikasi, tutup dan jalankan kembali Sela. ScreenCaptureKit menerima audio saja. Tidak ada video atau rekaman mentah yang disimpan. Unduhan awal model dan tokenizer memerlukan internet dan dapat memakan waktu.
4. **Otomatis** mendeteksi bahasa per potongan audio. Jeda untuk mengubah bahasa atau sumber, lalu lanjutkan. Dua orang di satu panggilan berbagi label sumber yang sama. Label menunjukkan sumber audio, bukan identitas orang. Klik **Selesai** dan tunggu potongan terakhir diproses sebelum keluar.
5. Impor file audio/video yang didukung AVFoundation lewat ⌘O. Impor membuka rapat baru, membaca trek audio pertama, dan mematikan AI. Tanpa model atau mikrofon, kamu juga bisa menambahkan kutipan manual, menulis catatan, dan membuat tugas.
6. Ikon arsip membuka pencarian riwayat. Unduh transkrip TXT dari atas, atau ekspor seluruh catatan Markdown dengan ⌘E. Rapat baru memakai ⌘N. Untuk melanjutkan rapat lama, buka dari arsip lalu mulai lagi.

## AI opsional dan privasi

- **AI mati secara default.** Tanpa AI, transkripsi tetap di Mac. Teks, tugas dan terjemahan yang sudah dibuat disimpan otomatis di SQLite lokal di `~/Library/Application Support/Sela/meetings.sqlite`. Database tidak dienkripsi oleh aplikasi. Hapus rapat lewat Riwayat. File ekspor terpisah.
- Setelah mematikan Strict Free, pilih Gemini atau OpenAI dan simpan kuncinya lewat ⌘, di Keychain. Model dapat diganti. Untuk penggunaan lokal pilih Ollama dan jalankan model yang sesuai di 127.0.0.1:11434. Biaya, ketersediaan model, dan kebijakan data bergantung pada penyedia.
- Aktifkan AI untuk meminta saran dengan ⌘Return, pertanyaan yang diketik, atau menu per baris. Penyedia menerima pertanyaan, hingga delapan baris terakhir dan referensi sesi bila diisi. Jawaban perlu diperiksa. Sela tidak berbicara atau mengirim pesan ke peserta.
- **Dalam mode standar selain ChatGPT**, deteksi otomatis memakai kunci [Jev](https://docs.typesafe.ai/) terpisah. Saat diaktifkan, teks sistem baru dikirim ke TypeSafe untuk menilai pertanyaan. Ambang awal 0,75. Hanya pertanyaan terdeteksi yang memicu saran otomatis. Jev tetap layanan cloud jika memilih Ollama dalam mode standar.
- Terjemahan opsional memakai penyedia AI untuk baris baru. Menu per baris bisa menerjemahkan teks sebelumnya secara manual. Ringkasan atas permintaan mencakup seluruh transkrip, termasuk teks saat AI mati. Mematikan AI membatalkan pekerjaan AI yang berjalan dan mematikan mode otomatis serta terjemahan baru. Data yang sudah terkirim tidak dapat ditarik kembali.
- Ikuti aturan rapat dan interview. Aplikasi lain, peramban, audio terlindungi, atau kebijakan perangkat dapat membatasi capture. Belum ada pemisahan per tab, identifikasi otomatis setiap pembicara, atau sinkronisasi kalender.

## Pengujian

`./Scripts/bridge.sh` membangun penghubung lokal dan menguji enkripsi, persetujuan serta batas penggunaan dengan akun simulasi. Build aplikasi juga menjalankan tes komunikasi Swift dengan DevKit terbundel tanpa kredensial. Login nyata dan tagihan akun tidak diuji.

`swift test` menguji segmentasi, SQLite, ekspor, data Jev, dan pemisahan penyedia tanpa kunci atau audio sungguhan. Di Linux hanya SelaCore dan tes dibangun, dengan Swift 6.1 dan libsqlite3-dev. SwiftUI, ScreenCaptureKit, dan WhisperKit memerlukan Mac.

Tes Strict Free memeriksa migrasi, pemblokiran status cloud tak dikenal, penolakan model jarak jauh, dan pemeriksaan ulang saat meringkas. GitHub Actions menjalankan `Scripts/ci-ollama.sh` dengan server lokal terpisah dan pertanyaan sintetis. Setelah menyiapkan Ollama sesuai panduan, uji lokal dengan `SELA_TEST_LOCAL_OLLAMA=1 swift test --filter StrictFreeTests.testRealLocalOllama`.

Uji di Mac dengan rapat percobaan. Bandingkan mikrofon saja, audio sistem saja, kedua sumber lewat headphone, dan aplikasi terpilih. Periksa jeda, ganti bahasa, lanjutkan, ekspor, dan buka ulang riwayat. Validasi izin ditolak dan jaringan terputus sebelum mengandalkan aplikasi untuk rapat penting.
