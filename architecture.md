# Architecture Specification — smartschool-installer-public

---

## 🛠️ Technical Stack
- **Automation Engine**: POSIX Bash Shell Scripts (`ubuntu-all-in-one.sh`).
- **Container Orchestration**: Docker Engine & Docker Compose (`installer/compose.yaml`).
- **Web & Reverse Proxy Edge**: Nginx (handling HTTP/HTTPS termination, WebSocket upgrades, & domain routing).
- **Database Engine**: PostgreSQL 16 (shared / dedicated multi-database instance).
- **SSO Identity Provider**: Keycloak Server.
- **Repository Management**: SSH Deploy Keys (Read-only access per GitHub repo).

---

## 📂 Struktur Folder
```
smartschool-installer-public/
├── ubuntu-all-in-one.sh       # Main Automated Shell Installer Script
├── README.md                  # Panduan pengoperasian admin sekolah
├── installer/
│   ├── compose.yaml           # Master Docker Compose specification
│   ├── school.env             # Variable konfigurasi ringkas admin sekolah
│   ├── nginx/                 # Nginx reverse proxy configuration templates
│   ├── postgres/              # SQL init scripts (DB creation for all ecosystem apps)
│   └── scripts/               # Utility scripts:
│       ├── update.sh          # Safe update pipeline
│       ├── backup.sh          # Database & storage backup script
│       ├── control-center.sh  # Terminal menu management
│       ├── exam-day.sh        # Exam day performance tuning script
│       └── render-env.sh      # Production environment renderer
└── deploy/                    # Deployment templates & certificates
```

---

## 🔄 Alur Instalasi Server (`ubuntu-all-in-one.sh`)
1. **Pre-flight Check**: Verifikasi OS (Ubuntu Linux), arsitektur CPU, kecukupan RAM (min 8GB), dan ruang disk (min 80GB).
2. **SSH Deploy Keys**: Generate pasangan kunci SSH `id_ed25519` per repo private -> Tampilkan ke terminal untuk dimasukkan ke GitHub.
3. **Repo Cloning & Env Render**: Clone 5 repo ekosistem ke `/opt/smartschool/` -> Exec `render-env.sh` untuk membentuk `.env.production`.
4. **Docker Stack Launch**: Jalankan `docker compose -p smartschool up -d` -> Run database migrations & seeders -> Tampilkan rincian kredensial admin awal di `install-credentials.txt`.

---

## ⚖️ Keputusan Teknis Penting
- **Dokumen Desain (design.md) Tidak Dibuat**: `design.md` dilewati secara eksplisit karena project ini murni berupa utilitas script CLI & infrastruktur DevOps tanpa antarmuka visual (UI).
- **Isolated Docker Scope**: Penggunaan `--project-name smartschool` memastikan tidak ada bentrokan dengan kontainer/jaringan aplikasi lain pada server Ubuntu penggunanya.
