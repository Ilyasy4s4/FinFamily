# PRD — FinFamily

| Atribut | Isi |
|---|---|
| Versi | 1.0 (draf) |
| Tanggal | 7 Desember 2026 |
| Status | Draf untuk direview tim dev |
| Produk | FinFamily — aplikasi anggaran keluarga Indonesia |
| Platform | Flutter (Material 3), target lanjutan NestJS + PostgreSQL |
| Pembaca | Tim pengembang |
| Basis | Kode Flutter di `D:\Flutter\FinFamily` per 7 Desember 2026 |
| Bahasa | Narasi Indonesia; nama kelas, field, enum, ID tes tetap seperti kode |

**Legenda status**

| Simbol | Arti |
|---|---|
| ✅ | Sudah ada dan berjalan di kode sekarang |
| ◐ | Ada sebagian, masih dummy atau belum lengkap |
| ○ | Target, belum ada di kode |

---

## 1. Ringkasan

FinFamily membantu satu keluarga mengatur uang bulanan dalam satu ruang bersama. Kepala Keluarga mengisi pemasukan dan pengeluaran tetap. Aplikasi menghitung sisa uang bebas belanja, lalu memakai sisa itu sebagai batas belanja Sekunder dan Tersier. Kebutuhan Primer dihitung terpisah. Anak mendapat jatah sendiri; pengeluarannya tidak boleh mengacaukan total keluarga.

Versi sekarang adalah prototipe fungsional dengan data di memori. Semua layar utama, aturan hitung, peran, undangan, Plan, notifikasi, dan umpan balik sudah ada. Belum ada persistensi, backend, kamera/OCR nyata, atau model ML. Layanan ML sudah punya titik sambung (`instance`) dan aturan cadangan.

PRD ini menggabungkan kondisi sekarang (**as-is**) dengan target yang disepakati: persistensi NestJS + PostgreSQL, multi-ruang, label kondisi keuangan untuk dewasa, OCR kamera + galeri, dan model ML lewat API.

---

## 2. Latar belakang

Keluarga Indonesia sering mencampur gaji, kebutuhan pokok, cicilan, tagihan, keinginan, dan tabungan tujuan dalam satu kantong. Akibatnya:

- Batas belanja tidak jelas, karena kebutuhan pokok dan keinginan dihitung sama.
- Uang anak tercampur ke total keluarga, sehingga jatah tidak terkontrol.
- Saran keuangan umum tidak memakai kondisi nyata keluarga (tanggungan, status rumah, rasio cicilan).
- Anggota keluarga tidak punya satu tempat bersama untuk melihat dan mencatat pengeluaran.

FinFamily memisahkan tiga hal:

1. **Kebutuhan Primer** — di luar batas belanja keinginan.
2. **Batas Sekunder + Tersier** — sisa uang setelah kebutuhan tetap dan alokasi Plan.
3. **Jatah Anak** — batas pribadi anak, tidak memotong batas keluarga.

Aplikasi ini juga menyiapkan jalur integrasi tugas kuliah: klasifikasi kondisi keuangan, klasifikasi kategori barang, sentimen umpan balik, dan OCR struk. Selama model belum siap, aturan kata kunci menjaga aplikasi tetap berjalan.

---

## 3. Tujuan dan non-tujuan

### 3.1 Tujuan

| ID | Tujuan | Ukuran |
|---|---|---|
| G1 | Satu keluarga bisa mencatat dan memahami batas belanja bulanan. | Pengguna dapat melihat sisa, batas, dan status pemakaian dalam satu layar. |
| G2 | Data keluarga tetap konsisten saat dipakai beberapa peran. | Kepala, Pasangan, dan Anak melihat data sesuai haknya; data keuangan dikunci per ruang. |
| G3 | Anak punya batas jatah yang terpisah dari keluarga. | Transaksi pribadi Anak tidak masuk total keluarga dan tidak memotong batas keluarga. |
| G4 | Data bertahan dan bisa dipakai lintas perangkat. | Setelah backend aktif, restart aplikasi tidak menghapus data. |
| G5 | Integrasi model dan OCR tidak mengganggu alur utama. | Kegagalan layanan selalu jatuh ke aturan cadangan atau pesan yang bisa ditindaklanjuti. |
| G6 | Satu akun bisa terlibat di lebih dari satu ruang keluarga. | Akun punya ruang pribadi dan bisa menjadi anggota beberapa ruang lain. |

### 3.2 Non-tujuan

| ID | Bukan tujuan |
|---|---|
| N1 | Pembayaran, transfer bank, atau dompet digital. |
| N2 | Akuntansi double-entry atau laporan pajak. |
| N3 | Menampilkan label sentimen umpan balik ke pengguna. Label tetap internal untuk tim pengembang. |
| N4 | Notifikasi push ke sistem operasi. Notifikasi sekarang dan target awal tetap in-app. |
| N5 | Mata uang selain IDR dan locale selain `id-ID`. |
| N6 | Perencanaan pensiun dengan proyeksi investasi/return. Plan hanya target nominal dan setoran. |
| N7 | Media sosial, berbagi ke publik, atau gamifikasi. |

### 3.3 Metrik keberhasilan awal

Metrik ini target produk, bukan SLA. Belum ada telemetry di kode sekarang.

- Pengguna dewasa menyelesaikan Pengaturan Awal dan melihat batas belanja.
- Minimal satu transaksi tercatat per minggu per ruang aktif.
- Rasio ruang yang punya minimal satu Plan aktif.
- Waktu muat layar utama < 2 detik pada perangkat menengah (target awal).
- Tingkat kegagalan panggilan ML/OCR yang berhasil ditangani fallback, tanpa crash.

---

## 4. Pengguna dan peran

### 4.1 Persona

| Peran | Enum | Kebutuhan utama | Hak sekarang |
|---|---|---|---|
| Kepala Keluarga | `kepala` | Mengatur keuangan keluarga, mengundang anggota, memantau jatah anak. | 5 tab. Kelola undangan, peran, jatah, dan hapus anggota. |
| Pasangan | `pasangan` | Ikut mencatat dan melihat kondisi keluarga tanpa mengelola anggota. | 5 tab. Lihat daftar keluarga, tidak punya tombol kelola. |
| Anak | `anak` | Melihat sisa jatah dan mencatat pengeluaran pribadi. | 4 tab. Hanya jatah dan transaksi pribadi. |

Email yang tidak dikenal repository sekarang dianggap `kepala`. Ini **hanya fallback prototipe**. Di backend, pengguna tanpa keanggotaan tidak boleh mendapat hak Kepala secara default.

### 4.2 Matriks izin

| Aksi | Kepala | Pasangan | Anak |
|---|---|---|---|
| Lihat Beranda keluarga | ✅ | ✅ | — |
| Lihat total, batas, dan status keluarga | ✅ | ✅ | ❌ |
| Catat transaksi keluarga | ✅ | ✅ | ❌ |
| Catat transaksi pribadi | — | — | ✅ |
| Lihat seluruh transaksi keluarga | ✅ | ✅ | ❌ |
| Lihat transaksi pribadi sendiri | — | — | ✅ |
| Lihat Analisis keluarga | ✅ | ✅ | ❌ |
| Lihat Plan dan setor | ✅ | ✅ | ❌ |
| Lihat kelas kondisi keuangan | ✅ (target) | ✅ (target) | ❌ |
| Buka Pengaturan Keuangan | ✅ | ❌ | ❌ |
| Undang anggota | ✅ | ❌ | ❌ |
| Ubah peran anggota | ✅ | ❌ | ❌ |
| Atur jatah Anak | ✅ | ❌ | ❌ |
| Hapus anggota | ✅ | ❌ | ❌ |
| Lihat daftar anggota | ✅ | ✅ | ❌ |
| Pantau jatah dan riwayat Anak | ✅ | ❌ | ❌ |
| Kirim umpan balik | ✅ | ✅ | ✅ |
| Pindah ruang aktif | ✅ | ✅ | ✅ |

