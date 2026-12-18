import 'dart:convert';
import 'package:dio/dio.dart';

/// E-posta ve ad soyad doğrulama sonucu.
class EmailValidationResult {
  final bool isValid;
  final String? errorMessage;

  const EmailValidationResult.ok()
      : isValid = true,
        errorMessage = null;

  const EmailValidationResult.fail(String message)
      : isValid = false,
        errorMessage = message;
}

/// E-posta formatı, alan adı yazım hatası, kara liste ve canlı DNS MX doğrulayıcısı.
class EmailValidator {
  EmailValidator._();

  static final Dio _dnsDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
    ),
  );

  static const Map<String, String> _commonDomainTypos = {
    'gamil.com': 'gmail.com',
    'gmial.com': 'gmail.com',
    'gnail.com': 'gmail.com',
    'gmal.com': 'gmail.com',
    'gmaill.com': 'gmail.com',
    'gmail.co': 'gmail.com',
    'gmail.cm': 'gmail.com',
    'gmail.con': 'gmail.com',
    'gmail.comm': 'gmail.com',
    'hotmal.com': 'hotmail.com',
    'hotnail.com': 'hotmail.com',
    'hotmial.com': 'hotmail.com',
    'hotmail.con': 'hotmail.com',
    'outlok.com': 'outlook.com',
    'outllok.com': 'outlook.com',
    'outlook.con': 'outlook.com',
    'iclod.com': 'icloud.com',
    'icoud.com': 'icloud.com',
    'yaho.com': 'yahoo.com',
    'yahooo.com': 'yahoo.com',
    'yandex.co': 'yandex.com',
  };

  static const Set<String> _blockedDomains = {
    'example.com',
    'example.org',
    'example.net',
    'test.com',
    'test.org',
    'test.net',
    'fake.com',
    'sahte.com',
    'deneme.com',
    'abc.com',
    'asdf.com',
    'asd.com',
    'qwe.com',
    'olmayan.com',
    'none.com',
    'invalid.com',
    'localhost',
    'local.domain',
    'mailinator.com',
    'yopmail.com',
    'tempmail.com',
    'temp-mail.org',
    '10minutemail.com',
    'guerrillamail.com',
    'throwawaymail.com',
    'sharklasers.com',
    'trashmail.com',
    'dispostable.com',
    'getnada.com',
    'mohmal.com',
    'maildrop.cc',
  };

  /// Ad ve soyadın en az iki geçerli kelimeden oluşmasını ve rakam/@ içermemesini doğrular.
  static EmailValidationResult validateFullName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      return const EmailValidationResult.fail('Ad Soyad boş bırakılamaz.');
    }

    if (trimmed.contains('@') || RegExp(r'[0-9]').hasMatch(trimmed)) {
      return const EmailValidationResult.fail(
        'Ad Soyad alanında rakam veya @ işareti bulunamaz.',
      );
    }

    final parts = trimmed.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length < 2) {
      return const EmailValidationResult.fail(
        'Lütfen Ad ve Soyadınızı en az iki kelime olarak girin (Örn: Emirhan Yörük).',
      );
    }

    for (final part in parts) {
      if (part.length < 2) {
        return const EmailValidationResult.fail(
          'Ad ve soyad bölümlerinin her biri en az 2 karakter olmalıdır.',
        );
      }
    }

    return const EmailValidationResult.ok();
  }

  /// Katman 1: Sıkı format, Türkçe karakter, yazım hatası ve geçici/sahte alan adı kontrolü.
  static EmailValidationResult validateFormat(String rawEmail) {
    final trimmed = rawEmail.trim();
    if (trimmed.isEmpty) {
      return const EmailValidationResult.fail('E-posta adresi boş bırakılamaz.');
    }

    if (RegExp(r'\s').hasMatch(trimmed)) {
      return const EmailValidationResult.fail('E-posta adresi boşluk içeremez.');
    }

    if (RegExp(r'[çğıöşüÇĞİÖŞÜ]').hasMatch(trimmed)) {
      return const EmailValidationResult.fail(
        'E-posta adresinde Türkçe karakter (ç, ğ, ı, ö, ş, ü) bulunamaz.',
      );
    }

    final email = trimmed.toLowerCase();
    final parts = email.split('@');
    if (parts.length != 2) {
      return const EmailValidationResult.fail(
        'Geçerli bir e-posta adresi girin (Örn: ad.soyad@gmail.com).',
      );
    }

    final localPart = parts[0];
    final domain = parts[1];

    if (localPart.length < 2) {
      return const EmailValidationResult.fail(
        'E-posta adresinin "@" öncesi kısmı en az 2 karakter olmalıdır.',
      );
    }

    if (localPart.startsWith('.') || localPart.endsWith('.') || localPart.contains('..')) {
      return const EmailValidationResult.fail(
        'E-posta adresinin kullanıcı kısmında hatalı nokta kullanımı var.',
      );
    }

    if (domain.isEmpty ||
        !domain.contains('.') ||
        domain.startsWith('.') ||
        domain.endsWith('.') ||
        domain.startsWith('-') ||
        domain.endsWith('-') ||
        domain.contains('..')) {
      return const EmailValidationResult.fail(
        'E-posta alan adı (@ sonrası) geçersiz formatta.',
      );
    }

    final tld = domain.split('.').last;
    if (!RegExp(r'^[a-z]{2,24}$').hasMatch(tld)) {
      return const EmailValidationResult.fail(
        'E-posta alan adı uzantısı (.com, .edu.tr vb.) geçersiz.',
      );
    }

    if (!RegExp(r'^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,24}$').hasMatch(email)) {
      return const EmailValidationResult.fail(
        'Geçerli bir e-posta adresi girin (Örn: ad.soyad@gmail.com).',
      );
    }

    final suggestion = _commonDomainTypos[domain];
    if (suggestion != null) {
      return EmailValidationResult.fail(
        'E-posta alan adında yazım hatası var: "@$domain" yerine "@$suggestion" mi demek istediniz?',
      );
    }

    if (_blockedDomains.contains(domain)) {
      return EmailValidationResult.fail(
        'Geçici, deneme veya sahte e-posta alan adları (@$domain) kabul edilmez. Lütfen gerçek e-posta adresinizi girin.',
      );
    }

    return const EmailValidationResult.ok();
  }

  /// Katman 2: Format kontrolünün ardından Google / Cloudflare DoH üzerinden canlı MX kaydı doğrular.
  static Future<EmailValidationResult> validateFullWithDns(String rawEmail) async {
    final formatResult = validateFormat(rawEmail);
    if (!formatResult.isValid) {
      return formatResult;
    }

    final domain = rawEmail.trim().toLowerCase().split('@').last;

    // 1. Sağlayıcı: Google DNS-over-HTTPS
    final googleJson = await _queryDnsMx(
      'https://dns.google/resolve',
      domain,
    );

    if (googleJson != null) {
      final status = (googleJson['Status'] as num?)?.toInt();
      if (status != 2) {
        return _evaluateDnsResponse(googleJson, domain);
      }
      // Status == 2 (SERVFAIL) ise Cloudflare yedek sorgusuna düş
    }

    // 2. Sağlayıcı (Yedek): Cloudflare DNS-over-HTTPS
    final cloudflareJson = await _queryDnsMx(
      'https://cloudflare-dns.com/dns-query',
      domain,
      headers: const {'Accept': 'application/dns-json'},
    );

    if (cloudflareJson != null) {
      return _evaluateDnsResponse(cloudflareJson, domain);
    }

    // Her iki DNS sunucusuna da ağ/zaman aşımı nedeniyle ulaşılamadıysa yanlış pozitif engelleme yapma
    return const EmailValidationResult.ok();
  }

  static Future<Map<String, dynamic>?> _queryDnsMx(
    String url,
    String domain, {
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await _dnsDio.get(
        url,
        queryParameters: {'name': domain, 'type': 'MX'},
        options: headers != null ? Options(headers: headers) : null,
      );

      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      if (data is String && data.trim().isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static EmailValidationResult _evaluateDnsResponse(
    Map<String, dynamic> body,
    String domain,
  ) {
    final status = (body['Status'] as num?)?.toInt();
    if (status == 3) {
      return EmailValidationResult.fail(
        'Bu e-posta alan adı (@$domain) internette kayıtlı değil. Lütfen gerçek bir e-posta adresi girin.',
      );
    }

    if (status != 0) {
      return EmailValidationResult.fail(
        '"@$domain" alan adı doğrulanamadı veya aktif e-posta sunucusuna sahip değil.',
      );
    }

    final answers = body['Answer'];
    if (answers is List) {
      final hasActiveMx = answers.any((entry) {
        if (entry is! Map) return false;
        final type = (entry['type'] as num?)?.toInt();
        if (type != 15) return false;
        final data = (entry['data']?.toString() ?? '').trim();
        // RFC 7505 null-MX ("0 .") kayıtları mail kabul etmez
        if (data.isEmpty || RegExp(r'^0\s+\.?$').hasMatch(data)) return false;
        return true;
      });

      if (hasActiveMx) {
        return const EmailValidationResult.ok();
      }
    }

    return EmailValidationResult.fail(
      '"@$domain" alan adının aktif bir e-posta (MX) sunucusu bulunamadı. Lütfen geçerli bir e-posta adresi girin.',
    );
  }
}
