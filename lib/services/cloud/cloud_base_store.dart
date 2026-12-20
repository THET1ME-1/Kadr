import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Версия записи, какой телефон её последний раз видел в облаке: ревизия,
/// отпечаток и сама запись (null — в облаке удалена). Это база трёхстороннего
/// слияния: по ней видно, что с тех пор поменялось и что удалено.
class CloudBaseEntry {
  final int rev;
  final String? fingerprint;
  final Map<String, dynamic>? data;
  const CloudBaseEntry(this.rev, this.fingerprint, this.data);

  Map<String, dynamic> toJson() => {
    'rev': rev,
    if (fingerprint != null) 'fp': fingerprint,
    if (data != null) 'data': data,
  };

  factory CloudBaseEntry.fromJson(Map<String, dynamic> j) => CloudBaseEntry(
    (j['rev'] as num).toInt(),
    j['fp'] as String?,
    (j['data'] as Map?)?.cast<String, dynamic>(),
  );
}

/// База облака на телефоне: ревизия, до которой забраны изменения, и версии
/// записей. Лежит файлом рядом с библиотекой (`cloud_base.json`); без файла
/// (тесты) живёт в памяти.
class CloudBase {
  final File? file;
  int rev = 0;

  /// Аккаунт, чьё облако описывает база. Другой аккаунт — другая база.
  String? account;
  final Map<String, CloudBaseEntry> items = {};

  CloudBase([this.file]);

  bool get isEmpty => rev == 0 && items.isEmpty;

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      rev = (j['rev'] as num?)?.toInt() ?? 0;
      account = j['account'] as String?;
      items
        ..clear()
        ..addAll({
          for (final e in ((j['items'] as Map?) ?? const {}).entries)
            '${e.key}': CloudBaseEntry.fromJson(
              (e.value as Map).cast<String, dynamic>(),
            ),
        });
    } catch (e) {
      // Битая база не страшна: следующий круг сольёт всё как в первый раз,
      // объединением, и ничего не потеряет.
      debugPrint('CloudBase: база не читается, начинаю заново: $e');
      clear();
    }
  }

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'rev': rev,
        'account': ?account,
        'items': {for (final e in items.entries) e.key: e.value.toJson()},
      }),
      flush: true,
    );
    await tmp.rename(f.path);
  }

  void clear() {
    rev = 0;
    account = null;
    items.clear();
  }
}
