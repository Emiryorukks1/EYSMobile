# EduPulse (EYS Mobil)

**EduPulse**, dershaneler, etüt merkezleri ve kurs kurumları için geliştirilmiş; **Öğrenci** ve **Akademisyen** portallarını tek bir Flutter uygulamasında birleştiren, canlı ASP.NET Core Web API bağlantılı mobil eğitim yönetim sistemidir.

> Uygulamanın tüm fonksiyonlarını kurum yetkililerine anlatan özet tanıtım broşürü: [EduPulse_Uygulama_Tanitim.pdf](docs/EduPulse_Uygulama_Tanitim.pdf)

---

## Öne Çıkan Özellikler

### Öğrenci Portalı
* **Ana Sayfa & Günlük Akış:** Son deneme neti ve önceki denemeye göre değişim farkı, kurum duyuruları ve gün bazlı ders programı.
* **Sınav Takvimi & Canlı Net Trend Grafiği:** Yaklaşan TYT/AYT denemeleri, katılım onayı, kronolojik net gelişim grafiği, en yüksek/ortalama net ve ders bazlı karne analizi.
* **Haftalık Yol Haritası:** Gün bazlı görev ekleme/düzenleme ve zorunlu Doğru / Yanlış / Boş girişiyle otomatik net hesaplayarak görev tamamlama.
* **Program, Birebir Etüt Talebi & Akademik Ajanda:** Haftalık ders programı, branş öğretmeni/tarih/saat seçerek birebir etüt oluşturma ve sınav/ödev/etütleri tek aylık takvimde görme.
* **Ödev & Yoklama:** Ödev tamamlama, devamlılık yüzdesi, kalan devamsızlık hakkı ve mazeret bildirimi.
* **Pomodoro & Edu AI Asistan:** Odak sayacı, çevrimdışı çalışma kaydı, 7 günlük çalışma grafiği ve yapay zekâ çalışma asistanı.
* **Harç & Taksit Bildirimleri:** Öğrenci bazlı izole taksit listesi, vadesi geçmiş ödeme uyarısı, vezne onay bildirimi ve dijital bilgi fişi.

### Akademisyen Portalı
* **Akademisyen Kontrol Paneli:** Günlük ders akışından doğrudan yoklama alma, ders defterine konu işleme ve kurum duyurusu yayınlama/silme.
* **Hızlı Dershane Yoklaması:** Sınıf ve ders seçimi, tek tıkla *"Tümünü Mevcut İşaretle"* ve öğrenci bazlı mazeret/not ekleme.
* **Sınav Analizi & Sınıf Sıralaması:** Sınıf ve deneme bazlı net sıralamaları ve öğrenci performans trendleri.
* **Koçluk & Risk Merkezi:** Mentor öğrenci listesi, risk filtreleri, öğrenci röntgeni, yol haritasına görev atama ve koçluk notu ekleme.
* **Program, Etüt Planlama & Ortak Ajanda:** Haftalık ders saati ekleme/silme, birebir etüt oluşturma/tamamlama ve aylık ortak ajanda.
* **AI Soru Üretici & Soru Bankası:** Yapay zekâ ile konu bazlı soru üretme ve kurumsal soru bankası yönetimi.

### Güvenlik ve Tema
* **Rol & Oturum Koruması:** Öğrenci/Akademisyen çapraz giriş engeli, JWT token doğrulaması ve 401 otomatik oturum sonlandırma.
* **Çok Katmanlı E-posta Doğrulaması:** Format, yazım hatası, geçici/sahte alan adı engeli ve canlı DNS MX kaydı kontrolü.
* **Açık & Koyu Tema:** Tüm ekranlarda anlık geçişli tam tema desteği.

---

## Proje Yapısı

```text
EYSMobile/
├── docs/                           # Mimari dokümanlar ve ürün tanıtım PDF'i
│   └── EduPulse_Uygulama_Tanitim.pdf
└── mobile/                         # Flutter mobil uygulaması (Android & iOS)
    ├── android/                    # Android yapılandırması (net.sametcakmak.edupulse)
    ├── ios/                        # iOS yapılandırması
    └── lib/
        ├── core/                   # ApiClient, Isar, SessionManager, Router, Theme, EmailValidator
        ├── features/               # Feature-first modüller (auth, dashboard, exams, attendance, ...)
        └── ui/                     # Ortak renk paleti ve tema yardımcıları
```

---

## Kurulum ve Çalıştırma

```bash
cd mobile
flutter pub get
flutter run
```

* Varsayılan canlı API adresi: `https://api.eys.sametcakmak.net/api`
* Farklı bir API adresiyle çalıştırmak için:
  ```bash
  flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5289/api
  ```
* Release derleme için `mobile/android/key.properties.example` dosyasını `key.properties` olarak kopyalayıp kendi imza anahtarınızı tanımlayın, ardından:
  ```bash
  flutter build appbundle --release
  ```

---

## Teknolojiler
* **Mobil:** Flutter, Dart, Riverpod, GoRouter, Dio, Isar
* **Sunucu:** ASP.NET Core Web API (HTTPS, JWT)
* **Mimari:** Feature-First Clean Architecture
