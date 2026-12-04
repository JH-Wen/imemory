import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:intl/intl.dart';

String imLocale(BuildContext context) => Localizations.localeOf(context).toString();

/// 12月4日
String imMonthDay(BuildContext context, DateTime date) => DateFormat.MMMd(imLocale(context)).format(date.toLocal());

/// 12月4日 · 星期五
String imDateLine(BuildContext context, DateTime date) {
  final local = date.toLocal();
  return '${DateFormat.MMMd(imLocale(context)).format(local)} · ${DateFormat.EEEE(imLocale(context)).format(local)}';
}

/// 2026年12月
String imYearMonth(BuildContext context, DateTime date) {
  final local = date.toLocal();
  return DateFormat.yMMMM(imLocale(context)).format(local);
}

/// 12·04（拍立得下的小字）
String imStamp(DateTime date) {
  final local = date.toLocal();
  return '${local.month.toString().padLeft(2, '0')}·${local.day.toString().padLeft(2, '0')}';
}

String imTime(BuildContext context, DateTime date) {
  return DateFormat.Hm(imLocale(context)).format(date.toLocal());
}

/// 今天 / 昨天 / 12月4日
String imRelativeDay(BuildContext context, DateTime date, {bool includeYear = false}) {
  final strings = ImStrings.of(context);
  final local = date.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(local.year, local.month, local.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) {
    return strings('common.today');
  }
  if (diff == 1) {
    return strings('common.yesterday');
  }
  if (includeYear && local.year != now.year) {
    return DateFormat.yMMMd(imLocale(context)).format(local);
  }
  return DateFormat.MMMd(imLocale(context)).format(local);
}

/// 1234 → 1,234。计数只做千位分隔，不加单位；单位交给旁边的标签。
String imCount(int value) => NumberFormat.decimalPattern().format(value);

/// 把字节数写成 12.4 GB 这种短形式。
String imBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}
