import 'daily_activity.dart';
import 'daily_activity_store.dart';

/// Single access point for Territory's daily activity history.
///
/// Keeping history behind this facade makes the storage implementation
/// replaceable later (for example Firebase/cloud sync) without changing
/// feature engines.
class ActivityHistoryRepository {
  final DailyActivityStore store;

  ActivityHistoryRepository({DailyActivityStore? store})
      : store = store ?? DailyActivityStore();

  Future<List<DailyActivity>> loadAll() => store.load();

  Future<DailyActivity?> forDate(DateTime date) => store.forDate(date);

  Future<List<DailyActivity>> range(DateTime start, DateTime end) =>
      store.range(start, end);

  Future<void> upsert(DailyActivity item) => store.upsert(item);

  Future<void> saveAll(List<DailyActivity> items) => store.saveAll(items);
}
