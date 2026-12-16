import 'dart:convert';
import 'dart:io';

/// Hasil parsing barcode 2D standar BPOM RI / GS1 (misal: `(90)DTL0816702137A1(91)270420`).
class BpomParsedBarcode {
  const BpomParsedBarcode({
    required this.raw,
    this.nie,
    this.nieExpiryDate,
    this.batchNumber,
    this.batchExpiryDate,
    this.prefixName,
  });

  /// String mentah hasil pindai.
  final String raw;

  /// Nomor Izin Edar (NIE) BPOM dari AI `(90)` atau pola NIE langsung,
  /// misal `DTL0816702137A1`.
  final String? nie;

  /// Tanggal masa berlaku NIE dari AI `(91)` (format YYMMDD).
  /// Catatan: ini adalah masa berlaku izin edar BPOM, bukan tanggal kedaluwarsa batch.
  final DateTime? nieExpiryDate;

  /// Nomor batch / lot dari AI `(10)` pada barcode GS1 autentikasi (jika ada).
  final String? batchNumber;

  /// Tanggal kedaluwarsa batch sebenarnya dari AI `(17)` (format YYMMDD, jika ada).
  final DateTime? batchExpiryDate;

  /// Teks awalan sebelum `(90)` jika barcode ikut memuat nama produk (opsional).
  final String? prefixName;

  bool get isBpom => nie != null && nie!.isNotEmpty;

  /// Kode kanonik yang disimpan di field `barcode` Firestore.
  /// Untuk barcode BPOM, menggunakan NIE murni agar tetap cocok meski masa berlaku `(91)` diperbarui.
  String get canonicalBarcode => isBpom ? nie! : raw.trim();
}

/// Hasil pencarian produk resmi dari portal CekBPOM RI (`cekbpom.pom.go.id`).
class BpomProductInfo {
  const BpomProductInfo({
    required this.nie,
    required this.productName,
    this.productForm = '',
    this.productPackage = '',
    this.inferredUnit = '',
    this.registrar = '',
    this.status = '',
    this.category = '',
    this.permitExpiryDate,
  });

  final String nie;
  final String productName;
  final String productForm;
  final String productPackage;
  final String inferredUnit;
  final String registrar;
  final String status;
  final String category;
  final DateTime? permitExpiryDate;
}

/// Parser lokal untuk barcode 2D BPOM RI & GS1 (offline, deterministik).
class BpomBarcodeParser {
  const BpomBarcodeParser._();

  // Pola NIE resmi BPOM RI (Obat, Obat Tradisional, Suplemen, Kosmetik, Pangan Olahan)
  static final RegExp _standaloneNiePattern = RegExp(
    r'\b((?:D[BTKG][LI]|G[BTK][LI]|T[RIL]|S[DIL]|M[DL]|N[A-E]|B[TK]|F[FT]|H[T]|Q[DIL]|P[D])\d{6,}[A-Z0-9]{0,4})\b',
    caseSensitive: false,
  );

  static final RegExp _aiTokenPattern = RegExp(r'\((\d{2,4})\)([^\(\x1D]+)');

  static BpomParsedBarcode parse(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return BpomParsedBarcode(raw: trimmed);
    }

    String? nie;
    DateTime? nieExpiry;
    String? batchNumber;
    DateTime? batchExpiry;
    String? prefixName;

    final matches = _aiTokenPattern.allMatches(trimmed).toList();
    if (matches.isNotEmpty) {
      final firstStart = matches.first.start;
      if (firstStart > 0) {
        final before = trimmed.substring(0, firstStart).trim();
        if (before.isNotEmpty && !RegExp(r'^[\d\s\-_/]+$').hasMatch(before)) {
          prefixName = before;
        }
      }

      for (final m in matches) {
        final ai = m.group(1)!;
        final val = m.group(2)!.trim();
        if (val.isEmpty) continue;

        switch (ai) {
          case '90':
            nie = _cleanNie(val);
          case '91':
            nieExpiry = _parseYyMmDd(val);
          case '10':
            batchNumber = val;
          case '17':
            batchExpiry = _parseYyMmDd(val);
        }
      }
    }

