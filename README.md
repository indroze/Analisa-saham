# HMM Quant Scanner (Standalone Android APK)

Aplikasi analisa saham mandiri (standalone) berbasis **Hidden Markov Model (HMM)** untuk **Bursa Efek Indonesia (.JK)** dan **Bursa Global**, menggunakan API publik Yahoo Finance dan TradingView Chart.

## Cara Build Otomatis Tanpa Instal Android Studio (Gratis via GitHub Actions)
1. Buat repository baru di GitHub (gratis).
2. Ekstrak seluruh isi file ZIP ini dan upload ke repository tersebut.
3. Buka tab **Actions** di repository GitHub Anda -> pilih workflow **Build Standalone Android APK** -> klik **Run workflow**.
4. Tunggu sekitar 3-4 menit hingga proses selesai, lalu unduh file **`app-release.apk`** di bagian **Artifacts** di bawah halaman hasil build.

## Cara Build Lokal (Jika Sudah Terinstal Flutter SDK)
```bash
flutter create . --platforms=android
flutter pub get
flutter build apk --release
```
File APK hasil kompilasi akan berada di: `build/app/outputs/flutter-apk/app-release.apk`.
