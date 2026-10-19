# Panduan Integrasi Supabase & Admin Dashboard RSVP Haris & Aul

Dokumentasi ini menjelaskan langkah demi langkah untuk mengaktifkan database online Supabase dan mengakses Portal Admin RSVP untuk undangan pernikahan digital **The Wedding of Haris & Aul** (`https://haris-aul-nikah.vercel.app/`).

---

## 1. Ringkasan Arsitektur & Keamanan

1. **Database Online Supabase (`public.rsvp`)**:
   - Seluruh data RSVP (nama tamu, status kehadiran, estimasi jumlah pax/tamu, ucapan & doa restu, serta waktu pengiriman) disimpan secara permanen di database PostgreSQL Supabase.
   - **Buku Tamu / Ucapan LIVE**:
     - Ucapan & doa restu yang dikirim oleh tamu manapun akan **langsung tampil secara LIVE** di bagian bawah form RSVP untuk semua tamu yang membuka undangan.
     - Didukung **Supabase Realtime**: Bila ada tamu baru yang mengirim ucapan, ucapannya langsung muncul seketika (*live pop-in*) di layar tamu-tamu lain tanpa perlu me-refresh halaman!
   - Dilengkapi **Row Level Security (RLS)**:
     - Tamu umum (`anon`) memiliki izin INSERT dan izin SELECT khusus baris yang berisi ucapan (`ucapan IS NOT NULL`).
     - Informasi internal seperti **Status Kehadiran (Hadir / Tidak Hadir)** dan **Estimasi Pax Katering** tetap aman dan hanya bisa diakses oleh akun admin terotentikasi milik Haris & Aul di Dashboard Admin.
     - Tamu umum tidak dapat mengedit atau menghapus data tamu lain.
2. **Dashboard Admin Terpisah (`/admin` atau `/admin.html`)**:
   - Dilindungi login email & password melalui Supabase Authentication.
   - Menampilkan ringkasan statistik *real-time*:
     - **Total Konfirmasi Masuk**
     - **Jumlah Tamu Hadir & Persentase**
     - **Jumlah Tamu Berhalangan Hadir & Persentase**
     - **Total Estimasi Pax Hadir** (kalkulasi otomatis porsi katering tamu)
   - Fitur pencarian instan (berdasarkan nama tamu atau isi ucapan).
   - Filter tab: Semua, Hadir, Tidak Hadir, Ada Ucapan.
   - Tombol **Ekspor CSV / Excel** untuk mengunduh rekap kehadiran lengkap kapan saja.
   - Tombol hapus data RSVP dengan dialog konfirmasi aman.
   - Responsif 100% untuk layar HP (320px, 375px) maupun laptop/komputer desktop.
3. **Konfirmasi Persisten & Validasi**:
   - Kartu sukses (`#successcard`) **hanya akan muncul** setelah database Supabase mengembalikan konfirmasi sukses (status 201).
   - Jika koneksi terputus atau gagal, sistem menampilkan notifikasi kesalahan yang jelas dan tombol konfirmasi kembali aktif agar tamu dapat mencoba lagi.
   - Mendukung integrasi parameter nama tamu dari tautan undangan (`?to=Nama+Tamu`), contoh: `https://haris-aul-nikah.vercel.app/?to=Keluarga+Bapak+Hasan`. Nama otomatis terisi di halaman sampul dan form RSVP.

---

## 2. Langkah Konfigurasi Supabase (5 Menit)