    // Fallback: jika string mengandung pola NIE langsung (tanpa kurung AI 90)
    if (nie == null || nie.isEmpty) {
      final direct = _standaloneNiePattern.firstMatch(trimmed);
      if (direct != null) {
        nie = _cleanNie(direct.group(1)!);
      }
    }

    return BpomParsedBarcode(
      raw: trimmed,
      nie: nie,
      nieExpiryDate: nieExpiry,
      batchNumber: batchNumber,
      batchExpiryDate: batchExpiry,
      prefixName: prefixName,
    );
  }

  static String _cleanNie(String raw) {
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  }

  /// Parse tanggal GS1 / BPOM format `YYMMDD` (misal `270420` -> 2027-04-20).
  /// Jika DD = `00`, mengikuti standar GS1 yaitu hari terakhir bulan tersebut.
  static DateTime? _parseYyMmDd(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 6) return null;
    final yy = int.tryParse(digits.substring(0, 2));
    final mm = int.tryParse(digits.substring(2, 4));
    final dd = int.tryParse(digits.substring(4, 6));
    if (yy == null || mm == null || dd == null) return null;
    if (mm < 1 || mm > 12 || dd < 0 || dd > 31) return null;

    final year = 2000 + yy;
    if (dd == 0) {
      // Hari terakhir bulan `mm`
      return DateTime(year, mm + 1, 0);
    }
    final lastDay = DateTime(year, mm + 1, 0).day;
    final safeDay = dd > lastDay ? lastDay : dd;
    return DateTime(year, mm, safeDay);
  }
}

/// Layanan pencarian informasi obat resmi berdasarkan NIE dari portal publik
/// CekBPOM RI (`https://cekbpom.pom.go.id`).
class BpomService {
  BpomService({HttpClient Function()? httpClientFactory})
    : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final HttpClient Function() _httpClientFactory;

  static final Map<String, BpomProductInfo> _cache = {};
  static String? _cachedCsrf;
  static String? _cachedCookieHeader;
  static DateTime? _sessionFetchedAt;

  static const Duration _sessionTtl = Duration(minutes: 10);
  static const Duration _timeout = Duration(seconds: 10);

  /// Mengosongkan cache memori (berguna untuk pengujian).
  static void clearCache() {
    _cache.clear();
    _cachedCsrf = null;
    _cachedCookieHeader = null;
    _sessionFetchedAt = null;
  }

