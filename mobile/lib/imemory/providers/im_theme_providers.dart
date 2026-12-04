import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 主题模式的「即时回显」。
///
/// 选中的模式会写进上游的 `SettingsRepository`，再由它的数据库流回流到
/// `appConfigProvider`。这条链路要跨一次数据库事务与一次流订阅；在流的下一帧到达前，
/// 用户会看到分段控件已经动了、整个 App 却还是旧颜色。这里保存一个进程内的预览值，
/// `MaterialApp` 优先用它，等重启后仍然以持久化的配置为准。
class ImThemeModeNotifier extends Notifier<ThemeMode?> {
  @override
  ThemeMode? build() => null;

  void preview(ThemeMode mode) => state = mode;

  /// 持久化值已经追上时清掉预览，避免它永远盖住配置。
  void settle(ThemeMode persisted) {
    if (state == persisted) {
      state = null;
    }
  }
}

final imThemeModePreviewProvider = NotifierProvider<ImThemeModeNotifier, ThemeMode?>(ImThemeModeNotifier.new);
