# EYS (Eğitim Yönetim Sistemi) - Master Dokümantasyon

## 1. Ürün Vizyonu ve Yol Haritası (Day 1)
* **Ürün:** EYS, eğitim kurumları için çok kiracılı (multi-tenant) yapıya sahip, yeni nesil bir eğitim yönetim sistemidir[cite: 2].
* **Roadmap:** MVP -> Beta -> v1 -> v2 -> SaaS olarak planlanmıştır.
* **Hedef:** Okulların ve kursların yoklama, ödev, sınav ve ödeme gibi işlemlerini tek bir merkezden çevrimdışı destekli (offline mode) olarak yönetmesini sağlamak[cite: 2].

## 2. Kullanıcı Analizi ve Roller (Day 2)
Sistemde temel olarak özelleştirilmiş izin matrislerine (Permission Matrix) sahip şu roller bulunacaktır[cite: 2]:
* Süper Admin (Sistem Yöneticisi)
* Kurum Yöneticisi (Tenant Admin)
* Öğretmen (Teacher)
* Öğrenci (Student)

## 3. Sistem Mimarisi (Day 3)
* **Multi-Tenant (Çok Kiracılı):** Her kurumun verisi mantıksal olarak izole edilecektir[cite: 2].
* **Offline-Mode & Synchronization:** İnternet yokken işlemler yerel DB'ye kaydedilecek, bağlantı gelince sunucuyla senkronize edilecektir[cite: 2].
* **Lisanslama:** Kurumların kullanım sürelerini ve paketlerini yönetecek bir lisans sistemi (License System) olacaktır[cite: 2].

## 4. Veritabanı ve API Tasarımı (Day 4 & 5)
* **Veritabanı Kuralları:** Tüm tablolarda Audit (CreatedBy, ModifiedBy vb.) ve SoftDelete (IsDeleted) kullanılacaktır[cite: 2].
* **Temel API Endpoints:** Authentication, Students, Teachers, Attendance (Yoklama), Homework (Ödev), Exams (Sınavlar), Payments (Ödemeler)[cite: 2].
* **Güvenlik & Standartlar:** API iletişiminde JWT kullanılacak ve listelemelerde Pagination (Sayfalama) standart olacaktır[cite: 1, 2].

## 5. UI Sistem ve Klasör Yapısı (Day 6)
Ortak klasör yapısı tek bir monorepo içinde şu şekilde olacaktır[cite: 2]:
- `mobile/` (Flutter uygulaması)[cite: 2]
- `backend/` (ASP.NET Core API)[cite: 2]
- `web/` (Yönetim paneli)[cite: 2]
- `docs/` (Teknik dokümantasyon)[cite: 2]
- `design/` (Figma çıktıları)[cite: 2]
- `scripts/`[cite: 2]

## 6. Flutter Mimarisi ve ADR Kararları (Day 7)
Mobil uygulama geliştirilirken kesin olarak uyulacak teknik yığın ve mimari kararları şunlardır:
* **Mimari:** Feature First ve Clean Architecture yaklaşımları benimsenecektir (Repository, UseCase, DTO, Entity, Service katmanları).
* **State Management:** Durum yönetimi için Riverpod kullanılacaktır[cite: 1, 2].
* **Routing:** Sayfa yönlendirmeleri için GoRouter kullanılacaktır[cite: 1, 2].
* **Network:** API istekleri için Dio kullanılacaktır[cite: 1, 2].
* **Local DB:** Çevrimdışı mod ve yerel veri saklama için Isar tercih edilmiştir[cite: 1, 2].
* **Dependency Injection:** Bağımlılık enjeksiyonu için GetIt kullanılacaktır[cite: 1, 2].