Catatan: menu **Pengaturan Keuangan** hanya muncul untuk Kepala (`HomeScreen._isKepala`). Pasangan tidak boleh menyunting setup. Anak tidak melihat data keluarga sama sekali, bukan sekadar disembunyikan di UI.

---

## 5. Model ruang

### 5.1 Entitas

| Entitas | Arti |
|---|---|
| **User** | Akun login: nama, email, password atau akun Google. |
| **Space** | Ruang data keluarga. Pemiliknya satu user (Kepala). Semua data uang dikunci ke `space_id`. |
| **Membership** | Hubungan user dengan space: peran dan jatah. Satu user bisa punya banyak membership. |
| **Invite** | Kode sekali pakai untuk masuk ke space dengan peran tertentu. |

Sekarang `Session.spaceId` adalah satu string: email Kepala pemilik ruang. `FamilyRepository.spaceOf(email)` mengembalikan `ownerEmail` jika user anggota, atau email sendiri jika belum bergabung. Satu email hanya punya satu membership.

### 5.2 Aturan target multi-ruang

1. Setiap akun otomatis punya **ruang pribadi** dengan dirinya sebagai Kepala. Nama ruang dapat memakai nama tampilan pemilik.
2. Akun boleh menjadi anggota **nol atau lebih** ruang lain. Peran ditentukan per ruang.
3. Peran di ruang pribadi selalu `kepala`. Peran di ruang orang lain mengikuti undangan.
4. `space_id` adalah kunci semua data: setup keuangan, transaksi, plan, pemasukan, status baca notifikasi, dan umpan balik.
5. Data ruang pribadi tidak ikut pindah saat bergabung ke ruang lain. Jika keanggotaan dicabut, data ruang pribadi tetap utuh.
6. Keluarkan anggota hanya mencabut membership di ruang itu. Ruang pribadi dan keanggotaan lain tidak terpengaruh.
7. Undangan tetap milik satu ruang, sekali pakai, berlaku 7 hari.
8. Satu user hanya boleh punya satu membership per space. Kode tidak boleh dipakai untuk ruang sendiri.
9. Backend wajib memeriksa keanggotaan setiap request. UI bukan lapisan keamanan.

### 5.3 Ruang aktif

- User punya `last_active_space_id`. Login memakai ruang itu jika masih valid.
- Jika belum ada, gunakan ruang pribadi.
- Pindah ruang lewat pemilih di header. Setelah pindah, layar memuat ulang data ruang tersebut: keuangan, transaksi, plan, pemasukan, notifikasi.
- Tab mengikuti peran di ruang aktif. Di ruang pribadi, pemilik adalah Kepala.
- Bulan berjalan dihitung dengan kalender lokal perangkat; backend menyimpan waktu UTC. Untuk laporan lintas zona waktu, patokan bulan adalah **WIB (UTC+7)**.

**Konsekuensi yang perlu disadari:** jika akun Anak punya ruang pribadi, ia menjadi Kepala di ruang itu dan melihat tampilan dewasa di ruang tersebut. Ini konsisten dengan model "peran per ruang", tetapi perlu dikonfirmasi sebagai keputusan produk (lihat §16 A3).

### 5.4 Perubahan aturan bergabung

Sekarang `FamilyRepository.join` menolak jika user sudah menjadi anggota di mana pun (`isMember`) atau jika user sudah punya anggota di ruangnya (`_hasMembers`). Untuk multi-ruang:

- `isMember` hanya memeriksa keanggotaan di **space tujuan**.
- `_hasMembers` tidak lagi menjadi penghalang.
- Hasil `alreadyMember` berarti "sudah menjadi anggota ruang ini", bukan "sudah menjadi anggota ruang mana pun".
- Kode kedaluwarsa dihapus saat dicek dan mengembalikan `expired`.
- Kode salah mengembalikan `invalid`.

---

## 6. Navigasi dan layar

### 6.1 Tab utama

`MainShell` memakai indeks tab yang di-hard-code. Perubahan tab harus memperbarui `MainShell`, `HomeScreen`, `ChildHomeScreen`, `AnalysisScreen`, `NotificationService.actionTab`, dan tes secara bersamaan.

**Dewasa (Kepala, Pasangan) — 5 tab**

| Indeks | Label | Layar |
|---|---|---|
| 0 | Beranda | `HomeScreen` |
| 1 | Transaksi | `TransactionScreen` |
| 2 | Analisis | `AnalysisScreen` |
| 3 | Plan | `PlanScreen` |
| 4 | Keluarga | `FamilyScreen` |

**Anak — 4 tab**

| Indeks | Label | Layar |
|---|---|---|
| 0 | Beranda | `ChildHomeScreen` |
| 1 | Catat | `TransactionScreen` |
| 2 | Analisis | `ChildAnalysisScreen` |
| 3 | Umpan Balik | `FeedbackScreen` |

Anak tidak melihat tab Plan, Keluarga, atau Analisis keluarga.

### 6.2 Layar pendukung

| Layar | Fungsi | Dibuka dari |
|---|---|---|
| `LoginScreen` | Login email/password dan Google. | Awal aplikasi |
| `RegisterScreen` | Buat akun baru. | Login |
| `SetupScreen` | Pengaturan Awal; `editMode` untuk menyunting. | Akun baru; menu Kepala |
| `JoinFamilyScreen` | Masukkan kode undangan dan pratinjau. | Layar Keluarga |
| `HistoryScreen` | Riwayat transaksi dan hapus. | Beranda |
| `IncomeScreen` | Catat pemasukan tambahan. | Beranda / Plan |
| `PlanFormScreen` | Tambah Plan atau setor. | Plan |
| `ReceiptConfirmScreen` | Edit hasil struk sebelum simpan. | Scan struk |
| `ChildMonitorScreen` | Jatah dan riwayat pribadi Anak. | Keluarga (Kepala) |
| `NotificationScreen` | Daftar pengingat dan tandai baca. | Lonceng Beranda |
| `FeedbackScreen` | Kirim umpan balik dan rating. | Menu / tab Anak |

### 6.3 Peta alur

```
Login
 ├─ akun lama (setupDone)  → MainShell
 └─ akun baru              → SetupScreen → MainShell
Register → SetupScreen

MainShell (dewasa)
 ├─ Beranda → Transaksi / Analisis / Plan / Keluarga / Riwayat / Pemasukan / Notifikasi
 ├─ Transaksi → manual atau Scan → ReceiptConfirm
 ├─ Analisis → tautan ke Plan
 ├─ Plan → PlanForm (tambah / setor)
 └─ Keluarga → undang / gabung / ubah peran / atur jatah / pantau anak

MainShell (anak)
 ├─ Beranda (jatah)
 ├─ Catat (transaksi pribadi)
 ├─ Analisis (jatah)
 └─ Umpan Balik
```

---

## 7. Alur pengguna utama

1. Pengguna membuka aplikasi → `LoginScreen`.
2. Login gagal → pesan "Email atau password salah". Akun Google tidak bisa login dengan password.
3. Login berhasil:
   - `setupDone == false` → `SetupScreen`.
   - `setupDone == true` → `MainShell` pada ruang aktif terakhir.
4. Pengaturan Awal **tidak** meminta membuat keluarga atau mengundang anggota (`SET_003`).
5. Simpan setup → notifikasi singkat → Beranda.
6. Kepala membuka Keluarga → membuat kode → membagikan kode.
7. Anggota membuka Gabung Keluarga → memasukkan kode → pratinjau → gabung.
8. Setelah gabung, anggota berpindah ke ruang pemilik kode. Data ruang pribadinya tidak ikut (`GAB_021`).
9. Kepala dapat mengubah peran, mengatur jatah, dan memantau Anak.
10. Anak mencatat pengeluaran. Transaksi tersimpan sebagai pribadi dan hanya mengurangi jatah.
11. Akhir bulan, pengguna melihat Analisis dan saran menabung, lalu menyetor ke Plan.

---

## 8. Aturan bisnis

