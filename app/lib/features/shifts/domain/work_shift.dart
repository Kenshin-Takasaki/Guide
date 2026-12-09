import 'package:flutter/foundation.dart';

/// アルバイトシフトエンティティ（設計書 §5.2）。
@immutable
class WorkShift {
  const WorkShift({
    required this.id,
    required this.workplace,
    required this.workDate,
    required this.startAt,
    required this.endAt,
    this.breakMinutes = 0,
    this.hourlyWage = 1100,
    this.memo = '',
    this.version = 1,
  });

  final String id;
  final String workplace;
  final DateTime workDate;
  final DateTime startAt;
  final DateTime endAt;
  final int breakMinutes;

  /// 時給（円の整数）。
  final int hourlyWage;
  final String memo;
  final int version;

  /// 実働分数（終了 - 開始 - 休憩、0未満にはしない）。
  int get workingMinutes {
    final total = endAt.difference(startAt).inMinutes - breakMinutes;
    return total > 0 ? total : 0;
  }

  /// 概算給与（円、整数丸め）。
  int get estimatedPay => ((workingMinutes * hourlyWage) / 60).round();

  WorkShift copyWith({
    String? id,
    String? workplace,
    DateTime? workDate,
    DateTime? startAt,
    DateTime? endAt,
    int? breakMinutes,
    int? hourlyWage,
    String? memo,
    int? version,
  }) {
    return WorkShift(
      id: id ?? this.id,
      workplace: workplace ?? this.workplace,
      workDate: workDate ?? this.workDate,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      breakMinutes: breakMinutes ?? this.breakMinutes,
      hourlyWage: hourlyWage ?? this.hourlyWage,
      memo: memo ?? this.memo,
      version: version ?? this.version,
    );
  }
}

/// 月間シフト集計結果。
@immutable
class ShiftMonthSummary {
  const ShiftMonthSummary({
    required this.shiftCount,
    required this.totalWorkingMinutes,
    required this.totalEstimatedPay,
  });

  final int shiftCount;
  final int totalWorkingMinutes;
  final int totalEstimatedPay;

  static ShiftMonthSummary fromShifts(List<WorkShift> shifts) {
    var minutes = 0;
    var pay = 0;
    for (final s in shifts) {
      minutes += s.workingMinutes;
      pay += s.estimatedPay;
    }
    return ShiftMonthSummary(
      shiftCount: shifts.length,
      totalWorkingMinutes: minutes,
      totalEstimatedPay: pay,
    );
  }
}
