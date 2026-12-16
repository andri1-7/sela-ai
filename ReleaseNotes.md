## Perbaikan transkripsi untuk percakapan dan video

Tutup Sela, unduh **Sela-macOS.zip**, ekstrak, lalu pindahkan Sela.app ke Applications. Untuk Mac Apple Silicon dengan macOS 14 atau lebih baru. Aplikasi ditandatangani lokal dan belum dinotarisasi Apple.

- Sela memproses potongan audio pendek yang sebelumnya terlewat, termasuk saat pemutaran berhenti. Kepekaan terhadap suara sistem yang pelan ditingkatkan.
- Untuk percakapan panjang, Sela mencari jeda alami mendekati batas delapan detik. Bunyi singkat di sela percakapan lebih jarang menyebabkan seluruh bagian tersaring.
- Saat macOS mendeteksi ucapan tetapi WhisperKit gagal menghasilkan teks yang lolos penyaringan, Sela mencoba sekali lagi secara lokal untuk potongan panjang. Antrean audio juga menampung lebih banyak potongan saat Mac sibuk.
- Status **Menyiapkan audio…** muncul sebelum perekaman siap. Tunggu **Menunggu percakapan** sebelum memutar video.

Untuk menguji, pilih bahasa video pada panel **Transkrip** sebelum menyalakan Sela. Putar ulang bagian yang sebelumnya terlewat. Suara yang tumpang tindih, musik, dan rekaman yang sangat pelan masih dapat memengaruhi akurasi.

Pengujian dengan model Base pada macOS 26 berhasil mengenali dua kalimat berbahasa Inggris dan kata terakhir yang diuji terpisah. Pada mesin virtual macOS 15, Base menghasilkan teks berulang untuk sampel yang sama. Hasil pada perangkat fisik dapat berbeda.

Untuk eksperimen pribadi nonkomersial sesuai [lisensi DevKit](https://github.com/openai/sign-in-with-chatgpt-devkit/blob/0a36fefeb913055c8c7a1a29b63d82b96b2e841a/LICENSE).
