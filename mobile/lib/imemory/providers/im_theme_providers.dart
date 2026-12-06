import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 主题模式的「即时回显」。
///
/// 选中的模式会写进上游的 `SettingsRepository`，再由它的数据库流回流到
/// `appConfigProvider`。这条链路要跨一次数据库事务与一次流订阅；在流的下一帧到达前，
/// 用户会看到分段控件已经动了、整个 App 却还是旧颜色。这里保存一个进程内的预览值，
/// `MaterialApp` 优先用它，等重启后仍然以持久化的配置为准。
class ImThemeModeNotifier extends Notifier<ThemeMode?> {
  Timer? _expiry;

  @override
  ThemeMode? build() {
    ref.onDispose(() => _expiry?.cancel());
    return null;
  }

  void preview(ThemeMode mode) {
    state = mode;
    // 兜底：数据库流长时间不回流时，预览也不能永久盖住持久化设置。
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 3), () {
      if (state == mode) {
        state = null;
      }
    });
  }

  /// 持久化值已经追上时清掉预览，避免它永远盖住配置。
  void settle(ThemeMode persisted) {
    if (state == persisted) {
      reset();
    }
  }

  void reset() {
    _expiry?.cancel();
    state = null;
  }
}

final imThemeModePreviewProvider = NotifierProvider<ImThemeModeNotifier, ThemeMode?>(ImThemeModeNotifier.new);

/// 主题写库的进程级串行队列。
///
/// 页面可能在写入完成前销毁、重开；若队列跟着页面实例走，旧页排队的写入会晚于
/// 新页的选择落库，把最后一次选择覆盖掉。这里按入队顺序执行，并只保留最后一次：
/// 排在前面的旧选择在轮到它时代号已经过期，直接跳过。
class ImThemeWriter {
  Future<void> _queue = Future<void>.value();
  int _generation = 0;

  Future<bool> schedule(Future<void> Function() write) {
    final generation = ++_generation;
    final completer = Completer<bool>();
    _queue = _queue.then((_) async {
      if (generation != _generation) {
        completer.complete(true);
        return;
      }
      try {
        await write();
        completer.complete(true);
      } catch (_) {
        completer.complete(false);
      }
    });
    return completer.future;
  }
}

final imThemeWriterProvider = Provider<ImThemeWriter>((_) => ImThemeWriter());
