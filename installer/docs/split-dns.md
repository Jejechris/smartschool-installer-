# Panduan Implementasi Split-Horizon DNS (MikroTik RouterOS)

> [!NOTE]
> **Definisi:** **Split-Horizon DNS** adalah metode di mana sebuah nama domain (misalnya `app.akshara.biz.id`) dialihkan secara internal di dalam jaringan lokal (LAN) ke alamat IP server lokal (Server A) daripada dilemparkan ke alamat IP publik di internet.

Panduan ini berisi metode konfigurasi, prinsip kerja, dan penyelesaian masalah (*troubleshooting*) Split-Horizon DNS menggunakan router **MikroTik RouterOS** guna mendukung kelancaran ekosistem **SmartSchool CBT Suite (SmartExam)** dengan kapasitas beban puncak **900+ siswa**.

---

## 📐 1. Skema Arsitektur Jaringan (Split-Horizon DNS)

Saat siswa berada di rumah atau luar sekolah, koneksi diarahkan melalui Cloudflare Tunnel ke Server Sekolah. Namun, saat berada di sekolah, DNS MikroTik mengarahkan domain yang sama langsung ke Server Lokal menggunakan kecepatan Gigabit LAN penuh (tanpa membebani bandwidth internet sekolah).

```mermaid
graph TD
    subgraph "Luar Sekolah (Publik WAN)"
        SiswaLuar[Siswa / Wali Murid] -->|DNS Resolve: app.akshara.biz.id| DNS_Publik[DNS Cloudflare 1.1.1.1]
        DNS_Publik -->|IP Publik WAN| CF_Tunnel[Cloudflare Tunnel / IP Publik]
        CF_Tunnel -->|Forward Request| EdgeRouter[MikroTik WAN Gate]
    end

    subgraph "Dalam Sekolah (Lokal LAN)"
        SiswaDalam[Siswa / WebView Capacitor] -->|DNS Resolve: app.akshara.biz.id| MikroTik_DNS[MikroTik DNS Server]
        MikroTik_DNS -->|IP Lokal LAN: 192.168.1.100| ServerLokal[Server SmartExam / Docker Compose]
        SiswaDalam -->|Koneksi Gigabit Lokal| ServerLokal
    end

    EdgeRouter -->|Reverse Proxy / Nginx| ServerLokal
```

### Keunggulan Utama Pendekatan Ini:
1. **Performa Instan (<1ms Latency):** Siswa mengakses ujian melalui jalur lokal tanpa membebani gateway internet.
2. **Kepatuhan Protokol HTTPS (SSL/TLS):** Perangkat Android/iOS tidak akan memicu galat sertifikat karena domain yang diakses tetap sama (`app.akshara.biz.id`). Selama server Nginx lokal memuat sertifikat SSL yang valid, HTTPS berjalan 100% aman.
3. **Resiliensi Internet:** Jika koneksi internet ISP luar mati total, ujian tetap bisa berlangsung 100% lancar menggunakan jaringan Wi-Fi sekolah.

---

## 🛠️ 2. Langkah Konfigurasi MikroTik RouterOS

Pilih salah satu metode berikut untuk melakukan setup Split-Horizon DNS pada router MikroTik sekolah Anda.

### Metode A: Melalui Command-Line (CLI Terminal) - *Sangat Direkomendasikan*

Buka Winbox, klik tombol **New Terminal**, lalu salin dan jalankan perintah berikut secara berurutan:

```routeros
# 1. Aktifkan fitur DNS Server pada MikroTik dan izinkan request dari klien lokal
/ip dns set allow-remote-requests=yes

# 2. Tambahkan domain utama CBT agar dialihkan langsung ke IP lokal server sekolah
# (Ganti "192.168.1.100" dengan alamat IP LAN server SmartSchool Anda)
/ip dns static add name="app.akshara.biz.id" address=192.168.1.100 comment="SmartSchool Suite Local Split DNS"

# 3. Opsional: Tambahkan subdomain SSO / Kontrol Tower jika berada di server yang sama
/ip dns static add name="identity.akshara.biz.id" address=192.168.1.100 comment="SmartProfile Keycloak SSO Split DNS"

# 4. Bersihkan cache DNS MikroTik agar konfigurasi baru langsung aktif secara instan
/ip dns cache flush
```

---

### Metode B: Melalui Antarmuka Winbox GUI

1. Buka Winbox dan masuk ke router MikroTik sekolah.
2. Navigasikan ke menu **IP** $\rightarrow$ **DNS**.
3. Di jendela *DNS Settings*, pastikan opsi **Allow Remote Requests** telah dicentang, lalu klik **Apply**.
4. Klik tombol **Static** di bagian kanan jendela DNS Settings.
5. Di jendela *DNS Static*, klik ikon **"+" (Add)** berwarna biru untuk menambahkan entri baru.
6. Isi kolom konfigurasi sebagai berikut:
   * **Name:** `app.akshara.biz.id`
   * **Address:** `192.168.1.100` *(ganti sesuai IP server Anda)*
   * **Comment:** `CBT Local Intercept`
