class FormValidators {
  const FormValidators._();

  static const int maxStockQty = 1000000;
  static const int maxPurchasePrice = 100000000000;

  static String? requiredText(String? value, {required String fieldName, int minLength = 2, int maxLength = 100}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return '$fieldName wajib diisi';
    if (trimmed.length < minLength) {
      return '$fieldName minimal $minLength karakter';
    }
    if (trimmed.length > maxLength) {
      return '$fieldName maksimal $maxLength karakter';
    }
    return null;
  }

  static String? optionalText(String? value, {required String fieldName, int maxLength = 200}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      return '$fieldName maksimal $maxLength karakter';
    }
    return null;
  }

  static String? positiveInt(String? value, {required String fieldName, int min = 1, int max = maxStockQty}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return '$fieldName wajib diisi';
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return '$fieldName harus berupa angka bulat';
    if (parsed < min) return '$fieldName minimal $min';
    if (parsed > max) return '$fieldName terlalu besar (maks. $max)';
    return null;
  }

  static String? nonNegativeInt(String? value, {required String fieldName, int max = maxPurchasePrice, bool allowEmptyAsZero = false}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return allowEmptyAsZero ? null : '$fieldName wajib diisi';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return '$fieldName harus berupa angka bulat';
    if (parsed < 0) return '$fieldName tidak boleh negatif';
    if (parsed > max) return '$fieldName melebihi batas wajar';
    return null;
  }

  static String? stockOutInt(String? value, {required int available, required bool hideCounts, String fieldName = 'Jumlah'}) {
    final baseErr = positiveInt(value, fieldName: fieldName);
    if (baseErr != null) return baseErr;
    final parsed = int.parse(value!.trim());
    if (!hideCounts && parsed > available) {
      return 'Melebihi stok batch tersedia ($available)';
    }
    return null;
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String? expiryDate(DateTime? expiry, {DateTime? dateArrived}) {
    if (expiry == null) return 'Tanggal kedaluwarsa wajib dipilih';
    if (dateArrived != null && _dayOnly(expiry).isBefore(_dayOnly(dateArrived))) {
      return 'Kedaluwarsa tidak boleh sebelum tanggal masuk';
    }
    return null;
  }

  static String? dateNotInFuture(DateTime? date, {required String fieldName, DateTime? now}) {
    if (date == null) return '$fieldName wajib dipilih';
    final today = _dayOnly(now ?? DateTime.now());
    if (_dayOnly(date).isAfter(today)) {
      return '$fieldName tidak boleh melebihi hari ini';
    }
    return null;
  }

  static String? requiredSupplier(String? supplierId, {required bool hasSuppliers}) {
    if (!hasSuppliers) return 'Belum ada pemasok terdaftar';
    if (supplierId == null || supplierId.trim().isEmpty) {
      return 'Pemasok wajib dipilih';
    }
    return null;
  }
}
