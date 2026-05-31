# 🌐 Panduan Deployment: Cloudflare Tunnel (Bebas Ribet & Super Aman)

Panduan ini menjelaskan cara mempublikasikan ekosistem **SmartSchool** (Server A & Server B) ke internet menggunakan **Cloudflare Tunnel (`cloudflared`)**. 

Metode ini sangat direkomendasikan untuk sekolah karena **tidak memerlukan konfigurasi Port Forwarding di Router/Mikrotik** dan **tidak memerlukan IP Publik Statis** dari ISP (bisa pakai Indihome/Biznet biasa).

---

## 🔒 Mengapa Memilih Cloudflare Tunnel?

*   **Tanpa Port Forwarding**: Router sekolah tetap tertutup rapat dari luar. Peretas tidak akan bisa mendeteksi atau memindai IP publik asli sekolah.
*   **Bypass Double NAT**: Sangat berguna jika ISP sekolah Anda tidak memberikan IP publik langsung (berada di belakang NAT ISP).
*   **Proteksi DDoS & WAF Gratis**: Semua trafik dari murid disaring terlebih dahulu oleh mesin keamanan global Cloudflare sebelum dikirim ke server sekolah.
*   **SSL Otomatis & Terpercaya**: Sertifikat HTTPS (`https://`) diatur sepenuhnya oleh Cloudflare secara gratis dan terpercaya oleh seluruh browser modern.

---

## 🛠️ Langkah-Langkah Pemasangan (Step-by-Step)

### Langkah 1: Persiapan Akun & Domain
1.  Daftarkan domain sekolah Anda di [Cloudflare](https://dash.cloudflare.com/) (misal: `domainsekolah.sch.id`).
2.  Pastikan Name Server domain Anda sudah diarahkan ke Name Server milik Cloudflare.

### Langkah 2: Membuat Tunnel di Dashboard Cloudflare
1.  Masuk ke dashboard Cloudflare Anda.
2.  Buka menu **Zero Trust** di bilah sisi kiri.
3.  Pilih **Networks** -> **Tunnels** -> Klik **Create a Tunnel**.
4.  Pilih **Cloudflared** sebagai konektor -> Klik **Next**.
5.  Berikan nama untuk tunnel Anda (misalnya: `smartschool-tunnel-master`) -> Klik **Save Tunnel**.

### Langkah 3: Menjalankan Konektor Docker di Server Sekolah
Setelah menyimpan tunnel, Cloudflare akan menampilkan beberapa pilihan tab instruksi instalasi (Windows, Mac, Debian, Docker).
1.  Pilih tab **Docker**. Anda akan melihat satu baris perintah Docker run yang memiliki Token unik Anda, contohnya:
    ```bash
    docker run --network host cloudflare/cloudflared:latest tunnel --no-autoupdate run --token eyJ...
    ```
2.  **Jalankan perintah tersebut di terminal Server sekolah Anda** (Server A dan Server B masing-masing memiliki tunnel konektor sendiri).
3.  Kembali ke browser Anda, pastikan status tunnel di dashboard Cloudflare berubah menjadi **ACTIVE** berwarna hijau $\rightarrow$ Klik **Next**.

---

## 🔄 Langkah 4: Mapping Subdomain (Routing Host)

Di dalam dashboard Cloudflare Tunnel yang telah aktif, buka tab **Public Hostname** untuk mengarahkan subdomain Anda secara instan ke Nginx Edge Proxy lokal kontainer:

### A. Routing untuk Server A (CBT & Database Server - 32GB RAM)
Buat dua hostname baru di tunnel Server A:

1.  **SmartExam (CBT)**:
    *   **Subdomain**: `smartexam`
    *   **Domain**: `domainsekolah.sch.id`
    *   **Type**: `HTTP`
    *   **URL**: `localhost:80` (Akan diteruskan ke Nginx Edge Proxy di Server A)
2.  **Auth Portal (Keycloak)**:
    *   **Subdomain**: `auth`
    *   **Domain**: `domainsekolah.sch.id`
    *   **Type**: `HTTP`
    *   **URL**: `localhost:80` (Akan diteruskan ke Nginx Edge Proxy di Server A)

### B. Routing untuk Server B (LMS & Profile Server - 16GB RAM)
Buat dua hostname baru di tunnel Server B:

1.  **SmartProfile (Dashboard Utama)**:
    *   **Subdomain**: `smartprofile`
    *   **Domain**: `domainsekolah.sch.id`
    *   **Type**: `HTTP`
    *   **URL**: `localhost:80` (Akan diteruskan ke Nginx Edge Proxy di Server B)
2.  **SmartAssessment (LMS Tugas)**:
    *   **Subdomain**: `smartassessment`
    *   **Domain**: `domainsekolah.sch.id`
    *   **Type**: `HTTP`
    *   **URL**: `localhost:80` (Akan diteruskan ke Nginx Edge Proxy di Server B)

---

## ⚡ Langkah 5: Penyelarasan Konfigurasi Jaringan & SSL

Karena semua sertifikat HTTPS (`https://`) diatur sepenuhnya oleh Cloudflare di tingkat Edge Server, pastikan konfigurasi SSL di Cloudflare Anda diatur ke **Flexible** atau **Full**:
1.  Buka dashboard Cloudflare domain Anda.
2.  Masuk ke menu **SSL/TLS** -> **Overview**.
3.  Ubah mode enkripsi SSL menjadi **Full** (Direkomendasikan, karena Edge Proxy lokal kita juga sudah men-generate self-signed TLS otomatis di port 443).

Selesai! Sekarang seluruh murid, guru, dan orang tua dapat mengakses seluruh aplikasi SmartSchool dari mana saja menggunakan subdomain masing-masing dengan aman dan cepat!
