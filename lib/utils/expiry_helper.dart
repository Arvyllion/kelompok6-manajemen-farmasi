import 'package:pharmadex/models/batch_model.dart';

enum ExpiryStatus { safe, nearExpiry, expired }

/// Helper terpusat untuk status kedaluwarsa obat.
/// Batas "Hampir Expired" ditetapkan tepat **3 bulan** sebelum tanggal kedaluwarsa.
class ExpiryHelper {
  const ExpiryHelper._();

  static const int nearExpiryMonths = 3;

  /// Mengembalikan tanggal batas "Hampir Expired" (tepat 3 bulan kalender dari [now]).
  static DateTime nearExpiryCutoff([DateTime? now]) {
    final base = now ?? DateTime.now();
    final targetYear = base.year + ((base.month - 1 + nearExpiryMonths) ~/ 12);
    final targetMonth = ((base.month - 1 + nearExpiryMonths) % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = base.day > lastDayOfTargetMonth
        ? lastDayOfTargetMonth
        : base.day;
    return DateTime(
      targetYear,
      targetMonth,
      clampedDay,
      base.hour,
      base.minute,
      base.second,
    );
  }

  static bool isExpired(DateTime expiryDate, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    return expiryDate.isBefore(ref);
  }

  static bool isNearExpiry(DateTime expiryDate, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    if (expiryDate.isBefore(ref)) return false;
    return !expiryDate.isAfter(nearExpiryCutoff(ref));
  }

  static ExpiryStatus statusForDate(DateTime expiryDate, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    if (isExpired(expiryDate, now: ref)) return ExpiryStatus.expired;
    if (isNearExpiry(expiryDate, now: ref)) return ExpiryStatus.nearExpiry;
    return ExpiryStatus.safe;
  }

  /// Masa simpan (shelf life) dalam hari sejak tanggal masuk sampai kedaluwarsa.
  static int shelfLifeDays(BatchModel batch) {
    return batch.expiryDate.difference(batch.dateArrived).inDays;
  }
}
