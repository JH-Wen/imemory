import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/providers/backup/backup.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';

/// 暂停 / 改备份范围时递增的全局信号。
///
/// 备份页和备份相册页是两个页面；排队的「同步完成后重新开始」必须能被任一入口
/// 的暂停取消，否则暂停后仍会冒出一个新批次。
class ImBackupStopSignal extends Notifier<int> {
  @override
  int build() => 0;

  int bump() => ++state;
}

final imBackupStopSignalProvider = NotifierProvider<ImBackupStopSignal, int>(ImBackupStopSignal.new);

/// 正在跑的前台上传批次数。相册页和备份页都会发起批次；按钮与轮询看这个数，
/// 而不是只看某一页的局部 `_active`。
class ImBackupRun extends Notifier<int> {
  @override
  int build() => 0;

  void begin() => state++;

  void end() => state = state > 0 ? state - 1 : 0;
}

final imBackupRunProvider = NotifierProvider<ImBackupRun, int>(ImBackupRun.new);

/// 首页启动时主动读一次备份计数。
///
/// `backupProvider` 的计数只在打开备份页或后台同步之后才会写入；首页要「一眼看出
/// 在不在备份」，就必须在进入首页时自己拉一次。读取失败不影响首页，状态会退回
/// 「没有数据」而不是报错。
final imBackupPulseProvider = FutureProvider.autoDispose<void>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return;
  }
  try {
    await ref.read(backupProvider.notifier).getBackupStatus(user.id);
  } catch (_) {
    // 本地数据库还没就绪时读不到计数，不阻塞首页。
  }
});

/// 把上游的 [BackupState] 折叠成首页 / 状态条需要的几个数字。
final imBackupSummaryProvider = Provider.autoDispose<ImBackupSummary>((ref) {
  // 触发一次计数读取；provider 自身不需要结果。
  ref.watch(imBackupPulseProvider);
  final config = ref.watch(appConfigProvider);
  final state = ref.watch(backupProvider);
  final current = state.uploadItems.values.lastOrNull;
  final uploading = state.uploadItems.values.where((item) => item.isFailed != true).length;
  return ImBackupSummary(
    enabled: config.backup.enabled,
    total: state.totalCount,
    backedUp: state.backupCount,
    remaining: state.remainderCount,
    processing: state.processingCount,
    uploading: uploading,
    syncing: state.isSyncing,
    failed: state.errorCount,
    currentName: current?.filename,
    currentProgress: current?.progress ?? 0,
    error: state.error != BackupError.none,
  );
});
