# EYS (Eğitim Yönetim Sistemi)

EYS, eğitim kurumlarının, öğretmenlerin ve öğrencilerin tüm süreçlerini tek bir platformdan, kesintisiz ve hızlı bir şekilde yönetmelerini sağlayan yeni nesil bir mobil ve web uygulamasıdır. 

## Proje Yapısı
Bu depo (repository) tüm proje bileşenlerini tek bir çatı altında toplamaktadır (Monorepo yaklaşımı):

* `mobile/` - Flutter tabanlı iOS ve Android mobil uygulaması.
* `backend/` - ASP.NET Core API servisleri.
* `web/` - Web tabanlı yönetim paneli.
* `docs/` - Kapsamlı sistem mimarisi, API tasarımları ve proje dokümantasyonu.
* `design/` - UI/UX tasarımları, Figma referansları ve ikonlar.
* `scripts/` - Otomasyon ve veritabanı kurulum betikleri.

## Teknolojiler
* **Mobil:** Flutter, Dart, Riverpod, Isar, Dio
* **Backend:** ASP.NET Core, JWT Authentication
* **Mimari:** Clean Architecture, Feature-First Design, Multi-Tenant

## Dokümantasyon
Projenin analiz, mimari ve sistem tasarımı kararları `docs/` klasörü altında arşivlenmiştir. İncelemeye [01_PROJECT_CHARTER.md](docs/01_PROJECT_CHARTER.md) dosyasından başlayabilirsiniz.