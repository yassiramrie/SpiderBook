# Spiderbooks Store

Website katalog buku Spiderbooks Store. Gambar produk disimpan di `assets/`;
stok, harga, dan pemesanan dikonfirmasi melalui Instagram.

## Jalankan lokal dengan Docker

```powershell
docker compose -f docker-compose.static.yml up -d
```

Buka `http://localhost` untuk melihat website. Hentikan dengan:

```powershell
docker compose -f docker-compose.static.yml down
```

## Deploy ke EC2

Push ke `main` menjalankan pemeriksaan lalu deploy melalui AWS Systems Manager.
Terraform membuat EC2 baru tanpa SSH terbuka. Ikuti langkah bootstrap, state
S3, dan OIDC di [terraform/README.md](./terraform/README.md). Infrastruktur
harus dibuat dan variabel GitHub Actions disiapkan sebelum push pertama.

`GUIDE-docker.md` berisi stack Docker lama untuk pengembangan; stack itu bukan
yang dipakai workflow produksi.