7. Klik **Apply** lalu **OK**.
8. Bersihkan cache dengan cara mengeklik tombol **Cache** pada jendela *DNS Settings* $\rightarrow$ klik **Flush Cache**.

---

## 🛡️ 3. Pengamanan Jaringan Ujian & Kasus Khusus

Untuk menjamin 900+ siswa benar-benar terhubung ke DNS lokal MikroTik tanpa hambatan, Anda wajib melakukan langkah mitigasi berikut:

### 1. Paksa Klien Menggunakan DNS MikroTik (NAT Redirect)
Beberapa siswa mungkin mengubah konfigurasi DNS di handphone mereka secara manual (misalnya menggunakan DNS Google `8.8.8.8`). Kita harus membelokkan paksa request port 53 (DNS) mereka ke IP router MikroTik secara otomatis.

Jalankan perintah ini di **New Terminal**:
```routeros
/ip firewall nat add action=redirect chain=dstnat comment="Force Local DNS Redirect for Students" dst-port=53 protocol=udp to-ports=53
/ip firewall nat add action=redirect chain=dstnat comment="Force Local DNS Redirect for Students TCP" dst-port=53 protocol=tcp to-ports=53
```

---

### 2. Matikan DNS over HTTPS (DoH) & Secure DNS
Browser modern (Chrome/Edge/Firefox) sering kali mengabaikan DNS sistem operasi dan menggunakan DNS over HTTPS (DoH) dari Cloudflare/Google secara bawaan. Hal ini akan melewati (*bypass*) aturan Split DNS MikroTik.

#### Solusi Tingkat Jaringan (MikroTik):
Jalankan blokir filter DoH pada MikroTik untuk memaksa browser melakukan fallback ke port 53 standar. Salin perintah script pemblokiran domain DoH populer berikut:

```routeros
/ip dns static
add address=127.0.0.1 name=cloudflare-dns.com comment="Block DoH Cloudflare"
add address=127.0.0.1 name=dns.google comment="Block DoH Google"
add address=127.0.0.1 name=dns.quad9.net comment="Block DoH Quad9"
add address=127.0.0.1 name=doh.opendns.com comment="Block DoH OpenDNS"
```

---

## 🧪 4. Verifikasi & Pengujian Hasil Setup

Setelah dikonfigurasi, lakukan pengujian di sisi perangkat komputer/handphone client yang terhubung ke Wi-Fi sekolah:

### A. Pengujian Via Windows Command Prompt (CMD)
Buka CMD di laptop pengawas/siswa yang terhubung Wi-Fi sekolah, lalu ketik:
```cmd
nslookup app.akshara.biz.id
```
* **Hasil Berhasil:** nslookup akan membalas dengan IP Lokal Server Anda, misalnya:
  ```text
  Server:  mikrotik
  Address:  192.168.1.1

  Non-authoritative answer:
  Name:    app.akshara.biz.id
  Address:  192.168.1.100
  ```

### B. Pengujian Ping Kecepatan
Jalankan perintah ping di terminal client:
```bash
ping app.akshara.biz.id
```
* **Hasil Berhasil:** Waktu respons ping harus berada di kisaran **<1ms s/d 3ms** (menandakan koneksi mengalir murni melalui jaringan LAN kabel/Wi-Fi lokal, bukan internet publik).

---

## ⚠️ 5. Troubleshooting & FAQ

> [!WARNING]
> **Masalah: HTTPS Error / Keamanan Tidak Aman (SSL Warning) setelah Split DNS Aktif**
> * **Penyebab:** Nginx reverse proxy di server lokal sekolah belum memuat sertifikat SSL/TLS valid untuk domain `app.akshara.biz.id` tersebut, atau sertifikat SSL lokal sudah kadaluwarsa.
> * **Solusi:** Salin sertifikat SSL Let's Encrypt / Cloudflare yang valid ke dalam direktori `/deploy/nginx/` server lokal Anda dan pastikan konfigurasi Docker Compose/Nginx merujuk ke sertifikat SSL tersebut secara benar.

> [!IMPORTANT]
> **Masalah: Siswa Tetap Mengarah Ke Server Publik Walau DNS Sudah Di-flush**
> * **Penyebab:** Perangkat OS Android/iOS menahan cache DNS (*DNS resolver cache*) dalam waktu lama, atau browser sedang menggunakan fitur DNS Aman (*Secure DNS*).
> * **Solusi:** Nyalakan dan matikan Mode Pesawat (*Airplane Mode*) pada perangkat siswa untuk memaksa OS me-refresh cache DNS mereka, atau nonaktifkan fitur *Secure DNS* pada pengaturan browser Chrome siswa.
