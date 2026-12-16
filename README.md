# Sela untuk macOS

Sela adalah aplikasi SwiftUI untuk mencatat rapat. Tampilan **Workspace** menempatkan transkrip di kiri, dengan saran jawaban, catatan, tindak lanjut dan ringkasan di kanan. Bahasa antarmuka Indonesia. Versi awal untuk Apple Silicon dengan macOS 14 atau lebih baru.

## Unduh Sela

Unduh [Sela-macOS.zip v0.5.2](https://github.com/andri1-7/sela-ai/releases/tag/v0.5.2), ekstrak, lalu pindahkan Sela.app ke Applications. Mac Apple Silicon, macOS 14+. Aplikasi memakai tanda tangan ad hoc tanpa notarisasi Apple. Node.js sudah termasuk dalam arsip.

**Rilis eksperimen pribadi nonkomersial.** [Lisensi DevKit OpenAI](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE) mengecualikan penggunaan atau pengembangan untuk kepentingan bisnis, pemberi kerja, atau klien tanpa perjanjian tertulis terpisah. Lisensi dan pemberitahuan dependensi disertakan dalam `Contents/Resources/Licenses`.

## Sela ON untuk semua aplikasi

Sela dimulai dalam keadaan OFF. Untuk mencatat percakapan tanpa memilih aplikasi, gunakan sakelar **Sela OFF** di bagian atas jendela atau **Nyalakan Sela…** di menu bar. Pastikan peserta memberi izin sebelum menyalakannya. Beri izin Perekaman Layar & Audio Sistem di macOS. Pengunduhan pertama model WhisperKit memerlukan internet. Tunggu **Menunggu percakapan** sebelum memutar audio. Saat **Menyiapkan audio…** tampil, Sela masih memuat model atau menunggu izin. Pilihan sumber rapat manual tetap tersimpan.

- **Menunggu percakapan** berarti Sela sudah menerima audio sistem dari semua aplikasi yang bisa ditangkap macOS. Mikrofon mati secara bawaan di mode ini. Pilih **Sertakan mikrofon saya** bila perlu. Menutup jendela utama tidak menghentikan pemantauan. Periksa indikator **Sela ON** di menu bar.
- **Mencatat** dimulai saat WhisperKit mengenali ucapan. Sela memberi sesi baru judul berdasarkan waktu, menyimpan transkrip di Mac dan memulai penanda waktu dari nol. SoundAnalysis di Mac membantu menyaring musik dan nada peringatan sebelum transkripsi. Bunyi singkat, teks nonverbal dan hasil transkripsi berkeyakinan rendah disaring. Lagu, iklan atau video yang berisi ucapan masih bisa memulai sesi. Audio terlindungi dan percakapan yang pelan atau sangat pendek bisa terlewat.
- **Setelah tiga menit tanpa ucapan** sesi ditutup dan Sela kembali menunggu. Jeda penutup tidak dihitung dalam durasi rapat. Percakapan dari beberapa aplikasi dalam satu rentang waktu masuk ke sesi yang sama. Ucapan yang berlanjut setelah batas hening memulai sesi baru.
- **Ringkas otomatis** aktif secara bawaan. Tanpa AI, Sela memilih hingga lima kutipan berbeda dengan waktu dan sumber, memprioritaskan keputusan, tenggat dan tindakan. Sorotan lokal disimpan terlebih dahulu. Matikan opsi ini untuk menyimpan transkrip saja.
- **Ringkasan AI** perlu persetujuan khusus. Aktifkan Asisten AI sebelum Sela ON dan pilih **Tambahkan ringkasan AI** di dialog. Seluruh transkrip setiap sesi otomatis diproses oleh penyedia AI setelah jeda tiga menit. Jika memakai layanan cloud, teks keluar dari Mac dan kuota atau biaya dapat berlaku. Dalam Strict Free hanya Ollama lokal yang digunakan. Jika AI gagal atau dimatikan, sorotan lokal tetap tersedia. Persetujuan ringkasan AI berakhir jika AI dimatikan atau penyedia diganti. Nyalakan ulang mode Sela ON untuk memberi izin baru.
- Deteksi pertanyaan, terjemahan, dan referensi sesi direset saat mulai memantau. Aktifkan fitur yang diinginkan secara terpisah. Saat jeda memisahkan sesi, konteks jawaban sebelumnya dibersihkan.
- **Matikan Sela** dari menu bar atau jendela utama untuk berhenti. Sela menyelesaikan potongan audio yang masih diproses, menyimpan hasil lokal, lalu menghentikan AI. Permintaan yang sudah terkirim tidak bisa ditarik kembali. Lihat sesi di Riwayat setelah OFF. Jika hanya perlu satu aplikasi, gunakan **Mulai rapat** secara manual.

## OpenRouter

Buka **Pengaturan (⌘,) → Asisten**. Jika Strict Free aktif, matikan untuk mengizinkan layanan cloud. Pilih **OpenRouter** di deretan penyedia, simpan [kunci API OpenRouter](https://openrouter.ai/settings/keys) di Keychain, lalu klik **Uji koneksi**. Uji ini hanya mengirim pesan contoh ke model pilihan dan mengikuti tarifnya. Setelah terhubung, aktifkan **Asisten AI** di jendela utama.

- **Gratis** memakai `openrouter/free` dengan batas tarif nol. OpenRouter memilih model gratis yang tersedia. Jika kuota habis, pilih model lain sendiri atau coba lagi nanti.
- **Hemat** memakai [GPT-OSS 20B](https://openrouter.ai/openai/gpt-oss-20b). Sela membatasi tarif per sejuta token hingga US$0,05 untuk input dan US$0,20 untuk output. Untuk [Qwen3 30B Instruct](https://openrouter.ai/qwen/qwen3-30b-a3b-instruct-2507), batasnya US$0,10 dan US$0,30. Batas ini berlaku per tarif token. Atur batas pengeluaran total di pengaturan kunci OpenRouter.
- Setiap permintaan memakai satu pilihan model, maksimum 1.536 token keluaran dan batas biaya tetap per permintaan US$0. Ketersediaan bergantung pada kuota, harga dan pengaturan privasi OpenRouter. Mengganti model atau kunci mematikan AI. Jika gagal saat meringkas otomatis, sorotan lokal tetap tersedia.
- Deteksi pertanyaan awal berjalan di Mac. Jev bisa dipilih terpisah dan dapat dikenai biaya. OpenRouter dan penyedia model menerima teks sesuai fitur AI yang diaktifkan. Terjemahan memanggil model untuk setiap potongan baru, sedangkan ringkasan rapat panjang dapat memerlukan beberapa panggilan.

## ChatGPT + Jev (mode utama)

**Sela v0.5.2 tidak memerlukan Ollama untuk mode utama.** Pengaturan baru memakai ChatGPT untuk jawaban dan Jev untuk deteksi pertanyaan. Jika versi sebelumnya belum menyimpan pilihan mode secara eksplisit, aplikasi beralih ke pilihan baru ini. Pilihan Strict Free yang tersimpan tetap berlaku. Asisten AI dan deteksi otomatis selalu mati saat aplikasi dibuka.

1. Buka **Pengaturan (⌘,) → Asisten**. Jika Strict Free aktif, matikan dan konfirmasi kemungkinan biaya. Pilih **Penyedia jawaban → ChatGPT**.
2. Klik **Sign in with ChatGPT**, masuk dengan akun Pro di browser, setujui akses paket dan pilih model. Bila perlu, klik **Izinkan akses paket**. OpenAI menentukan kelayakan akun dan aplikasi. Login saja belum menjamin hak memakai model.
3. Periksa [pemakaian ChatGPT](https://chatgpt.com/settings/usage) dan konfirmasi di Sela setelah memastikan kredit berbayar dan isi ulang otomatis tidak akan terpakai. Sela tidak bisa memverifikasi sumber kuota atau menjamin biaya nol. Jika ragu, gunakan Strict Free. Sela tidak membeli kredit dan tidak beralih otomatis ke API berbayar.
4. Untuk deteksi Jev, pilih **Deteksi pertanyaan → Jev · TypeSafe** dan simpan kunci API [TypeSafe](https://docs.typesafe.ai/) di Keychain. Jev memiliki kuota dan potensi biaya tersendiri di luar ChatGPT Pro. Tanpa kunci Jev, kamu bisa memakai **Lokal · di Mac** atau bertanya manual.
5. Tutup pengaturan. Aktifkan **Asisten AI** lalu, jika diinginkan, **Deteksi otomatis · Jev**. Izinkan pengiriman teks hanya setelah mendapat persetujuan peserta. Aktifkan sumber **Sistem** untuk menangkap suara lawan bicara. Sela menampilkan saran di panel, tanpa berbicara atau mengirim pesan ke peserta.
6. Matikan deteksi kapan saja untuk menghentikan panggilan Jev. Jika Jev gagal, hanya deteksi otomatis yang berhenti. Jika permintaan ChatGPT gagal atau terkena batas, AI berhenti. Pilih **Periksa ulang akun dan model** setelah masalah selesai.

Jev menerima teks dari potongan audio sistem baru saat deteksi aktif, maksimal 1.500 karakter terakhir per potongan. Jev tidak menerima audio mentah, referensi sesi, atau potongan mikrofon. Saat nilai pertanyaan minimal 0,75, Sela meminta saran dari ChatGPT dengan pertanyaan, hingga delapan potongan percakapan sejak deteksi aktif (termasuk mikrofon), dan referensi sesi. Deteksi lokal memakai pola bahasa Indonesia dan Inggris serta tanda tanya. Jika penyedia jawabannya ChatGPT, pertanyaan terdeteksi tetap diproses oleh ChatGPT. Mengganti pendeteksi mematikan deteksi otomatis.

**Keluar** memutus sesi ChatGPT dan mencoba mencabut akses. Jika gagal, periksa sambungan di ChatGPT. DevKit menyimpan label akun dan registrasi terenkripsi setelah keluar. Sesi di `~/Library/Application Support/Sela/ChatGPT` memakai AES-256-GCM dengan kunci acak dari Keychain. OAuth PKCE memakai callback lokal 127.0.0.1. Sela tidak meminta kata sandi. Saat pengaturan dibuka, akun yang sudah terhubung dapat memuat daftar model tanpa mengirim transkrip.

## Strict Free (opsional)

Aktifkan **Pengaturan → Asisten → Strict Free** untuk membatasi AI ke Mac. Mengganti mode mematikan AI dan membatalkan pekerjaan yang sedang berjalan. Data yang sudah dikirim tidak dapat ditarik kembali. Sela menyimpan pilihan mode, kunci, dan sesi ChatGPT.

DevKit belum dapat memastikan permintaan hanya memakai kuota langganan. Dalam Strict Free, Sela memblokir ChatGPT, termasuk akun Pro, serta OpenRouter, Gemini, API OpenAI, dan Jev. Saran, ringkasan, dan terjemahan memakai Ollama lokal. Pengenalan pertanyaan memakai tanda tanya dan pola bahasa Indonesia atau Inggris di Mac. Tanpa Ollama kamu tetap dapat memakai WhisperKit, catatan, riwayat, dan ekspor.

1. Instal [Ollama untuk Mac](https://ollama.com/download/mac) versi terbaru. Tutup aplikasi Ollama bila sedang berjalan. Di Terminal jalankan `OLLAMA_NO_CLOUD=1 ollama serve`. Biarkan proses ini berjalan saat menggunakan AI. Alternatif permanen tersedia di [pengaturan cloud Ollama](https://docs.ollama.com/faq#how-do-i-disable-ollama-cloud-features).
2. Di tab Terminal lain jalankan `ollama pull qwen3:1.7b` sekali. Model ini pilihan awal. Untuk menghemat memori coba `ollama pull qwen3:0.6b`. Ollama dan model diunduh terpisah. Unduhan awal WhisperKit juga membutuhkan internet.
3. Buka **Pengaturan (⌘,) → Asisten → Strict Free → Periksa ulang**, lalu pilih model lokal yang sudah diunduh. Tutup pengaturan dan nyalakan **Asisten AI**. Jika model tidak tersedia, Sela tetap dapat mencatat rapat.
4. Gunakan server Ollama resmi tepercaya di `127.0.0.1:11434`. Sebelum AI menyala dan sebelum setiap permintaan, Sela memeriksa `/api/status` untuk memastikan `cloud.disabled` bernilai benar dan memeriksa model terpasang melalui `/api/tags`. Sela hanya mengirim teks ke `/api/chat` dengan akhiran model `:local`. Server lama yang tidak mendukung pemeriksaan ini, model jarak jauh dan respons tak dikenal diblokir. Aplikasi bergantung pada kejujuran server lokal.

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

## Rapat manual dan impor

1. Klik judul untuk menamai rapat. Di pengaturan, pilih model WhisperKit multilingual. Mulai dari **Base** di Mac dengan RAM 8 GB. Coba Tiny jika tertinggal atau Small untuk membandingkan akurasi.
2. Pilih **Mikrofon** untuk suara sendiri, **Sistem** untuk suara Mac, atau keduanya. Pengaturan juga bisa membatasi audio sistem ke satu aplikasi yang sedang berjalan. Jika memakai Teams Web atau Google Meet, pilih browser atau seluruh sistem. Filter browser bisa mencakup tab lain. Gunakan headphone untuk mengurangi gema.
3. Setelah peserta setuju, klik **Mulai rapat**. Izinkan Mikrofon dan Perekaman Layar & Audio Sistem bila diminta. Jika macOS meminta membuka ulang aplikasi, tutup dan jalankan kembali Sela. ScreenCaptureKit menerima audio saja. Tidak ada video atau rekaman mentah yang disimpan. Unduhan awal model dan tokenizer memerlukan internet dan dapat memakan waktu.
4. **Otomatis** mendeteksi bahasa per potongan audio. Jeda untuk mengubah bahasa atau sumber, lalu lanjutkan. Dua orang di satu panggilan berbagi label sumber yang sama. Label menunjukkan sumber audio, bukan identitas orang. Klik **Selesai** dan tunggu potongan terakhir diproses sebelum keluar.
5. Impor file audio/video yang didukung AVFoundation lewat ⌘O. Impor membuka rapat baru, membaca trek audio pertama, dan mematikan AI. Tanpa model atau mikrofon, kamu juga bisa menambahkan kutipan manual, menulis catatan, dan membuat tugas.
6. Ikon arsip membuka pencarian riwayat. Unduh transkrip TXT dari atas, atau ekspor seluruh catatan Markdown dengan ⌘E. Rapat baru memakai ⌘N. Untuk melanjutkan rapat lama, buka dari arsip lalu mulai lagi.

## AI opsional dan privasi

- **AI mati secara default.** Tanpa AI, transkripsi tetap di Mac. Teks, tugas dan terjemahan yang sudah dibuat disimpan otomatis di SQLite lokal di `~/Library/Application Support/Sela/meetings.sqlite`. Database tidak dienkripsi oleh aplikasi. Hapus rapat lewat Riwayat. File ekspor terpisah.
- Untuk memakai API berbayar secara terpisah, pilih Gemini atau OpenAI dan simpan kuncinya lewat ⌘, di Keychain. Model dapat diganti. Untuk penggunaan lokal pilih Ollama dan jalankan model yang sesuai di 127.0.0.1:11434. Biaya, ketersediaan model, dan kebijakan data bergantung pada penyedia.
- Aktifkan AI untuk meminta saran dengan ⌘Return, pertanyaan yang diketik, atau menu per baris. Penyedia menerima pertanyaan, hingga delapan baris terakhir dan referensi sesi bila diisi. Jawaban perlu diperiksa. Sela tidak berbicara atau mengirim pesan ke peserta.
- **Di luar Strict Free**, Jev tetap layanan cloud, termasuk saat memilih Ollama untuk jawaban.
- Terjemahan opsional memakai penyedia AI untuk baris baru. Menu per baris bisa menerjemahkan teks sebelumnya secara manual. Ringkasan atas permintaan mencakup seluruh transkrip, termasuk teks saat AI mati. Mematikan AI membatalkan pekerjaan AI yang berjalan dan mematikan mode otomatis serta terjemahan baru. Data yang sudah terkirim tidak dapat ditarik kembali.
- Ikuti aturan rapat dan interview. Aplikasi lain, peramban, audio terlindungi, atau kebijakan perangkat dapat membatasi capture. Belum ada pemisahan per tab, identifikasi otomatis setiap pembicara, atau sinkronisasi kalender.

## Pengujian

Build macOS menguji WhisperKit Base dengan rekaman contoh berbahasa Inggris dari WhisperKit, termasuk pemisahan kalimat dan klip sepanjang satu detik. Tes pemantauan mencakup batas 180 detik, sumber tumpang tindih, penyaringan teks nonverbal, ringkasan lokal, dan penolakan hasil AI yang sudah tidak sesuai. Tes macOS memakai baris sintetis dan SQLite dalam memori untuk menjalankan pergantian sesi, penghentian, dan pencabutan persetujuan tanpa membuka mikrofon.


`./Scripts/bridge.sh` membangun penghubung lokal dan menguji enkripsi, persetujuan serta batas penggunaan dengan akun simulasi. Build aplikasi juga menjalankan tes komunikasi Swift dengan DevKit terbundel tanpa kredensial. Tes simulasi tambahan memeriksa alur Jev → ChatGPT, penolakan tanpa kunci, dan hasil deteksi yang tiba di luar urutan. Login nyata dan tagihan akun tidak diuji.

`swift test` menguji segmentasi, SQLite, ekspor, data Jev, dan pemisahan penyedia tanpa kunci atau audio sungguhan. Di Linux hanya SelaCore dan tes dibangun, dengan Swift 6.1 dan libsqlite3-dev. SwiftUI, ScreenCaptureKit, dan WhisperKit memerlukan Mac.

Tes Strict Free memeriksa migrasi, pemblokiran status cloud tak dikenal, penolakan model jarak jauh, dan pemeriksaan ulang saat meringkas. GitHub Actions menjalankan `Scripts/ci-ollama.sh` dengan server lokal terpisah dan pertanyaan sintetis. Setelah menyiapkan Ollama sesuai panduan, uji lokal dengan `SELA_TEST_LOCAL_OLLAMA=1 swift test --filter StrictFreeTests.testRealLocalOllama`.

Uji di Mac dengan rapat percobaan. Bandingkan mikrofon saja, audio sistem saja, kedua sumber lewat headphone, dan aplikasi terpilih. Periksa jeda, ganti bahasa, lanjutkan, ekspor, dan buka ulang riwayat. Validasi izin ditolak dan jaringan terputus sebelum mengandalkan aplikasi untuk rapat penting.
