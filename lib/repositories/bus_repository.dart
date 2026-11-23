import '../models/bus_schedule.dart';
import '../services/tago_bus_service.dart';

abstract class BusRepository {
  Future<List<BusSchedule>> getSchedulesForDate({
    required String departure,
    required String destination,
    required DateTime date,
  });
}

class TagoBusRepository implements BusRepository {
  final TagoBusService service;

  const TagoBusRepository({required this.service});

  @override
  Future<List<BusSchedule>> getSchedulesForDate({
    required String departure,
    required String destination,
    required DateTime date,
  }) async {
    final ymd =
        '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    try {
      final list = await service.fetchSchedules(
        depCity: departure,
        arrCity: destination,
        dateYmd: ymd,
      );

      list.sort((a, b) => a.depPlandTime.compareTo(b.depPlandTime));
      return list;
    } catch (_) {
      return [];
    }
  }
}