### 8.1 Uang dan batas belanja

Input setup:

| Field | Aturan |
|---|---|
| `gaji` | Wajib, bilangan bulat rupiah > 0. Huruf dan nilai negatif ditolak (`SET_013`). |
| `kebutuhan` | Kebutuhan pokok bulanan. |
| `cicilan` | Total cicilan/utang bulanan. |
| `tabungan` | Warisan model. UI tidak lagi menanyakan; selalu 0. Tetap dikirim di `toModelInput` agar bentuk input model tidak berubah. |
| `tagihanLain` | Tagihan rutin di luar kebutuhan, cicilan, tabungan. Contoh: internet, pulsa, langganan. |
| `housing` | `milikSendiri`, `sewa`, `menumpang`. |
| `anggota` | 1–8, termasuk pengguna. |
| `anakSekolah` | Harus lebih kecil dari `anggota`. |

Rumus:

```
pengeluaranTetap = kebutuhan + cicilan + tabungan + tagihanLain
sisa             = gaji - pengeluaranTetap
batas            = max(0, sisa + porsiPemasukanTambahan - Σ plan.monthlyNeed(now))
```

- `batas` hanya menanggung **Sekunder + Tersier**. Primer tidak mengurangi batas.
- Menyimpan setup dengan `sisa` negatif diperbolehkan agar pengguna melihat peringatan, tetapi data tidak layak dikirim ke model (`validForModel` mensyaratkan `sisa >= 0`).
- `validForModel`: `gaji > 0`, `sisa >= 0`, `anggota >= 1`, `anakSekolah < anggota`.
- Plan yang belum tercapai menambah alokasi bulanan dan menurunkan batas. Jika alokasi melebihi uang yang ada, `batas` menjadi 0 dan `overAllocated` benar.

**Contoh seed Ilyas**

| Komponen | Nilai |
|---|---|
| Gaji | Rp8.000.000 |
| Kebutuhan | Rp4.000.000 |
| Cicilan | Rp1.500.000 |
| Sisa | Rp2.500.000 |
| Alokasi Plan (3 plan) | Rp1.000.000 |
| Batas belanja | Rp1.500.000 |
| Sekunder + Tersier seed | Rp1.050.000 (70%) |

### 8.2 Status pemakaian

`UsageSummary(used, limit)` dengan `used` = total Sekunder + Tersier bulan berjalan.

| Status | Ambang | Label UI |
|---|---|---|
| `aman` | < 70% | Aman |
| `waspada` | ≥ 70% | Waspada 70% |
| `merah` | ≥ 90% | Merah 90% |
| `melebihi` | ≥ 100% | Melebihi 100% |

Aturan tepi:

- Perbandingan memakai bilangan bulat, bukan float: `used * 10 >= limit * 9`, `used * 10 >= limit * 7`.
- Jika `limit <= 0` dan `used > 0` → `melebihi`.
- Jika `limit <= 0` dan `used == 0` → `aman`.
- Hanya transaksi bulan berjalan yang dihitung.
- Transaksi pribadi Anak tidak pernah masuk `used`.

### 8.3 Kelas kondisi keuangan

Enum `FinancialCondition`: `aman`, `cukup`, `kritis`, `overleveraged`.

**Sekarang:** kelas sengaja tidak ditampilkan. Hanya dipakai memilih porsi dan teks saran. Komentar di `financial_insight.dart`, `financial_insight_card.dart`, dan `setup_screen.dart` menyatakan hal ini.

**Target:** label kelas ditampilkan kepada **Kepala dan Pasangan** di **Beranda** dan **Analisis**. Anak tidak melihat. `SetupScreen` tetap tanpa label.

Label UI:

| Enum | Label |
|---|---|
| `aman` | Aman |
| `cukup` | Cukup |
| `kritis` | Kritis |
| `overleveraged` | Beban berlebih |

Aturan klasifikasi berurutan:

1. `gaji <= 0` → `kritis`
2. `sisa < 0` atau `cicilan / gaji > 0.4` → `overleveraged`
3. `pengeluaranTetap / gaji >= 0.9` → `kritis`
4. `pengeluaranTetap / gaji >= 0.7` → `cukup`
5. selain itu → `aman`

Porsi Sekunder dari sisa uang:

| Kondisi | Sekunder | Tersier |
|---|---|---|
| `aman` | 70% | 30% |
| `cukup` | 75% | 25% |
| `kritis` | 85% | 15% |
| `overleveraged` | 90% | 10% |

Penting: ambang saran **berbeda** dari pemicu kelas.

- Cicilan > 30% memunculkan saran dan notifikasi, tetapi bukan pemicu kelas.
- Tagihan rutin > 15% memunculkan saran dan notifikasi, tetapi bukan pemicu kelas.
- Pemicu kelas untuk cicilan adalah > 40%.

Kelas **tidak** ditampilkan sebagai label pada layar Anak, dan tidak boleh dikirim ke klien Anak oleh backend.

### 8.4 Plan

Tujuan: `pendidikan`, `rumah`, `pensiun`, `darurat`, `liburan`, `lainnya`.

Field: `id`, `goal`, `name`, `targetAmount`, `years`, `startDate`, `deposits`.

Rumus:

```
saved        = Σ deposit.amount
progress     = clamp(saved / targetAmount, 0, 1)
remaining    = max(0, targetAmount - saved)
deadline     = startDate + years
monthsLeft   = max(0, (deadline.year - now.year) * 12 + (deadline.month - now.month))
monthlySaving = round(targetAmount / (years * 12))
monthlyNeed   = remaining <= 0 ? 0 : round(remaining / max(1, monthsLeft))
```

Pembulatan memakai `(nilai * 2 + pembagi) ~/ (pembagi * 2)` (pembulatan ke rupiah terdekat).

Contoh `PLN_009`: target Rp150.000.000, 15 tahun → Rp833.333 per bulan.

Status:

1. `saved >= targetAmount` → `tercapai`
2. `progress >= 0.9` → `hampirTercapai`
3. `elapsed = clamp(years * 12 - monthsLeft, 0, years * 12)`; `ideal = elapsed / (years * 12)`
4. `progress >= ideal * 0.9` → `onTrack`
5. selain itu → `butuhAkselerasi`

Catatan perilaku: saat plan baru dibuat, `elapsed = 0` sehingga `ideal = 0` dan plan selalu `onTrack`. Ini perilaku sekarang; lihat §14 R6.

`PlanAssessment`:

- `sisa` = uang yang tersedia untuk plan ini, yaitu uang sebelum plan dikurangi alokasi plan **lain** (`BudgetService.availableForPlan`).
- `needed = monthlyNeed(now)`.
- `sufficient = needed <= sisa`.
- `shortfall = max(0, needed - sisa)`.
- `yearsNeeded` = perkiraan tahun minimal agar sisa bulanan mencukupi; `null` jika `sisa <= 0`.

Notifikasi plan hanya dibuat untuk plan yang tidak `sufficient`, maksimal 3 plan.

### 8.5 Pemasukan tambahan

Sumber: `gaji`, `freelance`, `bonus`, `beasiswa`, `lainnya`.

- `IncomeEntry.amount` = nominal yang diterima.
- `spendingAllocation` = porsi yang boleh menambah batas belanja bulan berjalan. Sisanya dianggap surplus/tabungan.
- `spendingAllocation <= amount`.
- Hanya pemasukan pada bulan berjalan yang menambah batas.
- Total tambahan batas masuk ke `BudgetSnapshot.extra`.

### 8.6 Transaksi dan transaksi pribadi Anak

`Transaction`: `id`, `name`, `amount`, `kategori`, `date`, `note`, `authorEmail`, `isPersonal`.

Aturan:

- `isPersonal = true` hanya untuk transaksi Anak.
- Transaksi pribadi tetap disimpan di ruang keluarga, tetapi:
  - tidak muncul di `TransactionRepository.all(space)` tanpa `memberEmail`;
  - tidak masuk `total`, `totalAll`, `usedLimit`, `usedLimitInMonth`, atau `byAuthorInMonth`;
  - dihitung terhadap `FamilyRepository.jatahOf(child)`.
