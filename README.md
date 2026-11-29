# Project Cafe Mayra

Aplikasi **Cafe Mayra** terdiri dari 3 paket Flutter dalam satu monorepo:
- `Shared/cafe_mayra_core` — Model, kalkulator transaksi, repository Firestore & Firebase Auth.
- `Employees/cafe_mayra_pos` — Aplikasi Web Kasir (POS), Antrean Customer/Barista, Monitor ke-2, Laporan & HPP, Inventory, Promo, dan Manajemen Akun.
- `Customer/cafe_mayra` — Aplikasi Customer Android (Pemesanan, Promo, Status Antrean).

## Cara Restore & Menjalankan Setelah `git clone`

1. Clone repository:
   ```powershell
   git clone https://github.com/MAMBOOOOOOOO/Project-Cafe_Mayra.git
   cd Project-Cafe_Mayra
   ```

2. Ambil dependency untuk ketiga paket (urutan dimulai dari `Shared/cafe_mayra_core`):
   ```powershell
   cd Shared/cafe_mayra_core; flutter pub get
   cd ../../Employees/cafe_mayra_pos; flutter pub get
   cd ../../Customer/cafe_mayra; flutter pub get
   cd ../..
   ```

3. Verifikasi & jalankan:
   - **Web POS (`Employees/cafe_mayra_pos`):**
     ```powershell
     cd Employees/cafe_mayra_pos
     flutter run -d chrome
     ```
   - **Customer Android (`Customer/cafe_mayra`):**
     ```powershell
     cd Customer/cafe_mayra
     flutter run
     ```
   - **Deploy Firebase Hosting & Firestore Rules/Indexes:**
     ```powershell
     firebase deploy --project db-cafe-mayra
     ```
