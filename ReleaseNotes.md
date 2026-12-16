## ChatGPT + Jev untuk Mac Apple Silicon

Unduh **Sela-macOS.zip** dari Assets, ekstrak, lalu pindahkan Sela.app ke Applications. Untuk macOS 14 atau lebih baru. Versi pratinjau ini memakai tanda tangan lokal dan belum dinotarisasi Apple.

**ChatGPT + Jev menjadi mode utama.** Ollama tidak diperlukan untuk mode ini. Sela mempertahankan pilihan Strict Free yang diaktifkan secara eksplisit di v0.3.0. Jika kamu sebelumnya hanya memakai pengaturan bawaan, periksa mode setelah memperbarui. Asisten AI dan deteksi otomatis selalu mati saat aplikasi dibuka.

1. Buka **Pengaturan → Asisten**. Pastikan Strict Free mati, pilih ChatGPT, lalu **Sign in with ChatGPT**. Masuk dengan akun Pro di browser, beri izin berbagi paket dan pilih model yang tersedia. Periksa [pemakaian dan kredit ChatGPT](https://chatgpt.com/settings/usage) sebelum memberi konfirmasi di Sela.
2. Pilih **Deteksi pertanyaan → Jev · TypeSafe** dan simpan kunci API Jev di Keychain. Kunci ini hanya diperlukan untuk deteksi Jev. Kamu juga bisa memilih deteksi lokal atau bertanya manual.
3. Aktifkan **Asisten AI**. Nyalakan **Deteksi otomatis · Jev** secara terpisah setelah mendapat izin peserta. Pilih audio Sistem untuk menangkap suara lawan bicara.

Jev menilai teks baru dari audio sistem. Pertanyaan yang terdeteksi memicu saran ChatGPT dengan konteks percakapan dan referensi sesi. Kegagalan Jev menghentikan deteksi otomatis. Tanya manual tetap tersedia. Sela tidak mengirim jawaban ke peserta.

**Biaya dan privasi.** Jev memakai layanan TypeSafe yang dapat dikenai biaya terpisah. Login ChatGPT tidak memerlukan kunci API OpenAI. Dukungan akun dan aplikasi bergantung pada OpenAI. Sela tidak dapat memastikan penggunaan kuota paket atau kredit ChatGPT. Tidak ada peralihan otomatis ke API berbayar. **Strict Free** tetap tersedia di Pengaturan untuk memblokir AI cloud dan memakai Ollama lokal. Transkripsi lokal tetap berfungsi tanpa layanan AI.

Uji login, deteksi Jev, dan jawaban ChatGPT memakai simulasi. Akun Pro, kunci Jev, penagihan, dan panggilan rapat sungguhan belum diuji. Untuk eksperimen pribadi nonkomersial sesuai [lisensi DevKit](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE).
