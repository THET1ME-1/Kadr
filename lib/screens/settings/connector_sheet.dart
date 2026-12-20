import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../services/cloud/cloud_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/button_pair.dart';
import 'settings_sheets.dart';

/// Лист «Claude»: ссылка коннектора, по которой Claude читает и правит облако.
/// Ключ в ссылке сервер хранит хешем, поэтому ссылка видна один раз — сразу
/// после выдачи. Новая ссылка отзывает старую.
Future<void> showConnectorSheet(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: scheme.surfaceContainer,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _ConnectorSheet(),
  );
}

class _ConnectorSheet extends StatefulWidget {
  const _ConnectorSheet();

  @override
  State<_ConnectorSheet> createState() => _ConnectorSheetState();
}

class _ConnectorSheetState extends State<_ConnectorSheet> {
  bool? _active;
  String? _url;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final active = await CloudApi.instance.connectorActive();
      if (mounted) setState(() => _active = active);
    } on CloudException {
      if (mounted) setState(() => _active = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on CloudException {
      if (mounted) showSettingsSnack(context, tr('cloud_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() => _run(() async {
    final url = await CloudApi.instance.createConnector();
    if (!mounted) return;
    setState(() {
      _url = url;
      _active = true;
    });
  });

  Future<void> _revoke() => _run(() async {
    await CloudApi.instance.revokeConnector();
    if (!mounted) return;
    setState(() {
      _url = null;
      _active = false;
    });
  });

  Future<void> _copy() async {
    final url = _url;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showSettingsSnack(context, tr('cloud_link_copied'));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = _url;
    final active = _active;
    final text = TextStyle(
      fontFamily: AppTheme.bodyFont,
      fontSize: 14,
      height: 1.4,
      color: scheme.onSurfaceVariant,
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('cloud_claude'),
              style: TextStyle(
                fontFamily: AppTheme.displayFont,
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(tr('cloud_link_hint'), style: text),
            const SizedBox(height: 16),
            if (active == null)
              const Center(child: CircularProgressIndicator())
            else if (url != null) ...[
              // Ссылку видно один раз: даём её прочитать и скопировать.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SelectableText(
                  url,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 13,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ButtonPair(
                secondaryLabel: tr('cloud_link_revoke'),
                onSecondary: _busy ? null : _revoke,
                primaryLabel: tr('cloud_link_copy'),
                primaryIcon: Icons.copy_rounded,
                onPrimary: _copy,
              ),
            ] else if (active) ...[
              Text(tr('cloud_link_active'), style: text),
              const SizedBox(height: 16),
              ButtonPair(
                secondaryLabel: tr('cloud_link_revoke'),
                onSecondary: _busy ? null : _revoke,
                primaryLabel: tr('cloud_link_new'),
                primaryIcon: Icons.link_rounded,
                onPrimary: _busy ? null : _create,
              ),
            ] else
              FilledButton.icon(
                onPressed: _busy ? null : _create,
                icon: const Icon(Icons.link_rounded),
                label: Text(tr('cloud_link_get')),
              ),
          ],
        ),
      ),
    );
  }
}
