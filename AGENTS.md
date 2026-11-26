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

---

## 🔗 Update Arsitektur Ekosistem (Phase 1–3)
- **Canonical Installer**: Repository ini adalah sumber tunggal konfigurasi installer (duplikat `SmartHub/installer` telah dihapus dan tema Keycloak dikonsolidasikan di sini).
- **Docker Socket Proxy**: `smartprofile-api` mengakses Docker Engine melalui `tecnativa/docker-socket-proxy:0.3` pada jaringan internal `docker_proxy_net` (tidak lagi mount `/var/run/docker.sock` langsung).
- **Hybrid SSO**: Cluster A memakai Keycloak OIDC (`smartprofile-web`, `smartassessment-web`, `smarttrinity-web`); Cluster B (`SmartExam ↔ SmartChat`) memakai 60s HS256 single-use `jti` token + delegated verify.
- **Webhook & Validasi**: Seluruh webhook menggunakan env kanonikal `SMARTSCHOOL_WEBHOOK_SECRET` dan konfigurasi Compose/Realm dapat diverifikasi via `installer/scripts/validate-ecosystem.sh`.
