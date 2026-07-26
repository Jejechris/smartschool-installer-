# Product Requirements Document (PRD) — smartschool-installer-public

> **Komponen**: Automated Multi-Server Shell & Docker Installer (SmartSchool On-Premise Suite).

---

## 🎯 Tujuan Project
smartschool-installer-public adalah utilitas otomatisasi infrastruktur (DevOps / Installer Shell Script) yang memungkinkan instalasi satu perintah (*one-command installation*) dari seluruh ekosistem **SmartSchool On-Premise Suite** (SmartExam, SmartAssessment, SmartHub, SmartTrinity, SmartChat) pada server Linux Ubuntu lokal di sekolah.

---

## 👥 Target Pengguna
1. **System Administrator / Operator Server Sekolah**: Melakukan instalasi awal, konfigurasi domain LAN, update versi aplikasi, dan manajemen backup.
2. **Tim Deployment SmartSchool**: Melakukan provisioning server on-premise sekolah baru secara otomatis.

---

## 🚀 Fitur Inti (In-Scope)
- **One-Command Installation**: Skrip Bash `ubuntu-all-in-one.sh` untuk audit hardware (CPU, RAM, Disk SSD/HDD), kloning repo via SSH Deploy Keys read-only, dan pembuatan kredensial admin awal.
- **Docker Compose Orchestration**: Pengelolaan kontainer Docker terisolasi dengan nama proyek `smartschool` (PostgreSQL, Redis, Keycloak, Nginx Edge, dan aplikasi ekosistem).
- **Environment Renderer**: Generator berkas `.env.production` otomatis berbasis berkas acuan `installer/school.env`.
- **Zero-Downtime Safe Updater**: Skrip `update.sh` dengan penanganan git fetch, diff review, backup otomatis, dan rollback otomatis jika healthcheck gagal.
- **Exam-Day Tuning Mode**: Skrip `exam-day.sh` untuk melakukan tuning performa server (alokasi memori DB, connection limit) menyambut hari ujian besar.
- **Automated Backup & Restore**: Skrip `backup.sh` untuk pencadangan database PostgreSQL & berkas upload S3/storage.

---

## 🚫 Out of Scope (Eksplisit Dilarang Tanpa Konfirmasi)
- **Instalasi Native Windows Server tanpa Docker**: Installer dirancang khusus untuk lingkungan Ubuntu Linux 22.04/24.04 LTS via Docker Engine.
- **Deployment ke Serverless Vercel**: Seluruh ekosistem installer ditujukan untuk *On-Premise Infrastructure*.

---

## 📌 TODO & Konfirmasi dengan Pemilik Project
- `[TODO: konfirmasi]` Integrasi auto-renewal sertifikat SSL Let's Encrypt untuk server yang terhubung ke internet publik.
- `[TODO: konfirmasi]` Fitur remote monitoring telemetry ke server pusat antarkota (opsional).
