import 'dart:io';

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/language/im_language_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_page.dart';

ImageProvider sampleImage(String name) =>
    FileImage(File('${Directory.current.path}/test/imemory/samples/sample_$name.jpg'));

ImPhotoRef samplePhoto(String name, {int daysAgo = 0, int index = 0, bool favorite = false}) {
  final now = DateTime.now();
  return ImPhotoRef(
    id: '$name-$index',
    createdAt: DateTime(now.year, now.month, now.day).subtract(Duration(days: daysAgo, hours: index)),
    image: sampleImage(name),
    width: 760,
    height: 1010,
    isFavorite: favorite,
  );
}

ImMemoryRef sampleMemory(String name, {required int yearsAgo, List<String>? others}) {
  final now = DateTime.now();
  final date = DateTime(now.year - yearsAgo, now.month, now.day);
  final photos = [
    samplePhoto(name),
    for (var i = 0; i < (others?.length ?? 0); i++) samplePhoto(others![i], index: i + 1),
  ];
  return ImMemoryRef(
    id: 'memory-$name-$yearsAgo',
    title: '${date.year}',
    subtitle: '',
    date: date,
    cover: photos.first,
    photos: photos,
  );
}

ImHomeData sampleHomeData({String userName = '家豪'}) {
  final memories = [
    sampleMemory('seaside', yearsAgo: 3, others: ['picnic', 'lake', 'flowers']),
    sampleMemory('picnic', yearsAgo: 1, others: ['coffee', 'cat']),
    sampleMemory('cat', yearsAgo: 5),
  ];
  final recent = [
    samplePhoto('cat', daysAgo: 0, index: 1),
    samplePhoto('coffee', daysAgo: 0, index: 2),
    samplePhoto('rain', daysAgo: 1, index: 1),
    samplePhoto('flowers', daysAgo: 2, index: 1),
    samplePhoto('forest', daysAgo: 3, index: 1),
    samplePhoto('birthday', daysAgo: 4, index: 1),
    samplePhoto('lake', daysAgo: 5, index: 1),
    samplePhoto('picnic', daysAgo: 6, index: 1),
  ];
  return ImHomeData(
    userName: userName,
    hero: memories.first.cover,
    heroIsMemory: true,
    memories: memories,
    recent: recent,
    totalPhotos: 1284,
    lastSevenDays: const [true, true, false, true, true, true, true],
    avatar: null,
    backup: sampleBackup(),
  );
}

ImBackupSummary sampleBackup({
  bool enabled = true,
  bool syncing = false,
  int processing = 0,
  int uploading = 0,
  int failed = 0,
}) {
  return ImBackupSummary(
    enabled: enabled,
    total: 1284,
    backedUp: 1102,
    remaining: 182,
    processing: processing,
    uploading: uploading,
    syncing: syncing,
    failed: failed,
    currentName: 'IMG_20261124_183201.jpg',
    currentProgress: 0.46,
  );
}

List<ImBackupUpload> sampleUploads() => const [
  ImBackupUpload(name: 'IMG_20261124_183201.jpg', progress: 0.46, speed: '2.4 MB/s'),
  ImBackupUpload(name: 'IMG_20261124_183156.jpg', progress: 0.12, speed: '1.8 MB/s'),
  ImBackupUpload(name: 'PXL_20261123_092455.mp4', progress: 0.04, speed: '3.1 MB/s'),
];

List<ImLanguageOption> sampleLanguages() => const [
  ImLanguageOption(name: 'Chinese Simplified', code: 'zh-Hans', locale: Locale('zh', 'CN'), selected: true),
  ImLanguageOption(name: 'English', code: 'en', locale: Locale('en'), selected: false),
  ImLanguageOption(name: 'Japanese', code: 'ja', locale: Locale('ja'), selected: false),
  ImLanguageOption(name: 'French', code: 'fr', locale: Locale('fr'), selected: false),
  ImLanguageOption(name: 'German', code: 'de', locale: Locale('de'), selected: false),
  ImLanguageOption(name: 'Korean', code: 'ko', locale: Locale('ko'), selected: false),
  ImLanguageOption(name: 'Spanish', code: 'es', locale: Locale('es'), selected: false),
  ImLanguageOption(
    name: 'Traditional Chinese',
    code: 'zh-Hant',
    locale: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    selected: false,
  ),
];

