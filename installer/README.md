# SmartSchool On-Prem

## Install Cepat

Jalankan di Ubuntu Server 22.04/24.04 sekolah:

```bash
curl -fsSL https://raw.githubusercontent.com/Jejechris/smartschool-installer-/main/installer/ubuntu-all-in-one.sh | sudo sh
```

Installer mendukung 3 mode deploy untuk 6 repo terintegrasi (`SmartHub`, `SmartAssessment`, `SmartExam`, `SmartChat`, `SmartTrinity`, dan `smartschool-installer-public`):
- **1 Server (`--profile all`)**: seluruh stack di 1 mesin (`--low-resource` tersedia jika RAM < 16 GB).
- **2 Server Split (Rekomendasi SMA 1.000+ Siswa)**:
  - **Server 1 (32 GB RAM — `DEPLOY_PROFILE=cbt-db`)**: `postgres`, `redis`, `keycloak`, `smartexam`, `smartchat`, `minio`, `backup`, `edge` (`compose.split-cbt.yaml`).
  - **Server 2 (16 GB RAM — `DEPLOY_PROFILE=lms-profile`)**: `smarthub (smartprofile)`, `smartassessment`, `smarttrinity`, `docker-socket-proxy`, `edge` (`compose.split-lms.yaml`).

Panduan lengkap langkah demi langkah ke sekolah (dari datang, buka server, setup LAN CA `/lan-setup`, DNS MikroTik, hingga verifikasi 1.000 siswa) tersedia di [docs/SMA-1000-DEPLOYMENT-PLAYBOOK.md](./docs/SMA-1000-DEPLOYMENT-PLAYBOOK.md).

Stack Docker memakai project name `smartschool`, network/volume/container sendiri, dan installer tidak menjalankan `docker system prune` atau menghapus container aplikasi lain.

Jika `SmartProfile` juga private, command `raw.githubusercontent.com` di atas tidak bisa dipakai langsung. Jalankan installer dari file yang sudah kamu ambil setelah login GitHub, misalnya:

```bash
sudo sh ubuntu-all-in-one.sh
```

## Repo Private GitHub

Kalau repo masih private, gunakan SSH URL di `school.env`:

```bash
SMARTPROFILE_REPO=git@github.com:Jejechris/SmartProfile.git
SMARTASSESSMENT_REPO=git@github.com:Jejechris/smartassestment.git
SMARTEXAM_REPO=git@github.com:Jejechris/smartexam.git
```

Installer akan membuat deploy key read-only per repo dan menampilkan public key satu per satu. Di GitHub:

1. Buka repo, misalnya `SmartProfile`.
2. Masuk **Settings** -> **Deploy keys** -> **Add deploy key**.
3. Isi title, misalnya `smartschool-smartprofile-readonly`.
4. Paste public key dari installer.
5. Pastikan **Allow write access** tidak dicentang.
6. Simpan, lalu ulangi untuk `SmartAssessment` dan `SmartExam`.

Deploy key dipakai server untuk `git clone`, `git fetch`, dan `git pull` dari panel update SmartProfile. Key tidak dikirim ke browser dan tidak memberi akses tulis ke repo.

## Env Ringkas

Yang perlu dipahami admin sekolah hanya `installer/school.env`:

```bash
SCHOOL_DOMAIN=school.local
SCHOOL_NAME=SmartSchool Local
SCHOOL_CITY=Kota Sekolah
SCHOOL_LEVEL=SMA
SCHOOL_TENANT_ID=tenant_school_local
SMARTSCHOOL_ADMIN_USERNAME=admin.school
SMARTSCHOOL_ADMIN_EMAIL=admin@school.local
BRANCH=main
SMARTPROFILE_REPO=https://github.com/Jejechris/SmartProfile.git
SMARTASSESSMENT_REPO=https://github.com/Jejechris/smartassestment.git
SMARTEXAM_REPO=https://github.com/Jejechris/smartexam.git
PUBLIC_SCHEME=https
RESEND_API_KEY=
RESOURCE_PROFILE=auto
```

Itu 14 env wajib gabungan untuk installer/operator, bukan 14 env terpisah per aplikasi. File `.env` panjang untuk Docker dan `.env.production` tiap app tetap dibuat otomatis oleh `scripts/render-env.sh`, jadi admin sekolah tidak perlu mengedit semuanya manual.
`SCHOOL_NAME`, `SCHOOL_CITY`, `SCHOOL_LEVEL`, dan `SCHOOL_TENANT_ID` akan dipakai untuk identitas SmartProfile, seed tenant, pilihan sekolah di beranda, dan tampilan Keycloak.
`COMPOSE_PROJECT_NAME=smartschool` dibuat otomatis oleh installer supaya container/network/volume tidak bercampur dengan aplikasi lain di server.

Opsional global untuk AI, observability, dan tuning ujian besar. Isi hanya kalau sekolah memang memakai fiturnya:

```bash
GEMINI_API_KEY=
GROQ_API_KEY=
OPENAI_API_KEY=
ANTHROPIC_API_KEY=
SENTRY_DSN=
BLOB_READ_WRITE_TOKEN=
PRISMA_CONNECTION_LIMIT=20
ATTEMPT_HEARTBEAT_TIMEOUT_MS=120000
EXAM_TARGET_CONCURRENT_STUDENTS=1000
AUTH_LOGIN_RATE_LIMIT_WINDOW_MS=60000
AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW=8
AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW=120
NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED=1
QUESTION_IMAGE_PROXY_ALLOWED_HOSTS=
```

Jika kosong, installer tetap aman: fitur AI/provider terkait tidak dipaksa aktif dan secret tidak diisi asal-asalan. Env opsional ini disebarkan sebagai provider global ke SmartProfile, SmartAssessment, dan SmartExam, jadi nanti kalau salah satu ekosistem butuh AI tidak perlu menambah env per aplikasi lagi.

## Setelah Install

```bash
cat /opt/smartschool/SmartProfile/installer/install-summary.txt
cat /opt/smartschool/SmartProfile/installer/install-credentials.txt
```

Simpan `install-credentials.txt` offline, lalu ganti password admin setelah serah terima.

## Domain Lokal

Cloudflare tidak diperlukan untuk LAN sekolah. Arahkan DNS/router lokal ke IP server:

```text
smartprofile.school.local
smartassessment.school.local
smartexam.school.local
auth.school.local
api.school.local
```

Cloudflare hanya dipakai kalau domain publik internet dibutuhkan.

## Update Aman

```bash
cd /opt/smartschool/SmartProfile/installer
sudo YES=1 TARGET_APP=all ./scripts/update.sh
```

Updater juga tersedia di SmartProfile: masuk sebagai admin, buka **Ekosistem / Control Center**, lalu tab **Update**. Dari panel itu admin bisa cek commit terbaru dan update `SmartProfile`, `SmartAssessment`, `SmartExam`, atau semua ekosistem.

Updater akan fetch GitHub, tampilkan diff, klasifikasi risiko, backup dulu, fast-forward pull, render env, rebuild, migrasi, lalu healthcheck.

Mode cek tanpa mengubah apa pun:

```bash
sudo DRY_RUN=1 TARGET_APP=smartexam ./scripts/update.sh
```

## Operasional

```bash
sudo ./scripts/backup.sh manual
sudo ./scripts/control-center.sh
sudo ./scripts/exam-day.sh enable
sudo ./scripts/exam-day.sh disable
```

Minimum server: 4 core, RAM 8 GB, disk kosong 80 GB. Rekomendasi production ujian besar: 8 core, RAM 16-32 GB, SSD/NVMe, disk kosong 150 GB+.