- `all(space, memberEmail: email)` menampilkan hanya transaksi pribadi anggota itu.
- Kepala dapat melihat riwayat pribadi Anak lewat `ChildMonitorScreen` (`ROL_020`).
- Transaksi keluarga yang dicatat Pasangan tetap milik ruang dan tampil untuk semua dewasa.
- Hapus transaksi hanya menghapus baris itu; tidak ada undo.
- Harga kosong atau negatif ditolak (`TRX_015`).

Pengelompokan pemakaian:

| Kelompok | Rumus |
|---|---|
| Pemakaian batas keluarga | Sekunder + Tersier, tanpa transaksi pribadi |
| Pemakaian jatah Anak | Semua transaksi pribadi Anak pada bulan berjalan |
| Total keluarga | Semua transaksi non-pribadi |

### 8.7 Klasifikasi kategori

Enum `Kategori`: `primer`, `sekunder`, `tersier`.

Aturan sekarang (`RuleBasedCategoryService`):

- Cocokkan kata per kata, lowercase, pisahkan non-huruf.
- Prioritas: Tersier → Sekunder → Primer.
- Barang tidak dikenal → **Sekunder**.
- Error layanan → **Sekunder** (`classifySafely`).
- Pengguna boleh mengubah kategori sebelum menyimpan. Perubahan tersimpan apa adanya.
- Contoh `KTG_008`: "Beras 5 kg" → Primer, "Keripik kentang" → Sekunder, "Cincin emas" → Tersier.

Target: klasifikasi lewat API model. Fallback tetap aturan kata kunci.

### 8.8 Scan struk

**Sekarang** (`DummyReceiptService`):

- Delay 800 ms.
- Mengembalikan 4 barang tetap: Beras 5 kg Rp68.000, Telur 1 kg Rp30.000, Keripik kentang Rp15.000, Es krim Rp12.000.
- Total Rp125.000 (Primer Rp98.000 + Sekunder Rp27.000).
- `blurry = true` → `ReceiptUnreadable` → pesan gagal dan opsi input manual (`TRX_016`).
- Hasil masuk `ReceiptConfirmScreen`, item bisa diedit, lalu disimpan satu kali (`TRX_006`, `TRX_016`).

**Target**:

- Sumber gambar: kamera dalam aplikasi **dan** galeri.
- Kontrak tetap `ReceiptService.scan()`.
- Jika OCR gagal membaca → tidak ada transaksi dibuat; tampilkan pesan dan arahkan ke input manual.
- Simpan hasil hanya setelah pengguna mengonfirmasi.
- Jangan menyimpan gambar struk lebih lama dari yang diperlukan untuk pemrosesan.

### 8.9 Keluarga dan undangan

**Sekarang**

- Kode: `SMART-` + 5 karakter dari `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`.
- Berlaku 7 hari sejak dibuat.
- Sekali pakai; kode dihapus setelah berhasil dipakai.
- `JoinResult`: `ok`, `invalid`, `expired`, `alreadyMember`.
- Tidak bisa memakai kode milik ruang sendiri.
- Tidak bisa bergabung jika sudah anggota atau sudah punya anggota (akan dilonggarkan untuk multi-ruang).
- Hapus anggota menghapus membership dan jatah; user kembali ke ruang pribadi.
- Ubah peran Anak → Pasangan mengubah tab yang terlihat (`ROL_010`).
- Pasangan hanya melihat daftar, tanpa tombol kelola.
- Undangan dapat dibatalkan sebelum dipakai (`RUA_019`).

**Target**

- Kode unik global, tetap 7 hari dan sekali pakai.
- Bergabung ke beberapa ruang diperbolehkan.
- Backend memvalidasi kode, masa berlaku, dan membership.
- Aksi kelola anggota hanya untuk Kepala ruang tersebut.

### 8.10 Notifikasi

Notifikasi dihitung ulang setiap layar dibuka, tidak disimpan sebagai daftar. Yang disimpan hanya status sudah dibaca per ruang.

Sumber notifikasi:

1. Setup belum ada → "Lengkapi pengaturan keuangan".
2. `setup.sisa < 0` → pengeluaran tetap melebihi pemasukan (`danger`).
3. Pemakaian batas ≥ 100%, ≥ 90%, atau ≥ 70% → `danger` / `danger` / `warning`.
4. Cicilan > 30% dari gaji → `warning`.
5. Tagihan rutin > 15% dari gaji → `warning`.
6. Plan tidak `sufficient`, maksimal 3 plan → `warning`, sertakan kekurangan dan saran perpanjangan.
7. Ada pemasukan tambahan yang menambah batas → `info`.
8. Tidak ada notifikasi lain → "Keuangan bulan ini masih aman" (`info`).

Aturan teknis:

- ID stabil per bulan/kondisi, misalnya `budget-2026-12-90`, agar status baca tidak hilang.
- `actionTab`: 2 = Analisis, 3 = Plan.
- Level: `info`, `warning`, `danger`.
- Target: isi tetap dihitung klien dari data yang dimuat; server hanya menyimpan status baca. Jika backend gagal, notifikasi tetap bisa dihitung dari data terakhir di memori.

### 8.11 Saran menabung

Urutan (`SavingSuggestionService.advise`):

1. Jika setup null atau `sisa <= 0` → tidak ada saran.
2. Kondisi `kritis` atau `overleveraged` → "Fokus kebutuhan dulu", tanpa nominal.
3. Jika sisa hari bulan ≤ 7, ada plan aktif, `budget.limit > 0`, dan status pemakaian `aman`:
   - `leftover = limit - used`
   - `amount = floor(leftover / 2)` ke kelipatan Rp50.000
   - Jika `amount >= Rp50.000`, tawarkan setor ke plan `butuhAkselerasi` (atau plan aktif pertama).
4. Jika ada uang belum dialokasikan (`budget.unallocated >= Rp50.000`):
   - Porsi: 50% jika kondisi `aman`, 30% jika bukan.
   - Dibulatkan ke bawah kelipatan Rp50.000, minimal Rp50.000.
   - Jika belum ada plan tujuan `darurat` dan biaya tetap > 0:
     - target dana darurat = 6 bulan biaya tetap jika ada tanggungan, 3 bulan jika tidak;
     - dibulatkan ke atas kelipatan Rp100.000;
     - tawarkan plan "Dana Darurat".
   - Selain itu tawarkan "Buat rencana" untuk tujuan lain.
5. Aksi dapat membuka form Plan dengan `PlanPrefill` atau form setor dengan `depositPlanId`.

### 8.12 Umpan balik

- Teks wajib; rating 1–5 opsional.
- Sentimen dianalisis (`positif`, `netral`, `negatif`) dan **tidak ditampilkan ke pengguna**.
- Jika analisis gagal, umpan balik tetap tersimpan dengan `sentiment = null`.
- Ringkasan untuk tim pengembang: total, jumlah per label, jumlah tanpa label, rata-rata rating.
- Ekspor CSV: satu baris per umpan balik, teks dikutip dengan benar.

### 8.13 Format angka

Gunakan util `lib/utils/rupiah.dart`, jangan menambah `intl`.

- `formatRupiah`: `Rp 1.500.000`; negatif `-Rp 1.500`.
- `formatNumber`: titik ribuan tanpa "Rp".
- `parseRupiah` / `RupiahInputFormatter`: input pengguna.
- Persentase kategori memakai `sharesInTenths` / `formatTenths` agar jumlah selalu tepat 100,0%.

---

## 9. Requirement fungsional

Prioritas: **P0** wajib, **P1** penting, **P2** menyusul.

