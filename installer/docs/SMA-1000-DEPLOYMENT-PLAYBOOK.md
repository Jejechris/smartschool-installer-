# Playbook Deployment Lapangan — SMA 1.000+ Siswa (2 Server: 32 GB + 16 GB)

Panduan operasional ringkas dari datang ke ruang server sekolah sampai seluruh 5 ekosistem menyala dan siap dipakai 1.000+ siswa kelas 10–12.

---

## 0. Pembagian Beban 2 Server (Ideal untuk SMA)

| Server | Spesifikasi | Profile Compose | Overlay Config | Layanan yang Berjalan |
| --- | --- | --- | --- | --- |
| **Server 1 (Berat / CBT + DB)** | Ubuntu Server 22.04/24.04 · **32 GB RAM** · NVMe SSD | `cbt-db` | `compose.split-cbt.yaml` + `compose.tls.yaml` | `postgres` (6 DB), `redis`, `keycloak` (SSO Cluster A), `smartexam` (1.000 CBT), `smartchat` (WebSocket + Push), `minio`, `backup` (6 DB AES-256), `edge` |
| **Server 2 (Ringan / Portal + LMS + Absen)** | Ubuntu Server 22.04/24.04 · **16 GB RAM** · SSD | `lms-profile` | `compose.split-lms.yaml` + `compose.tls.yaml` | `smartprofile` (`SmartHub` Control Tower), `smartassessment` (LMS & E-Rapor), `smarttrinity` (Absensi QR/Wajah), `docker-socket-proxy`, `edge` |

**Tentang Antigravity di Server:**
- Di kedua server Ubuntu cukup instal OS **Ubuntu Server minimal (tanpa GUI desktop)** agar RAM 100% dipakai melayani siswa.
- Gunakan laptopmu untuk remote lewat **SSH**, dan jika perlu asisten AI langsung di terminal server, cukup instal **Antigravity CLI (`agy`)** di Linux server (jauh lebih hemat RAM daripada IDE desktop).

---

## 1. Persiapan Sebelum Datang ke Sekolah
- Pastikan IP statis LAN sudah disiapkan bersama admin jaringan sekolah, misalnya:
  - **Server 1 (32 GB)**: `192.168.1.10`
  - **Server 2 (16 GB)**: `192.168.1.11`
- Siapkan USB / akses GitHub (deploy key read-only atau token) jika repo masih private.

---

## 2. Langkah di Server 1 (32 GB — `cbt-db`) — Jalan Pertama!

1. Masuk via terminal/SSH ke Server 1, aktifkan firewall UFW agar port DB/Redis/Internal hanya bisa diakses LAN/Server 2:
   ```bash
   sudo ufw allow 22/tcp
   sudo ufw allow 80/tcp
   sudo ufw allow 443/tcp
   sudo ufw allow from 192.168.1.11 to any port 5432 proto tcp   # Postgres -> Server 2
   sudo ufw allow from 192.168.1.11 to any port 6379 proto tcp   # Redis -> Server 2
   sudo ufw allow from 192.168.1.11 to any port 8080 proto tcp   # Keycloak internal -> Server 2
   sudo ufw allow from 192.168.1.11 to any port 3200 proto tcp   # SmartExam internal -> Server 2
   sudo ufw allow from 192.168.1.11 to any port 4100 proto tcp   # SmartChat internal -> Server 2
   sudo ufw enable
   ```
2. Clone installer & jalankan all-in-one dengan profile `cbt-db`:
   ```bash
   git clone https://github.com/Jejechris/smartschool-installer-.git /opt/smartschool/smartschool-installer-public
   cd /opt/smartschool/smartschool-installer-public/installer
   sudo DEPLOY_PROFILE=cbt-db SERVER_LAN_IP=192.168.1.10 LMS_SERVER_IP=192.168.1.11 sh ubuntu-all-in-one.sh
   ```
3. Pastikan hasil `setup-local-ca.sh` menyertakan SAN kedua server, atau regenerasi sekali dengan kedua IP jika perlu:
   ```bash
   sudo sh scripts/setup-local-ca.sh --lan-ip 192.168.1.10
   ```
