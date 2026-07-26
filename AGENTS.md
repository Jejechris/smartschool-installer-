# Agent Context & Rules — smartschool-installer-public

> **PENTING UNTUK SELURUH AI AGENT**: Sebelum menulis atau mengubah kode apa pun di project ini, baca terlebih dahulu:
> - `prd.md` — Tujuan produk installer, scope, dan fitur yang dilarang (Out of Scope).
> - `architecture.md` — Stack teknis Bash Shell Scripting + Docker Compose + Nginx Edge.
> - `testing.md` — Perintah simulasi update dry-run dan verifikasi kontainer Docker.
> - `security.md` — Isolasi SSH Deploy Keys, proteksi berkas kredensial, dan acakan secret.
> - `bugs.md` — Catatan bug dan histori perbaikan.

---

## 🚨 Aturan Kerja Agent di Project smartschool-installer-public
1. **Patuhi Scope PRD**: JANGAN MENAMBAHKAN dukungan instalasi Windows Server native tanpa Docker yang masuk daftar **Out of Scope** di `prd.md`.
2. **Gunakan RTK**: Selalu jalankan perintah CLI (`git`, `docker`, dll.) menggunakan prefix `rtk` (misal: `rtk git status`).
3. **Proteksi Kontainer Pengguna**: DILARANG menyisipkan perintah `docker system prune -f` atau `docker volume rm` global yang dapat menghapus data kontainer luar milik pengguna.
