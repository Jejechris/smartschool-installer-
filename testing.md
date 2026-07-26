# Testing & Ops Verification — smartschool-installer-public

---

## 🧪 Simulation & Dry Run Verification
- **Simulasi Dry-Run Updater (Tanpa Mengubah Data)**:
  ```bash
  rtk sudo DRY_RUN=1 TARGET_APP=smartexam ./scripts/update.sh
  ```
- **Verifikasi Status Health Stack Docker**:
  ```bash
  rtk docker compose -p smartschool ps
  ```

---

## 📋 Verifikasi Pemasangan Berhasil
1. Periksa berkas ringkasan install:
   `cat /opt/smartschool/SmartProfile/installer/install-summary.txt`
2. Periksa berkas kredensial admin:
   `cat /opt/smartschool/SmartProfile/installer/install-credentials.txt`