### 9.1 Autentikasi

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| AUTH-01 | Login email/password dengan pesan error Indonesia. | ✅ | P0 |
| AUTH-02 | Registrasi akun baru; email duplikat ditolak. | ✅ | P0 |
| AUTH-03 | Google Sign-In; email yang sudah terdaftar ditolak agar akun tidak tercampur. | ◐ | P1 |
| AUTH-04 | Akun baru diarahkan ke Setup, akun lama ke Beranda (`LG_002`). | ✅ | P0 |
| AUTH-05 | Logout kembali ke Login. | ✅ | P0 |
| AUTH-06 | Backend memverifikasi `idToken` Google dan menerbitkan sesi. | ○ | P1 |
| AUTH-07 | Access token + refresh token; sesi bertahan setelah restart. | ○ | P1 |

### 9.2 Ruang dan keanggotaan

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| SPACE-01 | Setiap akun punya ruang pribadi. | ◐ | P0 |
| SPACE-02 | Daftar ruang yang bisa diakses dan pemilih ruang aktif. | ○ | P0 |
| SPACE-03 | Peran mengikuti ruang aktif, bukan global. | ○ | P0 |
| SPACE-04 | Pindah ruang memuat ulang seluruh data ruang. | ○ | P0 |
| SPACE-05 | Semua data uang dikunci ke `space_id`, bukan email login. | ✅ | P0 |
| SPACE-06 | Satu akun boleh bergabung ke beberapa ruang. | ○ | P1 |
| SPACE-07 | Keluar/dihapus dari ruang tidak menghapus ruang pribadi atau keanggotaan lain. | ○ | P1 |
| SPACE-08 | Backend menolak akses ke ruang yang bukan milik/anggota user. | ○ | P0 |

### 9.3 Keuangan dan batas

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| FIN-01 | Form Pengaturan Awal dengan field di §8.1; tidak meminta buat keluarga (`SET_003`). | ✅ | P0 |
| FIN-02 | Hitung `sisa`, `pengeluaranTetap`, dan `batas` sesuai §8.1. | ✅ | P0 |
| FIN-03 | Kepala dapat menyunting setup; Pasangan dan Anak tidak. | ✅ | P0 |
| FIN-04 | Validasi gaji kosong, huruf, dan negatif (`SET_013`). | ✅ | P0 |
| FIN-05 | Setup tersimpan per ruang dan bertahan setelah restart (target backend). | ○ | P0 |
| FIN-06 | Tampilkan peringatan jika `sisa` negatif. | ✅ | P1 |

### 9.4 Transaksi

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| TX-01 | Input manual: nama, nominal, kategori, tanggal, catatan. | ✅ | P0 |
| TX-02 | Scan struk sebagai jalur alternatif. | ◐ | P0 |
| TX-03 | Kategori diusulkan otomatis dan bisa diubah. | ✅ | P0 |
| TX-04 | Hapus transaksi dari riwayat. | ✅ | P0 |
| TX-05 | Riwayat diurutkan terbaru; tanggal sama, yang terakhir dicatat di atas. | ✅ | P0 |
| TX-06 | Transaksi Anak ditandai `isPersonal` dan hanya mengurangi jatah. | ✅ | P0 |
| TX-07 | Transaksi pribadi tidak masuk total/analisis/batas keluarga. | ✅ | P0 |
| TX-08 | Hanya transaksi bulan berjalan yang dihitung untuk batas dan analisis. | ✅ | P0 |
| TX-09 | Simpan struk hanya sekali setelah konfirmasi (`TRX_006`, `TRX_016`). | ✅ | P0 |
| TX-10 | Harga kosong/negatif ditolak (`TRX_015`). | ✅ | P0 |

### 9.5 Analisis

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| ANL-01 | Donat kategori dengan jumlah persen tepat 100,0% (`ANL_007`). | ✅ | P0 |
| ANL-02 | Status pemakaian dengan ambang 70/90/100 (`ANL_017`). | ✅ | P0 |
| ANL-03 | Rincian pengeluaran per pencatat. | ✅ | P1 |
| ANL-04 | Label kelas kondisi untuk Kepala/Pasangan di Beranda dan Analisis. | ○ | P1 |
| ANL-05 | Analisis Anak hanya jatah dan transaksi pribadi. | ✅ | P0 |
| ANL-06 | Tautan dari Analisis ke Plan memindahkan tab. | ✅ | P1 |

### 9.6 Plan

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| PLN-01 | Daftar plan dengan progres dan status. | ✅ | P0 |
| PLN-02 | Tambah plan: tujuan, nama, target, jangka waktu. | ✅ | P0 |
| PLN-03 | Setor ke plan dan catat riwayat setoran. | ✅ | P0 |
| PLN-04 | Hapus setoran. | ✅ | P1 |
| PLN-05 | Hitung `monthlySaving`, `monthlyNeed`, `progress`, `remaining`. | ✅ | P0 |
| PLN-06 | Peringatan jika kebutuhan bulanan melebihi uang tersedia. | ✅ | P1 |
| PLN-07 | Saran menabung sesuai §8.11. | ✅ | P1 |
| PLN-08 | Plan dan setoran bertahan setelah restart (target backend). | ○ | P0 |

### 9.7 Pemasukan tambahan

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| INC-01 | Catat pemasukan dengan sumber, nominal, tanggal, catatan. | ✅ | P1 |
| INC-02 | Pengguna menentukan porsi yang menambah batas belanja. | ✅ | P1 |
| INC-03 | Hanya porsi tersebut yang masuk `BudgetSnapshot.extra`. | ✅ | P1 |
| INC-04 | Pemasukan bertahan setelah restart (target backend). | ○ | P1 |

### 9.8 Notifikasi

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| NOTIF-01 | Susun notifikasi dari kondisi keuangan terkini. | ✅ | P1 |
| NOTIF-02 | Aturan pemicu sesuai §8.10. | ✅ | P1 |
| NOTIF-03 | Tandai dibaca per ruang; status bertahan selama sesi. | ✅ | P1 |
| NOTIF-04 | Ketuk notifikasi membuka tab Analisis atau Plan. | ✅ | P1 |
| NOTIF-05 | Status baca disimpan backend per user per ruang. | ○ | P2 |
| NOTIF-06 | Notifikasi push OS. | ○ | Non-tujuan |

### 9.9 Keluarga

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| FAM-01 | Kepala membuat kode `SMART-xxxxx` berlaku 7 hari (`INV_004`). | ✅ | P0 |
| FAM-02 | Anggota bergabung dengan kode; kode sekali pakai. | ✅ | P0 |
| FAM-03 | Kode salah, kedaluwarsa, dan sudah bergabung ditangani (`INV_014`). | ✅ | P0 |
| FAM-04 | Data ruang pribadi tidak ikut saat bergabung (`GAB_021`). | ✅ | P0 |
| FAM-05 | Kepala mengubah peran anggota (`ROL_010`). | ✅ | P0 |
| FAM-06 | Kepala mengatur jatah Anak (`ROL_020`). | ✅ | P0 |
| FAM-07 | Kepala memantau jatah dan riwayat Anak (`ROL_020`). | ✅ | P0 |
| FAM-08 | Kepala menghapus anggota; anggota kembali ke ruang pribadi. | ✅ | P1 |
| FAM-09 | Undangan bisa dibatalkan (`RUA_019`). | ✅ | P1 |
| FAM-10 | Satu akun bisa menjadi anggota beberapa ruang. | ○ | P1 |
| FAM-11 | Semua aksi kelola divalidasi backend berdasarkan peran di ruang itu. | ○ | P0 |

### 9.10 Umpan balik

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| FB-01 | Kirim teks wajib dan rating opsional 1–5. | ✅ | P1 |
| FB-02 | Analisis sentimen tersembunyi dari pengguna. | ✅ | P1 |
| FB-03 | Kegagalan sentimen tidak menggagalkan penyimpanan. | ✅ | P1 |
| FB-04 | Ringkasan dan ekspor CSV untuk tim pengembang. | ✅ | P2 |
| FB-05 | Umpan balik tersimpan di backend. | ○ | P2 |

