import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/providers/backup/backup.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';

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
