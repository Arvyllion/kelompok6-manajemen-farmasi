import 'package:pharmadex/models/batch_model.dart';

enum ExpiryStatus { safe, nearExpiry, expired }

class ExpiryHelper {
  const ExpiryHelper._();

  static const int nearExpiryMonths = 3;

  static DateTime nearExpiryCutoff([DateTime? now]) {
    final base = now ?? DateTime.now();
    final targetYear = base.year + ((base.month - 1 + nearExpiryMonths) ~/ 12);
    final targetMonth = ((base.month - 1 + nearExpiryMonths) % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = base.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : base.day;
    return DateTime(targetYear, targetMonth, clampedDay, base.hour, base.minute, base.second);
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

  static int shelfLifeDays(BatchModel batch) {
    return batch.expiryDate.difference(batch.dateArrived).inDays;
  }
}