### 9.11 Model dan OCR

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| ML-01 | Klasifikasi kondisi keuangan lewat API, fallback aturan. | ○ | P1 |
| ML-02 | Klasifikasi kategori barang lewat API, fallback Sekunder. | ○ | P1 |
| ML-03 | Analisis sentimen lewat API, gagal → `null`. | ○ | P2 |
| ML-04 | Rekomendasi porsi lewat API, fallback pembagian aturan. | ○ | P1 |
| OCR-01 | Scan struk dari kamera dan galeri. | ○ | P1 |
| OCR-02 | OCR gagal → pesan Indonesia, tanpa transaksi, arahkan manual. | ○ | P1 |

### 9.12 UI dan aksesibilitas

| ID | Requirement | Status | Prioritas |
|---|---|---|---|
| UI-01 | Layout maksimal 430 px, aman di 360 px tanpa overflow. | ◐ | P0 |
| UI-02 | Format rupiah konsisten di semua layar. | ✅ | P0 |
| UI-03 | Tab dan menu mengikuti peran. | ✅ | P0 |
| UI-04 | Label kondisi hanya untuk dewasa di Beranda dan Analisis. | ○ | P1 |
| UI-05 | Teks dan tombol tetap terbaca pada text scale 1.0–1.3. | ◐ | P2 |
| UI-06 | Pesan error dalam bahasa Indonesia dan bisa ditindaklanjuti. | ✅ | P1 |

---

## 10. Requirement non-fungsional

### 10.1 Keamanan

- Password disimpan sebagai hash (Argon2id atau bcrypt). Data seed plaintext sekarang tidak boleh dibawa ke produksi.
- `idToken` Google diverifikasi di server, termasuk audience dan masa berlaku.
- Setiap endpoint ruang memeriksa keanggotaan dan peran. Jangan mengandalkan `Session.role` di klien.
- Anak tidak boleh menerima data setup keuangan, total keluarga, plan, daftar anggota, atau kelas kondisi dari API.
- Rate limit untuk login, registrasi, dan percobaan kode undangan.
- Kode undangan cukup acak dan tidak dapat ditebak; jangan pernah mengembalikan kode milik ruang lain.
- Jangan mencatat nominal, teks umpan balik, atau token ke log produksi.

### 10.2 Privasi

- Label sentimen dan ringkasan umpan balik hanya untuk tim pengembang.
- Data anak (jatah dan transaksi pribadi) hanya untuk Anak tersebut dan Kepala ruang.
- Tidak ada iklan atau pembagian data ke pihak ketiga.

### 10.3 Kinerja

Target awal, bukan SLA:

- Respons API daftar (≤ 500 baris) p95 ≤ 500 ms.
- Layar utama tampil < 2 detik pada perangkat menengah dengan jaringan normal.
- Aksi simpan memberi umpan balik < 300 ms; operasi jaringan menampilkan indikator.
- Hindari perhitungan berat di `build`; hitung sekali per perubahan data.

### 10.4 Keandalan dan offline

- Target persistensi bersifat **online-only** pada fase backend pertama.
- Jika API gagal, tampilkan pesan Indonesia dan data terakhir yang sudah dimuat di memori.
- Tulis yang gagal tidak diantrekan otomatis pada fase ini; pengguna diberi tahu dan dapat mencoba lagi.
- Fallback ML/OCR wajib tersedia agar alur utama tidak berhenti.
- Simpan transaksi harus idempoten terhadap double-tap (nonaktifkan tombol saat proses, atau idempotency key).

### 10.5 Integritas data

- Uang disimpan sebagai integer rupiah (`BIGINT` di PostgreSQL), bukan float.
- Tanggal transaksi disimpan sebagai tanggal; waktu pembuatan sebagai UTC.
- Penghapusan anggota tidak menghapus data ruang.
- Penghapusan transaksi/plan harus konsisten dengan total dan batas yang dihitung ulang.

### 10.6 Lokalisasi dan desain

- Bahasa Indonesia untuk semua copy pengguna dan pesan error.
- Format `Rp 1.500.000`, pemisah ribuan titik.
- Font Plus Jakarta Sans, Material 3, palet `lib/theme/app_colors.dart`.
- Konten memakai `AppBackground` dan `ConstrainedBox(maxWidth: 430)`.
- Navigasi imperatif; belum ada router atau paket state management.

### 10.7 Observability

- Log error API dengan `request_id`, tanpa data sensitif.
- Metrik dasar: login berhasil/gagal, panggilan ML/OCR, fallback yang terpakai.
- Belum ada integrasi monitoring di kode sekarang.

---

## 11. Arsitektur target

### 11.1 Prinsip

1. Layar tidak tahu HTTP. Layar tetap memanggil repository dan service.
2. Repository di `lib/data` berubah dari `ChangeNotifier` berisi memori menjadi klien API yang juga `ChangeNotifier`.
3. Service ML/OCR tetap punya `instance` statis yang bisa diganti. Implementasi API baru tidak mengubah layar.
4. Semua data uang memakai `space_id` ruang aktif.
5. Kegagalan layanan eksternal selalu punya fallback yang aman.

### 11.2 Komponen

| Lapisan | Sekarang | Target |
|---|---|---|
| UI | Flutter screens + widgets | Tetap |
| State | Singleton `ChangeNotifier` | Tetap, dengan cache data per ruang |
| Data | Map di memori | Klien HTTP ke NestJS |
| Backend | — | NestJS REST |
| Database | — | PostgreSQL |
| Auth | Dummy + Google client | JWT + verifikasi Google |
| ML | Aturan kata kunci/rule-based | Layanan model via NestJS |
| OCR | Dummy 800 ms | Kamera/galeri + layanan OCR |

### 11.3 Model data PostgreSQL (usulan)

| Tabel | Kolom utama |
|---|---|
| `users` | `id uuid`, `name`, `email unique`, `password_hash nullable`, `google_sub nullable`, `last_active_space_id nullable`, `created_at` |
| `spaces` | `id uuid`, `owner_user_id`, `name`, `created_at` |
| `memberships` | `id uuid`, `space_id`, `user_id`, `role`, `allowance bigint default 0`, `joined_at`, unique(`space_id`,`user_id`) |
| `invites` | `id uuid`, `space_id`, `code unique`, `role`, `created_by`, `created_at`, `expires_at`, `used_at nullable` |
| `finance_setups` | `space_id pk`, `gaji`, `kebutuhan`, `cicilan`, `tabungan`, `tagihan_lain`, `housing`, `anggota`, `anak_sekolah`, `sekunder_percent`, `updated_at` |
| `transactions` | `id uuid`, `space_id`, `author_user_id`, `name`, `amount bigint`, `kategori`, `date`, `note`, `is_personal`, `created_at` |
| `plans` | `id uuid`, `space_id`, `goal`, `name`, `target_amount bigint`, `years`, `start_date`, `created_at` |
| `plan_deposits` | `id uuid`, `plan_id`, `amount bigint`, `date`, `note`, `created_at` |
| `incomes` | `id uuid`, `space_id`, `amount bigint`, `source`, `date`, `note`, `spending_allocation bigint`, `created_at` |
| `notification_reads` | `space_id`, `user_id`, `notification_key`, `read_at`, primary key gabungan |
| `feedback` | `id uuid`, `space_id`, `author_user_id`, `text`, `rating nullable`, `sentiment_label nullable`, `sentiment_score nullable`, `created_at` |

Indeks minimal: `transactions(space_id, date)`, `transactions(space_id, author_user_id)`, `plans(space_id)`, `memberships(user_id)`, `invites(code)`, `incomes(space_id, date)`.

### 11.4 Kontrak API (usulan)

Semua endpoint kecuali auth memerlukan `Authorization: Bearer <token>`. Semua path ruang memeriksa keanggotaan.

