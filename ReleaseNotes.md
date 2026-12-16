## Strict Free untuk Mac Apple Silicon

Unduh **Sela-macOS.zip** dari Assets. Ekstrak dan pindahkan Sela.app ke Applications. Memerlukan macOS 14 atau lebih baru. Versi pratinjau ini ditandatangani secara lokal dan belum dinotarisasi Apple.

**Strict Free aktif secara bawaan**, termasuk setelah pembaruan dari v0.2.0. Sakelar Asisten AI tetap mati sampai kamu menyalakannya. DevKit belum bisa memastikan setiap permintaan memakai kuota paket saja, jadi Strict Free memblokir ChatGPT sekalipun ada sesi Pro. Gemini, API OpenAI, Jev, dan model cloud Ollama juga diblokir. Transkripsi dan catatan tetap berfungsi tanpa Ollama.

### Menyiapkan AI lokal

1. Instal [Ollama untuk Mac](https://ollama.com/download/mac). Tutup aplikasi Ollama bila sedang berjalan.
2. Buka Terminal, jalankan `OLLAMA_NO_CLOUD=1 ollama serve` dan biarkan berjalan. Di tab Terminal lain, jalankan `ollama pull qwen3:1.7b` sekali. Ollama dan bobot model diunduh terpisah.
3. Buka **Pengaturan → Asisten → Strict Free**. Klik **Periksa ulang** dan pilih model lokal yang tersedia. Aktifkan Asisten AI di jendela utama.

Sela memeriksa status cloud dan daftar model sebelum setiap permintaan. Jika verifikasi gagal, AI berhenti tanpa mengirim teks ke layanan alternatif. Gunakan server Ollama resmi tepercaya di Mac ini. [Panduan konfigurasi permanen](https://docs.ollama.com/faq#how-do-i-disable-ollama-cloud-features).

Mematikan Strict Free perlu konfirmasi dan mengembalikan mode standar yang dapat memakai layanan berbayar. Perubahan mode mematikan AI dan membatalkan pekerjaan yang masih berjalan. Teks yang sudah terkirim tidak dapat ditarik kembali.

Rilis eksperimen pribadi nonkomersial sesuai [lisensi DevKit](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE). Minta izin peserta sebelum melakukan transkripsi. Audio rapat langsung dan akun ChatGPT Pro asli belum diuji.