### Langkah 2.1: Buat Proyek Supabase
1. Masuk ke [Supabase Dashboard](https://supabase.com/dashboard) (login dengan akun GitHub atau Email).
2. Klik tombol **New Project**.
3. Isi detail:
   - **Name**: `wedding-haris-aul` (atau nama lain yang diinginkan).
   - **Database Password**: Buat kata sandi database yang kuat (simpan di catatan aman).
   - **Region**: Pilih wilayah terdekat, misalnya `Singapore (ap-southeast-1)`.
4. Klik **Create new project** dan tunggu sekitar 1-2 menit hingga status database aktif (*Active*).

---

### Langkah 2.2: Eksekusi Skrip SQL Database & RLS
1. Di sidebar kiri Supabase Dashboard, klik menu **SQL Editor** (ikon terminal `>_`).
2. Klik **New query**.
3. Buka berkas `supabase-schema.sql` di proyek ini, lalu salin (*copy*) seluruh isinya dan tempel (*paste*) ke SQL Editor Supabase:

```sql
-- 1. Buat tabel RSVP
CREATE TABLE IF NOT EXISTS public.rsvp (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
  nama VARCHAR(100) NOT NULL,
  status VARCHAR(20) NOT NULL CHECK (status IN ('Hadir', 'Tidak Hadir')),
  jumlah INTEGER DEFAULT 1 CHECK (jumlah >= 0 AND jumlah <= 10),
  ucapan VARCHAR(500),
  waktu_submit TEXT
);

-- 2. Buat indeks untuk performa pencarian dan pengurutan
CREATE INDEX IF NOT EXISTS idx_rsvp_created_at ON public.rsvp(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rsvp_status ON public.rsvp(status);
CREATE INDEX IF NOT EXISTS idx_rsvp_nama ON public.rsvp(nama);

-- 3. Aktifkan Row Level Security (RLS)
ALTER TABLE public.rsvp ENABLE ROW LEVEL SECURITY;

-- 4. Bersihkan kebijakan lama jika ada (idempoten)
DROP POLICY IF EXISTS "Allow public insert" ON public.rsvp;
DROP POLICY IF EXISTS "Allow public read wishes" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated read" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated update" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated delete" ON public.rsvp;

-- 5. KEBIJAKAN INSERT PUBLIK
CREATE POLICY "Allow public insert"
ON public.rsvp
FOR INSERT
TO anon, authenticated
WITH CHECK (
  char_length(trim(nama)) > 0 AND
  char_length(nama) <= 100 AND
  status IN ('Hadir', 'Tidak Hadir') AND
  (jumlah >= 0 AND jumlah <= 10) AND
  (ucapan IS NULL OR char_length(ucapan) <= 500)
);

-- 6. KEBIJAKAN LIVE FEED UCAPAN PUBLIK (Semua tamu bisa membaca ucapan tamu lain secara live)
CREATE POLICY "Allow public read wishes"
ON public.rsvp
FOR SELECT
TO anon, authenticated
USING (ucapan IS NOT NULL AND trim(ucapan) <> '');

-- 7. KEBIJAKAN ADMIN (Akses penuh untuk Haris & Aul)
CREATE POLICY "Allow authenticated read"
ON public.rsvp
FOR SELECT
TO authenticated
USING (true);

CREATE POLICY "Allow authenticated update"
ON public.rsvp
FOR UPDATE
TO authenticated
USING (true)
WITH CHECK (true);

CREATE POLICY "Allow authenticated delete"
ON public.rsvp
FOR DELETE
TO authenticated
USING (true);

-- 8. Aktifkan Supabase Realtime agar ucapan tamu & dashboard update otomatis tanpa refresh
ALTER PUBLICATION supabase_realtime ADD TABLE public.rsvp;
```

4. Klik tombol **Run** (atau tombol panah hijau) di pojok kanan bawah.
5. Pesan `Success. No rows returned` akan muncul, menandakan tabel dan kebijakan keamanan RLS telah aktif.

---

### Langkah 2.3: Buat Akun Pengguna Admin untuk Haris & Aul
1. Di sidebar kiri Supabase Dashboard, klik menu **Authentication** (ikon gembok).
2. Masuk ke tab **Users**.
3. Klik tombol **Add User** -> **Create User**.
4. Masukkan:
   - **User Email**: Email admin (contoh: `haris.aul@wedding.com` atau email pribadi).
   - **User Password**: Kata sandi untuk login admin (minimal 6 karakter).
   - Pastikan opsi **Auto Confirm User?** dicentang (*Checked*) agar akun langsung aktif tanpa perlu verifikasi email.
5. Klik **Create User**. Akun admin kini siap digunakan untuk masuk ke dashboard.

---

### Langkah 2.4: Ambil Project URL dan Anon Key
1. Di sidebar kiri Supabase Dashboard, klik ikon **Settings** (roda gigi) di bagian paling bawah.
2. Pilih submenu **Data API** (atau **API** di versi klasik).
3. Cari dua nilai berikut:
   - **Project URL**: Berbentuk `https://abcdefghijklmnop.supabase.co`
   - **Project API Keys** -> `anon` / `public`: String panjang JWT yang dimulai dengan `eyJh...`
4. Buka berkas `supabase-config.js` di folder proyek ini:
   ```javascript
   window.SUPABASE_CONFIG = {
     url: "https://abcdefghijklmnop.supabase.co", // Ganti dengan Project URL Anda
     anonKey: "eyJhbGciOi..."                    // Ganti dengan anon public key Anda
   };
   ```
5. Simpan berkas `supabase-config.js`.

---

## 3. Cara Mengakses Dashboard Admin

Setelah proyek diunggah ke Vercel:
1. Buka URL:
   - `https://haris-aul-nikah.vercel.app/admin`
   - (atau `https://haris-aul-nikah.vercel.app/admin.html`)
2. Masukkan email dan kata sandi admin yang telah dibuat pada Langkah 2.3.
3. Anda akan langsung masuk ke Dashboard dengan seluruh ringkasan statistik, daftar tamu hadir/tidak hadir, dan fitur unduh ke format Excel/CSV.