| Method | Path | Fungsi |
|---|---|---|
| POST | `/auth/register` | Registrasi |
| POST | `/auth/login` | Login email/password |
| POST | `/auth/google` | Verifikasi `idToken` |
| POST | `/auth/refresh` | Perbarui access token |
| GET | `/me` | Profil dan ruang terakhir |
| GET | `/me/spaces` | Daftar ruang + peran |
| POST | `/spaces/join` | Gabung dengan kode |
| POST | `/spaces/:id/leave` | Keluar dari ruang (bukan pemilik) |
| GET | `/spaces/:id/members` | Daftar anggota + jatah |
| POST | `/spaces/:id/invites` | Buat kode |
| DELETE | `/spaces/:id/invites/:inviteId` | Batalkan kode |
| PATCH | `/spaces/:id/members/:userId` | Ubah peran |
| PUT | `/spaces/:id/members/:userId/allowance` | Atur jatah |
| DELETE | `/spaces/:id/members/:userId` | Hapus anggota |
| GET | `/spaces/:id/finance` | Setup keuangan |
| PUT | `/spaces/:id/finance` | Simpan setup (Kepala) |
| GET | `/spaces/:id/transactions?month=&member=` | Daftar transaksi |
| POST | `/spaces/:id/transactions` | Catat transaksi |
| DELETE | `/spaces/:id/transactions/:txId` | Hapus transaksi |
| GET | `/spaces/:id/plans` | Daftar plan |
| POST | `/spaces/:id/plans` | Tambah plan |
| POST | `/spaces/:id/plans/:planId/deposits` | Setor |
| DELETE | `/spaces/:id/plans/:planId/deposits/:depositId` | Hapus setoran |
| GET | `/spaces/:id/incomes` | Daftar pemasukan |
| POST | `/spaces/:id/incomes` | Tambah pemasukan |
| GET | `/spaces/:id/notification-reads` | ID notifikasi yang sudah dibaca |
| PUT | `/spaces/:id/notification-reads` | Tandai dibaca |
| POST | `/spaces/:id/feedback` | Kirim umpan balik |
| GET | `/feedback/summary` | Ringkasan internal (khusus tim) |
| POST | `/ml/financial-condition` | Klasifikasi kondisi |
| POST | `/ml/category` | Klasifikasi kategori |
| POST | `/ml/sentiment` | Analisis sentimen |
| POST | `/receipts/scan` | OCR gambar struk |

Kontrak error: `{ "code": "...", "message": "..." }` dengan pesan Indonesia. Status: 400, 401, 403, 404, 409, 422, 429, 500.

### 11.5 Fallback

| Layanan | Gagal → |
|---|---|
| `RecommendationService` | `DefaultRecommendationService` (porsi aturan) |
| `FinancialClassifier` | `RuleBasedFinancialClassifier` |
| `CategoryService` | `Sekunder` |
| `SentimentService` | `null`, umpan balik tetap tersimpan |
| `ReceiptService` | `ReceiptUnreadable`, arahkan ke input manual |
| API repository | Pesan error + data terakhir di memori; tulis tidak diantrekan |

---

## 12. Status as-is vs target

| Area | Sekarang | Target |
|---|---|---|
| Penyimpanan | Memori; restart menghapus data | PostgreSQL via NestJS |
| Auth | Dummy, password plaintext, Google client | Hash password, JWT, verifikasi Google |
| Ruang | Satu membership per email | Ruang pribadi + banyak keanggotaan |
| Kelas kondisi | Tersembunyi | Terlihat Kepala/Pasangan di Beranda + Analisis |
| OCR | Dummy 800 ms | Kamera + galeri + OCR |
| ML | Aturan kata kunci | Model via API + fallback |
| Notifikasi | Dihitung klien, baca di memori | Dihitung klien, baca di server |
| Offline | Tidak relevan | Online-only, data terakhir di memori |
| Umpan balik | Memori | Backend |
| Uji | Baseline merah | Hijau sebelum fitur target |

---

## 13. Acceptance criteria

### 13.1 Yang sudah dikunci tes

| ID | Kriteria | Sumber |
|---|---|---|
| `LG_002` | Akun lama masuk Beranda; akun baru ke Pengaturan Awal. | `test/widget_test.dart`, `login_screen.dart` |
| `SET_003` | Pengaturan Awal tidak meminta membuat keluarga. | `test/setup_test.dart` |
| `SET_013` | Gaji kosong, huruf, dan negatif ditolak. | `test/setup_test.dart` |
| `TRX_005` | Layar menampilkan pilihan manual dan scan struk. | `test/transaction_test.dart` |
| `TRX_006` | Struk terbaca dikonfirmasi lalu disimpan satu kali. | `test/transaction_test.dart` |
| `TRX_015` | Harga kosong dan negatif ditolak. | `test/transaction_test.dart` |
| `TRX_016` | Struk buram menampilkan pesan dan opsi manual. | `test/transaction_test.dart` |
| `KTG_008` | Contoh barang mendapat kategori benar; tak dikenal → Sekunder. | `test/transaction_test.dart` |
| `ANL_007` | Jumlah persen kategori tepat 100,0%. | `test/analysis_test.dart` |
| `ANL_017` | Ambang 70/90/100 berubah sesuai pemakaian. | `test/analysis_test.dart` |
| `PLN_009` | Pembulatan tabungan bulanan benar (Rp833.333). | `test/plan_test.dart` |
| `INV_004` | Kode `SMART-xxxxx`, 7 hari, sekali pakai. | `test/family_test.dart` |
| `INV_014` | Kode salah, kedaluwarsa, sudah bergabung, dan hapus anggota. | `test/family_test.dart` |
| `GAB_021` | Data pribadi tidak ikut pindah dan kembali utuh. | `test/family_test.dart` |
| `ROL_010` | Anak 4 menu; Pasangan tidak kelola; ubah peran Anak → Pasangan. | `test/family_test.dart` |
| `ROL_020` | Jatah, pantau Anak, dan transaksi Anak tidak memotong batas keluarga. | `test/family_test.dart` |
| `RUA_019` | Undangan opsional dan bisa dibatalkan. | `test/family_test.dart` |

### 13.2 Acceptance baru untuk target

| ID | Kriteria |
|---|---|
| `SPACE_001` | Login menampilkan ruang aktif terakhir; jika tidak ada, ruang pribadi. |
| `SPACE_002` | Pindah ruang mengganti data keuangan, transaksi, plan, dan peran/tab. |
| `SPACE_003` | Menghapus keanggotaan ruang A tidak memengaruhi ruang B atau ruang pribadi. |
| `SPACE_004` | Request ke ruang yang bukan hak user ditolak 403. |
| `COND_001` | Label "Beban berlebih" muncul untuk `overleveraged` di Beranda dan Analisis dewasa. |
| `COND_002` | Label kondisi tidak muncul di layar Anak dan tidak dikirim API ke Anak. |
| `COND_003` | Kelas `cukup` muncul untuk seed Ilyas (biaya tetap 68,75%). |
| `API_001` | Restart aplikasi tidak menghapus data yang sudah disimpan. |
| `API_002` | API gagal saat muat → pesan Indonesia + data terakhir, tanpa crash. |
| `OCR_001` | Kamera dan galeri sama-sama bisa menghasilkan `ReceiptItem`. |
| `OCR_002` | OCR gagal tidak membuat transaksi. |
| `ML_001` | Model gagal → porsi aturan, aplikasi tetap berjalan. |

---

## 14. Risiko dan utang teknis

