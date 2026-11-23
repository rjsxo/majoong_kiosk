class BusSchedule {
  final String routeId;
  final String depPlaceNm;
  final String arrPlaceNm;
  final String depPlandTime;
  final String arrPlandTime;
  final String gradeNm;
  final int charge;

  const BusSchedule({
    required this.routeId,
    required this.depPlaceNm,
    required this.arrPlaceNm,
    required this.depPlandTime,
    required this.arrPlandTime,
    required this.gradeNm,
    required this.charge,
  });

  String get formattedDepTime {
    if (depPlandTime.length >= 12) {
      final hour = depPlandTime.substring(8, 10);
      final min = depPlandTime.substring(10, 12);
      return '$hour:$min';
    }
    return depPlandTime;
  }

  DateTime? get depDateTime {
    if (depPlandTime.length >= 12) {
      final y = int.tryParse(depPlandTime.substring(0, 4));
      final m = int.tryParse(depPlandTime.substring(4, 6));
      final d = int.tryParse(depPlandTime.substring(6, 8));
      final h = int.tryParse(depPlandTime.substring(8, 10));
      final min = int.tryParse(depPlandTime.substring(10, 12));
      if (y != null && m != null && d != null && h != null && min != null) {
        return DateTime(y, m, d, h, min);
      }
    }
    return null;
  }

  factory BusSchedule.fromJson(Map<String, dynamic> json) {
    return BusSchedule(
      routeId: (json['routeId'] ?? 'ROUTE_01').toString(),
      depPlaceNm: (json['depPlaceNm'] ?? '천안').toString(),
      arrPlaceNm: (json['arrPlaceNm'] ?? '서울').toString(),
      depPlandTime: (json['depPlandTime'] ?? '202611081410').toString(),
      arrPlandTime: (json['arrPlandTime'] ?? '202611081520').toString(),
      gradeNm: (json['gradeNm'] ?? '우등').toString(),
      charge: int.tryParse(json['charge'].toString()) ?? 9800,
    );
  }
}