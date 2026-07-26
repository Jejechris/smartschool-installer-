# Security & Compliance Policy — smartschool-installer-public

---

## 🔐 Security Standards
1. **Read-Only Deploy Keys Isolation**: Setiap pasangan SSH Deploy Key yang dihasilkan hanya memiliki akses *read-only* ke satu repositori GitHub spesifik tanpa akses *write*.
2. **Offline Credential Storage**: Berkas `install-credentials.txt` berisi kata sandi sensitif awal yang wajib disimpan offline dan dihapus dari server setelah serah terima.
3. **No Prune Safety Policy**: Skrip installer dan updater dilarang menjalankan `docker system prune` atau menghapus kontainer aplikasi di luar proyek `smartschool`.
4. **Environment Secrets Randomization**: Password database PostgreSQL, Keycloak, dan token JWT di-generate menggunakan kunci acak kriptografik 64-karakter.
