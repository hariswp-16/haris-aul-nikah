-- ============================================================================
-- SKEMA DATABASE & ROW LEVEL SECURITY (RLS) SUPABASE
-- UNTUK UNDANGAN PERNIKAHAN DIGITAL HARIS & AUL
-- ============================================================================
-- Jalankan skrip ini di SQL Editor dashboard Supabase Anda:
-- Dashboard Supabase -> Pilih Project -> Buka menu "SQL Editor" -> "New Query" -> Paste -> "Run"
-- ============================================================================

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

-- 2. Berikan komentar dokumentasi kolom
COMMENT ON TABLE public.rsvp IS 'Data konfirmasi kehadiran (RSVP) dan ucapan doa restu tamu pernikahan Haris & Aul';
COMMENT ON COLUMN public.rsvp.nama IS 'Nama lengkap tamu undangan (maksimal 100 karakter)';
COMMENT ON COLUMN public.rsvp.status IS 'Status kehadiran: Hadir atau Tidak Hadir';
COMMENT ON COLUMN public.rsvp.jumlah IS 'Jumlah tamu yang hadir (1-10 jika Hadir, 0 jika Tidak Hadir)';
COMMENT ON COLUMN public.rsvp.ucapan IS 'Pesan ucapan atau doa restu dari tamu (maksimal 500 karakter)';
COMMENT ON COLUMN public.rsvp.waktu_submit IS 'Waktu pengiriman tercatat dari perangkat tamu';

-- 3. Buat indeks untuk performa pencarian dan pengurutan
CREATE INDEX IF NOT EXISTS idx_rsvp_created_at ON public.rsvp(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rsvp_status ON public.rsvp(status);
CREATE INDEX IF NOT EXISTS idx_rsvp_nama ON public.rsvp(nama);

-- 4. Aktifkan Row Level Security (RLS) secara wajib
ALTER TABLE public.rsvp ENABLE ROW LEVEL SECURITY;

-- 5. Bersihkan kebijakan lama jika ada (idempoten)
DROP POLICY IF EXISTS "Allow public insert" ON public.rsvp;
DROP POLICY IF EXISTS "Allow public read wishes" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated read" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated update" ON public.rsvp;
DROP POLICY IF EXISTS "Allow authenticated delete" ON public.rsvp;

-- 6. KEBIJAKAN 1 (PUBLIK / TAMU): INSERT
-- Tamu publik (anon) diizinkan melakukan INSERT konfirmasi kehadiran mereka sendiri.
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

-- 7. KEBIJAKAN 2 (PUBLIK / TAMU): BACA UCAPAN LIVE (FEED UCAPAN BUKU TAMU)
-- Tamu publik (anon) diizinkan membaca pesan ucapan & doa restu (hanya baris yang memiliki ucapan),
-- sehingga ucapan dari tamu-tamu lain dapat tampil secara LIVE di halaman undangan!
CREATE POLICY "Allow public read wishes"
ON public.rsvp
FOR SELECT
TO anon, authenticated
USING (ucapan IS NOT NULL AND trim(ucapan) <> '');

-- 8. KEBIJAKAN 3 (ADMIN / HARIS & AUL): BACA SELURUH DATA LENGKAP
-- Hanya akun admin yang terotentikasi (authenticated) yang berhak membaca seluruh data RSVP
-- (termasuk status hadir/tidak hadir, jumlah pax katering, dan tamu yang tidak menulis ucapan).
CREATE POLICY "Allow authenticated read"
ON public.rsvp
FOR SELECT
TO authenticated
USING (true);

-- 9. KEBIJAKAN 4 (ADMIN / HARIS & AUL): UPDATE
-- Hanya akun admin yang terotentikasi yang berhak memperbarui data jika diperlukan.
CREATE POLICY "Allow authenticated update"
ON public.rsvp
FOR UPDATE
TO authenticated
USING (true)
WITH CHECK (true);

-- 10. KEBIJAKAN 5 (ADMIN / HARIS & AUL): HAPUS
-- Hanya akun admin yang terotentikasi yang berhak menghapus data (misalnya data spam / duplikat).
CREATE POLICY "Allow authenticated delete"
ON public.rsvp
FOR DELETE
TO authenticated
USING (true);

-- 11. Publikasikan tabel ke Supabase Realtime agar ucapan tamu langsung muncul secara LIVE tanpa refresh
ALTER PUBLICATION supabase_realtime ADD TABLE public.rsvp;
