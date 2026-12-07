import 'package:background_downloader/background_downloader.dart' show TaskStatus;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/imemory/design/im_theme.dart';
import 'package:immich_mobile/imemory/pages/collections/im_trash_page.dart';
import 'package:immich_mobile/imemory/pages/memories/im_memory_list_page.dart';
import 'package:immich_mobile/imemory/pages/sharing/im_partners_page.dart';
import 'package:immich_mobile/imemory/pages/system/im_system_pages.dart';
import 'package:immich_mobile/imemory/widgets/im_date_picker.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/models/download/download_state.model.dart';
import 'package:immich_mobile/providers/asset_viewer/download.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/services/download.service.dart';
import 'package:immich_mobile/services/server_info.service.dart';
import 'package:mocktail/mocktail.dart';

class _MockServerInfo extends Mock implements ServerInfoService {}

class _MockDownloads extends Mock implements DownloadService {}

class _Downloads extends DownloadStateNotifier {
  _Downloads(super.service) {
    state = const DownloadState(
      downloadStatus: TaskStatus.complete,
      showProgress: true,
      taskProgress: {'done': DownloadInfo(fileName: 'IMG_1.JPG', progress: 1, status: TaskStatus.complete)},
    );
  }

  final cancelled = <String>[];

  @override
  Future<void> cancelDownload(String id) async => cancelled.add(id);
}

