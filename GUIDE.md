# 🛵 Vespa Catalog — Panduan Deployment 5 Langkah

> **Untuk siapa?** Developer yang baru belajar DevSecOps dan ingin memahami
> bagaimana frontend, backend, database, dan cloud terhubung satu sama lain.

**WOI aceng DHOCLO**
---

## Gambaran Arsitektur

```
[Browser]  ──→  [Nginx / EC2]  ──→  [Node.js / Express]  ──→  [PostgreSQL / RDS]
                index.html           server.js                   tabel: users
                     ↑
               [Gambar Vespa]
               [AWS S3 Bucket]
```

**Alur request login:**
1. User klik "Login" di browser → `fetch POST /login` ke Express
2. Express cari email di RDS → `bcrypt.compare(password, hash)`
3. Jika cocok → response `{ name, email }` kembali ke browser

---

## Langkah 1 — Setup AWS S3 (Penyimpanan Gambar)

S3 adalah tempat kita menyimpan gambar Vespa agar bisa diakses publik via URL.

### 1.1 Buat Bucket

1. Buka [AWS Console → S3](https://s3.console.aws.amazon.com/s3/)
2. Klik **Create bucket**
3. Isi konfigurasi:
   ```
   Bucket name : vespa-catalog-images-[nama-kamu]   ← harus unik global
   Region      : ap-southeast-1 (Singapore)
   ```
4. **Block Public Access** → uncheck `Block all public access`
   > ⚠️ Ini aman untuk gambar publik. Jangan lakukan ini untuk data sensitif!
5. Klik **Create bucket**

### 1.2 Tambah Bucket Policy

Tanpa policy ini, gambar tidak bisa diakses dari browser.

1. Masuk ke bucket → tab **Permissions** → **Bucket policy**
2. Paste JSON berikut (ganti `NAMA-BUCKET-KAMU`):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PublicRead",
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::NAMA-BUCKET-KAMU/*"
    }
  ]
}
```

### 1.3 Upload Gambar

```bash
# Struktur folder di S3:
products/
  ├── primavera.jpg
  ├── sprint.jpg
  ├── gts300.jpg
  ├── lx125.jpg
  ├── 946.jpg
  └── elettrica.jpg
```

Upload via AWS Console (drag & drop) atau CLI:
```bash
aws s3 cp ./images/ s3://NAMA-BUCKET-KAMU/products/ --recursive
```

### 1.4 Update URL di index.html

Ganti semua `BUCKET_NAME` dan `REGION` di `index.html`:
```
Sebelum : https://BUCKET_NAME.s3.REGION.amazonaws.com/products/primavera.jpg
Sesudah : https://vespa-catalog-images-kamu.s3.ap-southeast-1.amazonaws.com/products/primavera.jpg
```

> **DevSecOps Note:** URL S3 itu publik — siapapun bisa akses gambar langsung.
> Untuk data sensitif (dokumen, KTP, dll), gunakan **Pre-signed URL** bukan public bucket.

---

## Langkah 2 — Setup AWS RDS PostgreSQL (Database)

RDS adalah database terkelola — AWS yang handle backup, patch, dan ketersediaannya.

### 2.1 Buat Database

1. Buka [AWS Console → RDS](https://console.aws.amazon.com/rds/)
2. Klik **Create database** → pilih **Standard create**
3. Konfigurasi:

```yaml
Engine               : PostgreSQL
Version              : 15.x (latest stable)
Template             : Free tier

DB instance identifier : vespa-catalog-db
Master username        : postgres
Master password        : [BUAT PASSWORD KUAT — min. 12 karakter]

Instance class         : db.t3.micro  (free tier)
Storage                : 20 GB gp2

Connectivity:
  Public access        : Yes  (untuk development dari laptop)
  VPC Security Group   : Buat baru → nama: vespa-rds-sg

Initial DB name        : vespa_catalog
Backup retention       : 7 days
```

4. Klik **Create database** (tunggu ±5 menit)

### 2.2 Inisialisasi Tabel

Setelah RDS aktif, copy **Endpoint** dari console RDS, lalu jalankan:

```bash
# Dari laptop kamu
psql -h ENDPOINT_RDS -U postgres -d vespa_catalog -f init.sql

# Contoh:
psql -h vespa-catalog-db.abc123.ap-southeast-1.rds.amazonaws.com \
     -U postgres -d vespa_catalog -f init.sql
```

Verifikasi tabel berhasil dibuat:
```sql
\d users       -- Lihat struktur tabel
SELECT * FROM users;  -- Harusnya kosong (belum ada user)
```

> **DevSecOps Note:** Di production, aktifkan **Encryption at rest** dan
> gunakan **IAM Database Authentication** agar tidak perlu simpan password sama sekali.

---

## Langkah 3 — Konfigurasi Security Groups (Firewall AWS)

Security Group adalah firewall virtual yang mengontrol siapa boleh masuk/keluar.

### 3.1 Security Group untuk RDS (`vespa-rds-sg`)

| Tipe | Protokol | Port | Source | Keterangan |
|------|----------|------|--------|------------|
| PostgreSQL | TCP | 5432 | IP Laptop kamu | Akses dari developer |
| PostgreSQL | TCP | 5432 | Security Group EC2 | Akses dari backend |

**Cara set:**
1. EC2 Console → **Security Groups** → pilih `vespa-rds-sg`
2. Tab **Inbound rules** → **Edit inbound rules**
3. Tambah rule sesuai tabel di atas

> ⚠️ **JANGAN** set source `0.0.0.0/0` untuk port 5432!
> Itu artinya database kamu bisa diakses siapapun di internet.

### 3.2 Security Group untuk EC2 (`vespa-app-sg`)

| Tipe | Protokol | Port | Source | Keterangan |
|------|----------|------|--------|------------|
| SSH | TCP | 22 | IP Laptop kamu | Untuk remote server |
| HTTP | TCP | 80 | 0.0.0.0/0 | Web publik |
| Custom TCP | TCP | 3000 | 0.0.0.0/0 | Node.js API |

> **DevSecOps Note:** Port 22 (SSH) hanya buka dari IP kamu sendiri.
> Jika IP kamu dinamis (berubah-ubah), pertimbangkan AWS Systems Manager Session Manager
> sebagai alternatif SSH yang lebih aman (tidak perlu port 22 sama sekali).

### 3.3 Kenapa ini penting?

```
Internet → EC2 (port 80, 3000) ✅ boleh
Internet → RDS (port 5432)     ❌ TIDAK boleh
EC2      → RDS (port 5432)     ✅ boleh (EC2 SG sebagai source)
```

---

## Langkah 4 — Setup GitHub Secrets (Untuk CI/CD)

GitHub Secrets adalah tempat menyimpan kredensial sensitif yang dipakai GitHub Actions.
Tersimpan terenkripsi dan tidak pernah muncul di log.

### 4.1 Secret yang Diperlukan

| Secret Name | Nilai | Cara Mendapatkan |
|-------------|-------|-----------------|
| `EC2_HOST` | IP publik EC2 | EC2 Console → instance → Public IPv4 |
| `EC2_USER` | `ubuntu` | Default untuk AMI Ubuntu |
| `EC2_SSH_KEY` | Isi file `.pem` | Paste seluruh isi file key pair kamu |

### 4.2 Cara Menambah Secret

1. Buka repo GitHub kamu
2. **Settings** → **Secrets and variables** → **Actions**
3. Klik **New repository secret**
4. Isi **Name** dan **Value** → **Add secret**

Untuk `EC2_SSH_KEY`:
```bash
# Tampilkan isi file .pem di terminal
cat my-ec2-key.pem
# Copy SEMUA outputnya termasuk baris -----BEGIN RSA PRIVATE KEY-----
```

### 4.3 Cara Kerja CI/CD Pipeline

```
Developer push ke branch main
        ↓
GitHub Actions aktif (deploy.yml)
        ↓
[Step 1] actions/checkout → ambil kode terbaru
        ↓
[Step 2] appleboy/scp-action → copy file ke EC2 via SCP
        ↓
[Step 3] appleboy/ssh-action → SSH ke EC2, jalankan commands:
          - Install Nginx (jika belum)
          - Copy index.html dan folder assets/ ke /var/www/html/
          - Restart Nginx
          - npm install & pm2 restart backend
```

> **DevSecOps Note:** Prinsip ini disebut **GitOps** — Git sebagai single source of truth.
> Setiap perubahan code otomatis terdeploy. Tidak ada deploy manual yang bisa lupa dicatat.

---

## Langkah 5 — Menjalankan Aplikasi

### 5.1 Setup di EC2 (Manual — Pertama Kali)

```bash
# SSH ke EC2
ssh -i my-ec2-key.pem ubuntu@IP_EC2_KAMU

# Clone repository
git clone https://github.com/USERNAME/vespa-catalog.git
cd vespa-catalog

# Copy dan isi .env
cp .env.example .env
nano .env
# Isi dengan nilai RDS kamu:
#   DB_HOST = endpoint RDS
#   DB_USER = postgres
#   DB_PASSWORD = password yang dibuat di langkah 2

# Install dependencies
npm install

# Jalankan backend (PM2 agar tetap hidup walau terminal ditutup)
npm install -g pm2
pm2 start server.js --name vespa-api
pm2 save
pm2 startup  # Auto-start setelah EC2 reboot
```

### 5.2 Verifikasi

```bash
# Cek backend berjalan
pm2 status
curl http://localhost:3000/health   # Harus return: {"status":"ok"}

# Cek Nginx berjalan
sudo systemctl status nginx
curl http://localhost/              # Harus return HTML halaman Vespa

# Test register dari CLI
curl -X POST http://localhost:3000/register \
  -H "Content-Type: application/json" \
  -d '{"name":"Test User","email":"test@email.com","password":"password123"}'
# Response: {"message":"Akun berhasil dibuat."}

# Test login
curl -X POST http://localhost:3000/login \
  -H "Content-Type: application/json" \
  -d '{"email":"test@email.com","password":"password123"}'
# Response: {"message":"Login berhasil.","name":"Test User","email":"test@email.com"}
```

### 5.3 Setelah Semua Selesai

Buka browser dan akses: `http://IP_EC2_KAMU`

Kamu akan melihat katalog Vespa dengan gambar dari S3, dan bisa mencoba
fitur Login / Daftar yang terhubung ke RDS.

---

## Langkah 6 — Setup Monitoring Stack

Monitoring adalah salah satu pilar utama DevSecOps. Tanpa monitoring, kamu "buta" — tidak tahu apakah server kamu sedang kehabisan RAM, CPU melonjak, atau disk hampir penuh sebelum aplikasi crash.

> **Stack yang dipakai:**
> - **Prometheus v3.11.1** — Mengumpulkan & menyimpan metrics dalam format time series
> - **Node Exporter v1.11.1** — Mengekspos metrics OS/server (CPU, RAM, disk, network)
> - **Grafana v12.x** — Dashboard visualisasi, satu-satunya yang bisa diakses publik

### Arsitektur Monitoring

```
[EC2 Server]
│
├── node_exporter  (127.0.0.1:9100)  ← Ekspos metrics OS server
│         │
│         └──→ scrape setiap 15 detik
│
├── prometheus     (127.0.0.1:9090)  ← Tarik & simpan semua metrics
│         │
│         └──→ query saat Grafana minta data
│
└── grafana        (0.0.0.0:3001)   ← Dashboard — SATU-SATUNYA yang publik
```

**Prinsip keamanan:** Port `9090` (Prometheus) dan `9100` (Node Exporter) hanya
bisa diakses dari dalam server (localhost). Hanya Grafana di port `3001` yang
dibuka ke internet.

---

### Versi Tools

| Tool | Versi | Source |
|------|-------|--------|
| Prometheus | v3.11.1 | [github.com/prometheus/prometheus](https://github.com/prometheus/prometheus/releases) |
| Node Exporter | v1.11.1 | [github.com/prometheus/node_exporter](https://github.com/prometheus/node_exporter/releases) |
| Grafana | v12.x (latest) | [grafana.com/grafana/download](https://grafana.com/grafana/download) |

---

### 6.1 Update Security Group EC2

Sebelum install, tambah rule baru di Security Group EC2 (`vespa-app-sg`):

| Tipe | Protokol | Port | Source | Keterangan |
|------|----------|------|--------|------------|
| Custom TCP | TCP | 3001 | 0.0.0.0/0 | Grafana Dashboard |

> Port `9090` dan `9100` **JANGAN dibuka** ke internet — hanya Grafana yang perlu publik.

---

### 6.2 Buat System Users

Setiap service monitoring dijalankan sebagai user tersendiri (bukan root).
Ini adalah prinsip **Least Privilege** — service hanya punya akses yang benar-benar dibutuhkan.

```bash
# SSH ke EC2 dulu
ssh -i my-ec2-key.pem ubuntu@IP_EC2_KAMU

# Buat dedicated user untuk Prometheus (tanpa home directory, tanpa shell login)
sudo useradd --system --no-create-home --shell /bin/false prometheus

# Buat dedicated user untuk Node Exporter
sudo useradd --system --no-create-home --shell /bin/false node_exporter
```

---

### 6.3 Buat Direktori Data

```bash
# Direktori konfigurasi
sudo mkdir -p /etc/prometheus

# Direktori penyimpanan data time series Prometheus (15 hari retensi)
sudo mkdir -p /var/lib/prometheus/data

# Set ownership ke user prometheus
sudo chown -R prometheus:prometheus /etc/prometheus /var/lib/prometheus
```

---

### 6.4 Install Prometheus

```bash
# Download binary (ganti ARCH jika ARM: linux-arm64)
cd /tmp
wget https://github.com/prometheus/prometheus/releases/download/v3.11.1/prometheus-3.11.1.linux-amd64.tar.gz

# Verifikasi download tidak corrupt
tar -tzf prometheus-3.11.1.linux-amd64.tar.gz > /dev/null && echo "OK"

# Extract
tar -xzf prometheus-3.11.1.linux-amd64.tar.gz

# Pindahkan binary ke /usr/local/bin
sudo mv prometheus-3.11.1.linux-amd64/prometheus     /usr/local/bin/
sudo mv prometheus-3.11.1.linux-amd64/promtool       /usr/local/bin/

# Set ownership
sudo chown prometheus:prometheus /usr/local/bin/prometheus /usr/local/bin/promtool

# Verifikasi
prometheus --version
```

---

### 6.5 Install Node Exporter

```bash
cd /tmp
wget https://github.com/prometheus/node_exporter/releases/download/v1.11.1/node_exporter-1.11.1.linux-amd64.tar.gz

# Extract & install
tar -xzf node_exporter-1.11.1.linux-amd64.tar.gz
sudo mv node_exporter-1.11.1.linux-amd64/node_exporter /usr/local/bin/
sudo chown node_exporter:node_exporter /usr/local/bin/node_exporter

# Verifikasi
node_exporter --version
```

---

### 6.6 Install Grafana via APT

Grafana diinstall via package manager (bukan binary manual) karena:
- Otomatis dapat security update via `apt upgrade`
- Systemd service sudah dikonfigurasi otomatis
- Lebih mudah di-manage jangka panjang

```bash
# Tambah Grafana APT repository
sudo apt-get install -y apt-transport-https software-properties-common wget
sudo mkdir -p /etc/apt/keyrings

wget -q -O - https://apt.grafana.com/gpg.key | \
  gpg --dearmor | \
  sudo tee /etc/apt/keyrings/grafana.gpg > /dev/null

echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main" | \
  sudo tee /etc/apt/sources.list.d/grafana.list

# Install
sudo apt-get update
sudo apt-get install -y grafana

# Verifikasi
grafana-server -v
```

---

### 6.7 Deploy File Konfigurasi

File konfigurasi sudah tersedia di folder `monitoring/` di repo ini.
Tinggal copy ke lokasi yang sesuai di server:

```bash
# Masuk ke direktori repo
cd ~/vespa-catalog

# Copy konfigurasi Prometheus
sudo cp monitoring/prometheus.yml /etc/prometheus/prometheus.yml
sudo chown prometheus:prometheus /etc/prometheus/prometheus.yml

# Validasi konfigurasi sebelum dipakai (promtool akan error jika ada typo)
promtool check config /etc/prometheus/prometheus.yml
# Output yang benar: "SUCCESS: /etc/prometheus/prometheus.yml is valid"

# Copy provisioning Grafana (datasource & dashboard auto-load)
sudo mkdir -p /etc/grafana/provisioning/datasources
sudo mkdir -p /etc/grafana/provisioning/dashboards

sudo cp monitoring/grafana/provisioning/datasources/datasources.yml \
       /etc/grafana/provisioning/datasources/

sudo cp monitoring/grafana/provisioning/dashboards/dashboards.yml \
       /etc/grafana/provisioning/dashboards/
```

---

### 6.8 Setup Systemd Services

```bash
# Copy unit files dari repo
sudo cp monitoring/systemd/prometheus.service   /etc/systemd/system/
sudo cp monitoring/systemd/node_exporter.service /etc/systemd/system/

# Reload systemd agar membaca unit baru
sudo systemctl daemon-reload

# Enable: otomatis start saat EC2 reboot
# Start: jalankan sekarang juga
sudo systemctl enable --now prometheus
sudo systemctl enable --now node_exporter
```

---

### 6.9 Konfigurasi Grafana

#### Ganti Port Default (3000 → 3001)

Port default Grafana adalah `3000`, sama dengan Node.js app kita. Kita harus
mengubahnya agar tidak bentrok:

```bash
sudo nano /etc/grafana/grafana.ini
```

Cari bagian `[server]` dan ubah:
```ini
[server]
http_port = 3001
```

#### Set Password Admin

Di file yang sama, cari bagian `[security]`:
```ini
[security]
admin_user     = admin
admin_password = GANTI_DENGAN_PASSWORD_KUAT_MIN12_KARAKTER
```

> ⚠️ Jangan gunakan password default. Grafana terekspos ke internet!

#### Start Grafana

```bash
sudo systemctl enable --now grafana-server
```

---

### 6.10 Verifikasi Semua Service

```bash
# Cek status semua service
sudo systemctl status prometheus    # Harus: active (running)
sudo systemctl status node_exporter # Harus: active (running)
sudo systemctl status grafana-server # Harus: active (running)

# Cek Prometheus bisa scrape Node Exporter
curl -s http://127.0.0.1:9090/api/v1/targets | python3 -m json.tool | grep '"health"'
# Harus muncul: "health": "up" untuk setiap target

# Cek Node Exporter aktif
curl -s http://127.0.0.1:9100/metrics | head -5
# Harus muncul baris metrics seperti: # HELP go_gc_duration_seconds ...

# Cek Grafana aktif
curl -s http://127.0.0.1:3001/api/health
# Harus return: {"commit":"...","database":"ok","version":"..."}
```

---

### 6.11 Import Dashboard Node Exporter

1. Buka browser → `http://IP_EC2_KAMU:3001`
2. Login dengan user/password yang sudah diset di langkah 6.9
3. Klik **Dashboards** (ikon kiri) → **New** → **Import**
4. Isi **Dashboard ID:** `1860` → klik **Load**
5. Pilih datasource: **Prometheus** → klik **Import**

Kamu sekarang punya dashboard lengkap dengan:
- CPU usage (per core & total)
- Memory usage (RAM & swap)
- Disk I/O & available space
- Network throughput (in/out)
- System load average

---

### 6.12 Setelah Semua Selesai

Akses Grafana dashboard di: `http://IP_EC2_KAMU:3001`

**Struktur file monitoring di repo ini:**

```
monitoring/
├── prometheus.yml                              ← Config scrape targets
├── grafana/
│   └── provisioning/
│       ├── datasources/
│       │   └── datasources.yml                ← Auto-register Prometheus
│       └── dashboards/
│           └── dashboards.yml                 ← Auto-load dashboard files
└── systemd/
    ├── prometheus.service                     ← Unit file Prometheus
    └── node_exporter.service                  ← Unit file Node Exporter
```

> **DevSecOps Note:** Semua config ada di Git — ini disebut **Infrastructure as Code**.
> Jika server harus di-rebuild dari nol, cukup clone repo dan jalankan ulang
> langkah 6.4–6.10. Tidak ada konfigurasi manual yang "hilang".

---

## Troubleshooting Cepat

| Masalah | Kemungkinan Penyebab | Solusi |
|---------|---------------------|--------|
| Gambar tidak muncul | Bucket policy belum diset | Cek langkah 1.2 |
| `ECONNREFUSED` saat login | Backend tidak jalan | `pm2 status`, `pm2 logs vespa-api` |
| `connect ECONNREFUSED 5432` | Security Group RDS | Tambah IP EC2 ke inbound SG RDS |
| GitHub Actions gagal | Secret belum diset | Cek langkah 4.2 |
| `relation "users" does not exist` | init.sql belum dijalankan | Jalankan langkah 2.2 |
| Grafana tidak bisa dibuka | Port 3001 belum dibuka di SG | Cek langkah 6.1 |
| Prometheus target "down" | Node Exporter tidak jalan | `sudo systemctl status node_exporter` |
| Grafana kosong / no data | Datasource belum terhubung | Cek file `datasources.yml` sudah di-copy |
| `promtool: permission denied` | Binary belum di-chown | `sudo chown prometheus:prometheus /usr/local/bin/prometheus` |

---

## Ringkasan Konsep DevSecOps yang Dipelajari

| Konsep | Implementasi di Project Ini |
|--------|-----------------------------|
| **Secrets Management** | `.env` file, tidak pernah di-commit ke Git |
| **Least Privilege** | Security Group RDS hanya terima dari EC2, bukan internet |
| **Password Hashing** | bcrypt di `server.js` — bukan MD5 atau plain text |
| **SQL Injection Prevention** | Parameterized query `$1, $2` di semua query |
| **CI/CD Automation** | GitHub Actions deploy otomatis saat push ke main |
| **Infrastructure as Code** | Deployment dikonfigurasi di `deploy.yml`, bukan manual |
| **Observability** | Prometheus + Grafana untuk visibility real-time ke kondisi server |
| **Least Privilege** | Prometheus & Node Exporter bind ke `127.0.0.1` — tidak bisa diakses dari luar |
| **Dedicated Service Users** | Setiap service monitoring jalan sebagai user non-root tersendiri |

---

*Dibuat untuk tujuan pembelajaran DevSecOps. Happy hacking! 🛵*