| ID | Risiko | Dampak | Mitigasi |
|---|---|---|---|
| R1 | Baseline tes sudah merah: fixture `Plan` tanpa `startDate` di `test/notification_test.dart` dan `test/plan_test.dart`. | Sulit membedakan regresi baru. | Perbaiki fixture lebih dulu (Fase 0). |
| R2 | Banyak tes memakai email seed lama `ilyas@example.com`, sedangkan seed `ilyas@gmail.com`. | Tes gagal karena data, bukan fitur. | Samakan email seed di tes. |
| R3 | `CategorySelector` overflow horizontal di 360 px. | UI rusak di perangkat kecil. | Perbaiki layout dan tambah tes ukuran. |
| R4 | `Session.spaceId` dipanggil langsung di banyak layar (Home, Transaction, Plan, Analysis, Family, Notification, Child, Income, Receipt, Setup, History). | Multi-ruang memecah semua layar jika tidak disentralkan. | Perkenalkan `SpaceSession`/pemilih ruang; ganti satu per satu; tes per layar. |
| R5 | Indeks tab hard-code dan `actionTab` 2/3. | Salah navigasi saat tab berubah. | Ubah `MainShell`, layar, service, dan tes bersamaan. |
| R6 | `Plan.status` selalu `onTrack` saat plan baru (`elapsed = 0`, `ideal = 0`). | Status tidak informatif di awal. | Putuskan apakah akan dipertahankan; jika diubah, perbarui tes. |
| R7 | Email tak dikenal default `kepala`. | Celah hak jika dibawa ke backend. | Backend wajib menolak user tanpa membership; fallback hanya untuk klien. |
| R8 | Menampilkan kelas kondisi bertentangan dengan komentar dan tes yang mengunci ketiadaan label. | Tes lama gagal atau fitur tidak teruji. | Ubah komentar, tambah `showCondition`, perbarui tes. |
| R9 | Multi-ruang melonggarkan `isMember`/`_hasMembers`. | Tes lama `alreadyMember` gagal. | Definisikan ulang arti `alreadyMember` per ruang; perbarui tes. |
| R10 | Notifikasi dihitung klien, status baca di server. | ID tidak stabil → status baca hilang. | Kunci format ID per bulan/kondisi; uji pergantian bulan. |
| R11 | Bulan berjalan memakai waktu perangkat. | Selisih di batas bulan/zona waktu. | Tetapkan WIB untuk backend; uji transaksi 23:59 dan 00:01. |
| R12 | Online-only membuat aplikasi tidak bisa dipakai tanpa jaringan. | Pengalaman pengguna buruk saat sinyal lemah. | Tampilkan pesan jelas; cache offline menjadi fase berikutnya. |
| R13 | Password plaintext di data seed. | Tidak aman jika dibawa ke produksi. | Hash saat migrasi; jangan seed plaintext di server. |
| R14 | OCR menyimpan gambar struk. | Risiko privasi. | Simpan sementara, hapus setelah diproses; jangan tampilkan ke pihak lain. |
| R15 | `dart format` seluruh repo akan mengubah ~39 file. | Diff besar dan konflik. | Format hanya file yang disentuh. |

---

## 15. Fase rilis

| Fase | Isi | Hasil |
|---|---|---|
| **0. Higiene baseline** | Perbaiki fixture `startDate`, email seed tes, overflow `CategorySelector`. | `flutter analyze` dan `flutter test` hijau. |
| **1. Label kondisi dewasa** | `FinancialConditionX.label`, `showCondition` di kartu insight, tampil di Beranda + Analisis dewasa. | Fitur kecil, tanpa backend; tes baru `COND_001`–`COND_003`. |
| **2. Fondasi backend** | NestJS + PostgreSQL; auth (termasuk Google), ruang, keuangan, transaksi, plan, pemasukan, keluarga, umpan balik, status baca. Repository menjadi klien API. | Data bertahan; `API_001`, `API_002`. |
| **3. Multi-ruang** | Pemilih ruang, ruang pribadi, keanggotaan ganda, peran per ruang, otorisasi server. | `SPACE_001`–`SPACE_004`, `FAM-10`, `FAM-11`. |
| **4. OCR** | Kamera + galeri, unggah ke layanan OCR, konfirmasi item. | `OCR_001`, `OCR_002`. |
| **5. Model ML** | Klasifikasi kondisi, kategori, sentimen, rekomendasi lewat API. | `ML_001`, fallback teruji. |

Fase 1 dapat dikerjakan paralel dengan Fase 2 karena tidak bergantung backend. Fase 3 bergantung pada Fase 2. Fase 4 dan 5 bergantung pada kontrak API di Fase 2.

---

## 16. Asumsi dan keputusan terbuka

| ID | Asumsi/keputusan | Dampak | Usulan |
|---|---|---|---|
| A1 | Login memakai `last_active_space_id`; jika kosong, ruang pribadi. | Menentukan layar pertama tiap akun. | Setujui. Seed Siti/Andi diarahkan ke ruang Ilyas agar demo jatah tetap terlihat. |
| A2 | Ruang pribadi otomatis dibuat saat registrasi. | Semua akun punya tempat data sendiri. | Setujui. |
| A3 | Akun Anak yang punya ruang pribadi menjadi Kepala di ruang itu dan melihat UI dewasa. | Bisa membingungkan anak. | Konfirmasi; alternatif: sembunyikan tab dewasa untuk akun yang pernah menjadi Anak, atau pisahkan mode anak. |
| A4 | Nama ruang memakai nama tampilan pemilik. | Label di pemilih ruang. | Setujui untuk versi awal; nama kustom menyusul. |
| A5 | Pasangan boleh membuat Plan, mencatat pemasukan, dan mencatat transaksi, tetapi tidak menyunting setup atau mengelola anggota. | Matriks izin. | Setujui; sesuaikan jika produk ingin Pasangan hanya membaca. |
| A6 | Umpan balik ringkasan hanya untuk tim pengembang, tanpa peran admin di aplikasi. | Akses internal. | Buat endpoint terpisah dengan kunci internal; jangan tampilkan di app pengguna. |
| A7 | Penghapusan akun dan retensi data belum masuk scope. | Kepatuhan privasi. | Tentukan sebelum rilis publik. |
| A8 | Belum ada notifikasi push, mata uang lain, atau multi-bahasa. | Scope tetap kecil. | Tetap non-tujuan sampai ada kebutuhan. |
| A9 | Backend menyimpan nominal sebagai `BIGINT` rupiah, bukan desimal. | Menghindari pembulatan float. | Setujui. |
| A10 | Plan tidak bisa dihapus, hanya setoran yang bisa dihapus. | Data plan menumpuk. | Konfirmasi apakah perlu hapus/arsip plan. |

---

## Lampiran A — Akun seed

Password semua akun: `Keluarga123`.

| Email | Nama | Peran | Catatan |
|---|---|---|---|
| `ilyas@gmail.com` | Ilyas | Kepala | Punya setup, transaksi, dan 3 Plan. |
| `siti.santoso@example.com` | Siti Santoso | Pasangan | Anggota ruang Ilyas. |
| `gusti@gmail.com` | Andi Santoso | Anak | Jatah Rp1.000.000; transaksi pribadi Rp450.000. |

Data keuangan Ilyas: gaji Rp8.000.000; kebutuhan Rp4.000.000; cicilan Rp1.500.000; sisa Rp2.500.000; alokasi Plan Rp1.000.000; batas Rp1.500.000.

Plan seed:

| Plan | Target | Tahun | Setoran | Kebutuhan/bulan |
|---|---|---|---|---|
| Kuliah Anak | Rp38.000.000 | 10 | Rp10.000.000 | Rp350.000 |
| Dana Darurat | Rp18.000.000 | 2 | Rp10.800.000 | Rp400.000 |
| Liburan Keluarga | Rp9.000.000 | 1 | Rp7.500.000 | Rp250.000 |

---

## Lampiran B — Istilah

| Istilah | Arti |
|---|---|
| **Ruang (space)** | Wadah data satu keluarga; pemiliknya Kepala. |
| **Ruang pribadi** | Ruang otomatis milik setiap akun. |
| **Batas belanja** | Uang bulanan untuk Sekunder + Tersier setelah kebutuhan tetap dan alokasi Plan. |
| **Primer** | Kebutuhan pokok; di luar batas belanja keinginan. |
| **Sekunder** | Kebutuhan pendukung/keinginan ringan. |
| **Tersier** | Keinginan/premium. |
| **Jatah** | Batas belanja pribadi Anak. |
| **Plan** | Target tabungan jangka panjang dengan setoran. |
| **Seam** | Titik sambung layanan yang bisa diganti implementasinya tanpa mengubah layar. |