4. Catat secret yang di-generate di `/opt/smartschool/smartschool-installer-public/installer/.env` (`POSTGRES_PASSWORD`, `SMARTPROFILE_DB_PASSWORD`, `SMARTASSESSMENT_DB_PASSWORD`, `SMARTTRINITY_DB_PASSWORD`, `SMARTSCHOOL_WEBHOOK_SECRET`, `KEYCLOAK_ADMIN_PASSWORD`, `KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET`, `KEYCLOAK_SMARTTRINITY_CLIENT_SECRET`, `SMARTEXAM_NEXTAUTH_SECRET`, `SMARTEXAM_CRON_SECRET`, `MINIO_ROOT_PASSWORD`) + copy folder `certs/` ke Server 2 via `scp`.

---

## 3. Langkah di Server 2 (16 GB — `lms-profile`)

1. Buka firewall di Server 2:
   ```bash
   sudo ufw allow 22/tcp
   sudo ufw allow 80/tcp
   sudo ufw allow 443/tcp
   sudo ufw allow from 192.168.1.10 to any port 4000 proto tcp   # SmartHub API <- Server 1
   sudo ufw allow from 192.168.1.10 to any port 8081 proto tcp   # SmartAssessment <- Server 1
   sudo ufw allow from 192.168.1.10 to any port 3003 proto tcp   # SmartTrinity <- Server 1
   sudo ufw enable
   ```
2. Clone installer, jalankan `ubuntu-all-in-one.sh` dengan `DEPLOY_PROFILE=lms-profile`, lalu samakan secret dari Server 1 ke `installer/.env` & jalankan ulang `scripts/render-env.sh`:
   ```bash
   git clone https://github.com/Jejechris/smartschool-installer-.git /opt/smartschool/smartschool-installer-public
   cd /opt/smartschool/smartschool-installer-public/installer
   # Salin installer/certs/* dan nilai secret bersama dari Server 1 sebelum / sesudah render:
   sudo DEPLOY_PROFILE=lms-profile SERVER_LAN_IP=192.168.1.11 CBT_SERVER_IP=192.168.1.10 sh ubuntu-all-in-one.sh
   ```
   *(Setelah menyamakan secret dari Server 1 ke `installer/.env`, jalankan ulang `sh scripts/render-env.sh school.env` dan `docker compose -f compose.yaml -f compose.split-lms.yaml -f compose.tls.yaml --profile lms-profile up -d --build`.)*

---

## 4. Pengaturan DNS Lokal (MikroTik / Router Sekolah)

Tambahkan static DNS entry di router/DNS lokal sekolah agar seluruh laptop/HP langsung mengarah ke server yang tepat:

| Hostname | Arahkan ke IP |
| --- | --- |
| `smartexam.school.local`, `auth.school.local`, `smartchat.school.local`, `api-chat.school.local`, `minio.school.local` | **Server 1 (`192.168.1.10`)** |
| `smartprofile.school.local`, `smartassessment.school.local`, `smarttrinity.school.local`, `api.school.local` | **Server 2 (`192.168.1.11`)** |

*(Untuk setup 1 server saja, arahkan semua 9 hostname ke 1 IP memakai hasil `scripts/setup-lan-dns.sh`.)*

---

## 5. Checklist Verifikasi Live di Sekolah (15 Menit)
1. **Onboarding HP Siswa/Guru**: Buka `http://192.168.1.11/lan-setup` (atau `http://192.168.1.10/lan-setup`) dari HP siswa → unduh & pasang Root CA lokal → buka `https://smartprofile.school.local` pastikan gembok HTTPS hijau.
2. **Test Mesh 4 App**: Login admin di `SmartHub` → buka **Control Center** → klik **"Test Ecosystem Mesh (Ping HMAC)"** → pastikan `SmartExam`, `SmartTrinity`, `SmartChat`, dan `SmartAssessment` seluruhnya hijau (`200 pong`).
3. **Import 1.000 Siswa Sekali Saja**: Import CSV kelas 10–12 di `SmartHub` → klik **"Sync Roster 4 App"** → cek siswa langsung muncul di `SmartExam`, `SmartTrinity`, `SmartAssessment`, dan grup `SmartChat`.
4. **Tes Anti-Joki & Digest**: Tandai 1 akun test `alpha` di `SmartTrinity` → coba buka ujian di `SmartExam` → cek badge `⚠️ Alpa Hari Ini` di monitoring pengawas. Lalu klik **"Kirim Digest Wali Kelas & Ortu"** di `SmartHub`.
5. **Backup Test Pertama**: Di Server 1, jalankan `cd /opt/smartschool/smartschool-installer-public/installer && sudo sh scripts/backup.sh initial-sma && sudo sh scripts/restore-drill.sh --dry-run`.