ImLibraryData sampleLibraryData() {
  final now = DateTime.now();
  final days = [0, 1, 2, 4, 7, 12];
  final names = ['cat', 'coffee', 'rain', 'flowers', 'forest', 'birthday', 'lake', 'picnic', 'seaside'];
  final groups = <ImDayGroup>[];
  var cursor = 0;
  for (var d = 0; d < days.length; d++) {
    final count = d == 0 ? 5 : (d % 2 == 0 ? 4 : 3);
    final photos = <ImPhotoRef>[];
    for (var i = 0; i < count; i++) {
      final name = names[cursor % names.length];
      cursor++;
      final day = DateTime(now.year, now.month, now.day).subtract(Duration(days: days[d]));
      photos.add(
        ImPhotoRef(
          id: '$name-lib-$d-$i',
          createdAt: day.subtract(Duration(hours: 9 + i)),
          image: sampleImage(name),
          width: 760,
          height: 1010,
          isFavorite: i == 1 && d == 2,
          isVideo: d == 3 && i == 0,
          duration: d == 3 && i == 0 ? const Duration(seconds: 42) : null,
        ),
      );
    }
    groups.add(
      ImDayGroup(
        day: DateTime(now.year, now.month, now.day).subtract(Duration(days: days[d])),
        photos: photos,
      ),
    );
  }
  return ImLibraryData(groups: groups, total: 1284, hasMore: true);
}

List<ImAlbumRef> sampleAlbums() {
  return [
    ImAlbumRef(
      id: 'a1',
      name: '海边与远方',
      photoCount: 46,
      cover: samplePhoto('seaside'),
      description: '沿着海岸线一直走，直到太阳落下去。',
    ),
    ImAlbumRef(
      id: 'a2',
      name: '两个人的厨房',
      photoCount: 28,
      cover: samplePhoto('coffee'),
      isShared: true,
      ownerName: '林夏',
      description: '周末的早餐、烤坏的面包和慢慢喝完的咖啡。',
    ),
    ImAlbumRef(id: 'a3', name: '2024 的冬天', photoCount: 63, cover: samplePhoto('rain')),
    ImAlbumRef(id: 'a4', name: '猫的日子', photoCount: 17, cover: samplePhoto('cat')),
  ];
}

List<ImPhotoRef> sampleAlbumPhotos(String cover) {
  final names = [cover, 'picnic', 'flowers', 'forest', 'lake', 'birthday'];
  return [for (var i = 0; i < names.length; i++) samplePhoto(names[i], daysAgo: i * 3, index: 40 + i)];
}

List<ImPersonRef> samplePeople() {
  const names = ['林夏', '阿哲', '外婆', '小满', '江川', '老周'];
  return [
    for (var i = 0; i < names.length; i++)
      ImPersonRef(
        id: 'p$i',
        name: names[i],
        image: FileImage(File('${Directory.current.path}/test/imemory/samples/portrait_${i + 1}.jpg')),
        photoCount: 24 + i * 9,
      ),
  ];
}

ImPersonRef sampleUnnamedPerson() => ImPersonRef(
  id: 'p9',
  name: '',
  image: FileImage(File('${Directory.current.path}/test/imemory/samples/portrait_6.jpg')),
  photoCount: 12,
);

ImUserSummary sampleSettingsUser() => const ImUserSummary(
  name: '家豪',
  email: 'jiahao@wengreen.local',
  moments: 1284,
  usedBytes: 42 * 1024 * 1024 * 1024,
  quotaBytes: 200 * 1024 * 1024 * 1024,
);