  /// Mencari data produk berdasarkan Nomor Izin Edar (NIE) BPOM RI.
  /// Mengembalikan `null` jika tidak ditemukan atau gagal terhubung.
  Future<BpomProductInfo?> lookupByNie(String nie) async {
    final cleanNie = nie.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (cleanNie.length < 6) return null;

    final cached = _cache[cleanNie];
    if (cached != null) return cached;

    final client = _httpClientFactory();
    client.connectionTimeout = _timeout;
    try {
      await _ensureSession(client, forceRefresh: false);

      var info = await _queryProduct(client, cleanNie);
      if (info == null && _sessionFetchedAt != null) {
        // Coba sekali lagi dengan sesi CSRF baru jika sesi lama kedaluwarsa
        final age = DateTime.now().difference(_sessionFetchedAt!);
        if (age > const Duration(seconds: 5)) {
          await _ensureSession(client, forceRefresh: true);
          info = await _queryProduct(client, cleanNie);
        }
      }

      if (info != null) {
        _cache[cleanNie] = info;
      }
      return info;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _ensureSession(
    HttpClient client, {
    required bool forceRefresh,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedCsrf != null &&
        _cachedCookieHeader != null &&
        _sessionFetchedAt != null &&
        now.difference(_sessionFetchedAt!) < _sessionTtl) {
      return;
    }

    final req = await client
        .getUrl(Uri.parse('https://cekbpom.pom.go.id/all-produk'))
        .timeout(_timeout);
    req.headers.set(
      HttpHeaders.userAgentHeader,
      'Mozilla/5.0 (Linux; Android 13) Pharmadex/1.0',
    );
    req.headers.set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml');

    final res = await req.close().timeout(_timeout);
    final html = await res.transform(utf8.decoder).join().timeout(_timeout);

    final csrfMatch = RegExp(
      r'name="csrf-token"\s+content="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(html);
    if (csrfMatch == null) {
      throw const HttpException('CSRF token BPOM tidak ditemukan');
    }

    final cookies = res.cookies;
    if (cookies.isEmpty) {
      final rawSetCookies = res.headers[HttpHeaders.setCookieHeader] ?? const [];
      _cachedCookieHeader = rawSetCookies
          .map((c) => c.split(';').first.trim())
          .where((c) => c.isNotEmpty)
          .join('; ');
    } else {
      _cachedCookieHeader = cookies.map((c) => '${c.name}=${c.value}').join('; ');
    }

    _cachedCsrf = csrfMatch.group(1);
    _sessionFetchedAt = now;
  }

  Future<BpomProductInfo?> _queryProduct(HttpClient client, String nie) async {
    if (_cachedCsrf == null || _cachedCookieHeader == null) return null;

    final req = await client
        .postUrl(Uri.parse('https://cekbpom.pom.go.id/produk-dt/all'))
        .timeout(_timeout);

    req.headers.set(
      HttpHeaders.userAgentHeader,
      'Mozilla/5.0 (Linux; Android 13) Pharmadex/1.0',
    );
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/x-www-form-urlencoded; charset=UTF-8',
    );
    req.headers.set('X-CSRF-TOKEN', _cachedCsrf!);
    req.headers.set('X-Requested-With', 'XMLHttpRequest');
    req.headers.set(HttpHeaders.cookieHeader, _cachedCookieHeader!);

    final formBody = Uri(
      queryParameters: {
        'draw': '1',
        'start': '0',
        'length': '5',
        'product_register': nie,
        'search[value]': '',
        'search[regex]': 'false',
      },
    ).query;

    req.write(formBody);

    final res = await req.close().timeout(_timeout);
    if (res.statusCode == 419 || res.statusCode == 401 || res.statusCode == 403) {
      // Sesi CSRF kedaluwarsa -> biarkan caller refresh sesi
      _cachedCsrf = null;
      return null;
    }
    if (res.statusCode != 200) return null;

    final bodyText = await res.transform(utf8.decoder).join().timeout(_timeout);
    return parseCekBpomJson(bodyText, requestedNie: nie);
  }

  /// Parsing respons JSON dari `https://cekbpom.pom.go.id/produk-dt/all`.
  /// Dipisahkan sebagai metode statis agar mudah diuji lewat unit test.
  static BpomProductInfo? parseCekBpomJson(
    String jsonText, {
    required String requestedNie,
  }) {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) return null;
    final data = decoded['data'];
    if (data is! List || data.isEmpty) return null;

    // Pilih baris yang PRODUCT_REGISTER-nya paling tepat cocok
    Map<String, dynamic>? best;
    for (final entry in data) {
      if (entry is! Map<String, dynamic>) continue;
      final reg = (entry['PRODUCT_REGISTER'] ?? '')
          .toString()
          .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
          .toUpperCase();
      if (reg == requestedNie) {
        best = entry;
        break;
      }
      best ??= entry;
    }
    if (best == null) return null;

    final rawName = decodeHtmlEntities((best['PRODUCT_NAME'] ?? '').toString()).trim();
    if (rawName.isEmpty) return null;

    final rawForm = decodeHtmlEntities((best['PRODUCT_FORM'] ?? '').toString()).trim();
    final rawPackage = decodeHtmlEntities((best['PRODUCT_PACKAGE'] ?? '').toString()).trim();
    final rawRegistrar = decodeHtmlEntities(
      (best['REGISTRAR'] ?? best['MANUFACTURER_NAME'] ?? '').toString(),
    ).trim();
    final rawStatus = decodeHtmlEntities((best['STATUS'] ?? '').toString()).trim();
    final rawCategory = decodeHtmlEntities((best['CATEGORY'] ?? '').toString()).trim();
    final rawNie = (best['PRODUCT_REGISTER'] ?? requestedNie).toString().trim();

    DateTime? permitExpiry;
    final expStr = (best['PRODUCT_EXPIRED'] ?? '').toString().trim();
    if (expStr.isNotEmpty) {
      permitExpiry = DateTime.tryParse(expStr);
    }

    return BpomProductInfo(
      nie: rawNie,
      productName: formatProductName(rawName),
      productForm: formatProductName(rawForm),
      productPackage: rawPackage,
      inferredUnit: inferUnitFromPackage(rawPackage, rawForm),
      registrar: rawRegistrar,
      status: rawStatus,
      category: rawCategory,
      permitExpiryDate: permitExpiry,
    );
  }

  /// Mendekode entitas HTML umum dari respons CekBPOM (mis. `COUGH&#039;S FRIEND` -> `COUGH'S FRIEND`).
  static String decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    var out = input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ');

    // Entitas numerik desimal (&#123;) & hex (&#x1F;)
    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    return out;
  }

