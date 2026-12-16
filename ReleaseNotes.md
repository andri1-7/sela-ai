## Sela v0.2.0 · Pratinjau untuk eksperimen pribadi nonkomersial

Untuk Mac Apple Silicon (M1 atau lebih baru) dengan macOS 14+. Unduh **Sela-macOS.zip** di Assets, ekstrak, lalu pindahkan Sela.app ke Applications. Node.js dan DevKit sudah disertakan. Tanda tangan lokal (ad hoc) belum dinotarisasi Apple. macOS bisa memblokir pembukaan pertama atau meminta izin ulang.

1. Pilih **Pengaturan → Asisten → ChatGPT → Sign in with ChatGPT**. Masuk melalui browser dan izinkan akses paket. Ketersediaan bergantung pada izin OpenAI untuk akun dan aplikasi.
2. Pilih model yang tersedia. Periksa [pemakaian ChatGPT](https://chatgpt.com/settings/usage) dan pastikan kredit berbayar serta pengisian otomatis tidak akan terpakai. Jika tidak dapat memastikan, biarkan AI mati.
3. Konfirmasi di Sela, tutup pengaturan dan aktifkan Asisten AI. Coba pertanyaan tanpa data sensitif. Deteksi pertanyaan lokal opsional menggunakan tanda tanya serta pola bahasa Indonesia dan Inggris.
4. Untuk keluar, pilih **Pengaturan → Asisten → ChatGPT → Keluar**.

Mode ChatGPT tidak membaca API key, memanggil Jev, atau beralih otomatis ke API berbayar. AI berhenti jika permintaan gagal atau terkena batas. DevKit tidak memverifikasi apakah pemakaian berasal dari paket atau kredit ChatGPT. Biaya nol tidak dapat dijamin. Penyedia lain yang dipilih manual dapat mengenakan biaya.

AI mati secara default. Setelah diaktifkan, teks yang diperlukan untuk saran, terjemahan, dan ringkasan dikirim ke layanan pilihan. Minta izin peserta. Sesi ChatGPT dienkripsi dengan kunci di Keychain. Riwayat rapat tetap tersimpan lokal tanpa enkripsi aplikasi.

Build dan pengujian otomatis menggunakan data sintetis. Login akun Pro, penagihan, akses Keychain pengguna, dan audio rapat langsung belum diuji. [Batas lisensi DevKit](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE) berlaku, termasuk larangan penggunaan untuk operasional bisnis, pemberi kerja, atau klien tanpa perjanjian tertulis terpisah.