void main() {
  Widget host(Widget child, {List<Override> overrides = const [], Size size = const Size(390, 844)}) {
    return ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: MaterialApp(
          theme: ImTheme.light(),
          locale: const Locale('zh'),
          supportedLocales: const [Locale('zh')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        ),
      ),
    );
  }

  testWidgets('页头在系统大字体下不溢出', (tester) async {
    // 回归：页头曾是固定 52 高，眉题 + 23px 标题在 2 倍字号下纵向溢出。
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(2)),
        child: MaterialApp(
          theme: ImTheme.light(),
          home: const ImPage(title: '设置', eyebrow: 'iMemory · Settings', subtitle: '12', child: SizedBox()),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏时日期选择器可以滚到「完成」并点到', (tester) async {
    // 回归：台历固定高度、外层不可滚动，横屏时底部按钮落在屏幕外。
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    DateTimeRange? picked;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async => picked = await showImDateRangePicker(
                context: context,
                initialRange: DateTimeRange(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 3)),
                lastDate: DateTime(2026, 12, 7),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        size: const Size(800, 360),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(picked?.start, DateTime(2026, 12, 1));
    expect(picked?.end, DateTime(2026, 12, 3));
  });

  testWidgets('回忆读取失败显示重试而不是「没有回忆」', (tester) async {
    var retried = false;
    await tester.pumpWidget(host(ImMemoryListScreen(memories: const [], failed: true, onRetry: () => retried = true)));
    await tester.pump();
    expect(find.text('还没有回忆'), findsNothing);
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
  });

  testWidgets('伙伴列表失败后点重试是重新加载，不会打开添加伙伴', (tester) async {
    var retried = false;
    var added = false;
    await tester.pumpWidget(
      host(
        ImPartnersScreen(partners: const [], failed: true, onRetry: () => retried = true, onAdd: () => added = true),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
    expect(added, isFalse);
  });

  testWidgets('下载完成的那一行可以单独移除', (tester) async {
    // 回归：完成行的对勾曾被设成不可点，只能「全部取消」连带进行中的任务。
    final downloads = _Downloads(_MockDownloads());
    await tester.pumpWidget(
      host(const ImDownloadsPage(), overrides: [downloadStateProvider.overrideWith((ref) => downloads)]),
    );
    await tester.pump();
    await tester.tap(find.byWidgetPredicate((widget) => widget is ImIcon && widget.glyph == ImGlyph.check));
    expect(downloads.cancelled, ['done']);
  });

  testWidgets('回收站纸签的两个动作不会因首帧张数为 0 而一直禁用', (tester) async {
    // 回归：按 totalAssets 判断禁用，但时间线服务不会通知变化，按钮永远是灰的。
    await tester.pumpWidget(
      host(
        const Scaffold(body: ImTrashNotice()),
        overrides: [
          serverInfoProvider.overrideWith((ref) => ServerInfoNotifier(_MockServerInfo())),
          timelineServiceProvider.overrideWith(
            (ref) => TimelineService((
              assetSource: (_, _) async => const [],
              bucketSource: () => Stream.value(const []),
              origin: TimelineOrigin.main,
            )),
          ),
        ],
      ),
    );
    await tester.pump();
    final restore = tester.widget<Opacity>(find.ancestor(of: find.text('全部恢复'), matching: find.byType(Opacity)).first);
    expect(restore.opacity, 1);
    await tester.tap(find.text('全部恢复'));
    await tester.pumpAndSettle();
    expect(find.textContaining('离线的文件无法'), findsOneWidget, reason: '恢复确认要保留离线文件无法恢复的提示');
  });

  testWidgets('「近七天」按日历日往回数，页脚显示 7 天', (tester) async {
    // 回归：曾用 today - 6×24 小时，跨夏令时那周会多搜一天、页脚又少算一天。
    await tester.pumpWidget(
      host(
        Scaffold(
          body: Center(
            child: ImDateRangePicker(today: DateTime(2026, 3, 10), lastDate: DateTime(2026, 3, 10)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('近七天'));
    await tester.pumpAndSettle();
    expect(find.text('共 7 天'), findsOneWidget);
    expect(imCalendarDays(DateTime(2026, 3, 4), DateTime(2026, 3, 10)), 7);
  });

  testWidgets('切到键盘输入时带上台历里刚选的范围', (tester) async {
    // 回归：切换只传了一个标记，手输框退回打开台历之前的范围（首次是空白）。
    DateTimeRange? picked;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async => picked = await showImDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime(2026, 12, 7),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3'));
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('键盘输入日期'));
    await tester.pumpAndSettle();
    // Material 的输入模式：直接确定，结果应是台历上选的 12 月 3 日到 5 日。
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(picked?.start, DateTime(2026, 12, 3));
    expect(picked?.end, DateTime(2026, 12, 5));
  });

  testWidgets('分屏很窄时日期操作栏换行而不溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(300, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      host(
        Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ImDateRangePicker(today: DateTime(2026, 12, 7), onTypeIn: (_) {}, onCancel: () {}),
            ),
          ),
        ),
        size: const Size(300, 760),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('在台历里清除后切到键盘输入，不会把旧范围带回去', (tester) async {
    // 回归：清除后传回 null，又被 `?? initialRange` 填回旧筛选，直接确定就重新提交了它。
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showImDateRangePicker(
                context: context,
                initialRange: DateTimeRange(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 3)),
                firstDate: DateTime(2020),
                lastDate: DateTime(2026, 12, 7),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('键盘输入日期'));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields, isNotEmpty);
    expect(fields.every((field) => (field.controller?.text ?? '').isEmpty), isTrue);
  });

  Future<void> pumpJapanesePicker(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MediaQuery(
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(2)),
          child: MaterialApp(
            theme: ImTheme.light(),
            locale: const Locale('ja'),
            supportedLocales: const [Locale('ja')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ImDateRangePicker(today: DateTime(2026, 12, 7), onTypeIn: (_) {}, onCancel: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('日语 + 2 倍字号时日期操作栏换到第二行', (tester) async {
    // 回归：曾按 300 宽断点换行，390 宽的日语大字号仍走单行并溢出。
    await pumpJapanesePicker(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    final keyboard = tester.getCenter(find.byTooltip('日付を入力'));
    final done = tester.getCenter(find.text('完了'));
    expect(done.dy, greaterThan(keyboard.dy), reason: '「完了」应换到键盘按钮下方');
  });

  testWidgets('300 宽分屏 + 日语 2 倍字号时主操作也能换行', (tester) async {
    // 回归：「キャンセル」与「完了」绑在同一行，极窄时这一行自身就溢出。
    await pumpJapanesePicker(tester, const Size(300, 900));
    expect(tester.takeException(), isNull);
  });
}