  /// Mengubah nama produk ALL-CAPS dari BPOM menjadi Title Case yang rapi
  /// sembari mempertahankan singkatan medis/farmasi umum (`OBH`, `CTM`, `HCL`, `MG`, `ML`, dll).
  static String formatProductName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    // Jika sudah campuran huruf besar-kecil, kembalikan apa adanya
    final hasLower = RegExp(r'[a-z]').hasMatch(trimmed);
    if (hasLower) return trimmed;

    const keepUpper = {
      'OBH', 'CTM', 'HCL', 'IV', 'IM', 'SR', 'XR', 'ER', 'CR', 'DR', 'ODT',
      'FDT', 'SPF', 'UV', 'DHA', 'EPA', 'B1', 'B2', 'B3', 'B5', 'B6', 'B12',
      'D3', 'K2', 'BPOM', 'RI', 'ORS', 'NAC', 'ASA',
    };
    const keepLower = {'MG', 'MCG', 'ML', 'GR', 'G', 'KG', 'IU', 'L'};

    return trimmed.split(RegExp(r'\s+')).map((word) {
      final clean = word.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
      if (keepUpper.contains(clean)) return word;
      if (keepLower.contains(clean)) return word.toLowerCase();

      // Kapitalisasi tiap segmen setelah tanda hubung/slash, tetapi jaga huruf setelah apostrof ('S -> 's)
      final lower = word.toLowerCase();
      final buf = StringBuffer();
      var capitalizeNext = true;
      for (var i = 0; i < lower.length; i++) {
        final ch = lower[i];
        if (capitalizeNext && RegExp(r'[a-z]').hasMatch(ch)) {
          buf.write(ch.toUpperCase());
          capitalizeNext = false;
        } else {
          buf.write(ch);
          if (ch == '-' || ch == '/' || ch == '(') {
            capitalizeNext = true;
          } else if (ch == "'") {
            capitalizeNext = false;
          } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
            capitalizeNext = false;
          }
        }
      }
      return buf.toString();
    }).join(' ');
  }

  /// Menebak satuan default yang paling masuk akal dari deskripsi kemasan BPOM
  /// (mis. `DUS, 1 BOTOL PLASTIK @ 100 ML` -> `botol`, `DUS, 10 STRIP @ 10 TABLET` -> `strip`).
  static String inferUnitFromPackage(String productPackage, String productForm) {
    final text = '${productPackage.toLowerCase()} ${productForm.toLowerCase()}';
    const candidates = [
      'strip',
      'blister',
      'botol',
      'tube',
      'sachet',
      'vial',
      'ampul',
      'pot',
      'kaleng',
      'flash',
      'flakon',
      'suppositoria',
      'inhaler',
      'pen',
      'patch',
      'dus',
      'box',
    ];
    for (final unit in candidates) {
      if (text.contains(unit)) return unit;
    }
    if (text.contains('sirup') || text.contains('suspensi') || text.contains('tetes')) {
      return 'botol';
    }
    if (text.contains('tablet') || text.contains('kaplet') || text.contains('kapsul')) {
      return 'strip';
    }
    if (text.contains('krim') || text.contains('salep') || text.contains('gel')) {
      return 'tube';
    }
    return 'unit';
  }
}
