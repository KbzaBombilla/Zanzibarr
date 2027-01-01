import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'addon_catalog_preference.dart';

/// Settings rows for the mobile catalog. The install URL is not removed by
/// disabling the source; the configuration route is dormant until enabled.
class AddonCatalogSettings extends StatefulWidget {
  const AddonCatalogSettings({super.key, required this.onOpenSources,
    this.storage = const FlutterSecureStorage()});

  final VoidCallback onOpenSources;
  final FlutterSecureStorage storage;

  @override
  State<AddonCatalogSettings> createState() => _AddonCatalogSettingsState();
}

class _AddonCatalogSettingsState extends State<AddonCatalogSettings> {
  bool _enabled = false;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      _enabled = await AddonCatalogPreference.read(widget.storage);
    } catch (_) {
      // Fail closed until the user can read/write the setting.
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setEnabled(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AddonCatalogPreference.save(value, widget.storage);
      _enabled = value;
    } catch (_) {
      if (mounted) {
        final es = Localizations.localeOf(context).languageCode == 'es';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
            es ? 'No se pudo guardar el ajuste.' : 'Could not save setting.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SwitchListTile(
        key: const ValueKey('addon-catalog-enabled'),
        secondary: const Icon(Icons.extension_outlined),
        title: Text(es ? 'Catálogo de Stremio' : 'Stremio catalog'),
        subtitle: Text(es ? 'Integrar fuentes externas con tu biblioteca' :
            'Include external sources in your library'),
        value: _enabled,
        onChanged: _busy ? null : _setEnabled,
      ),
      ListTile(
        key: const ValueKey('addon-configure-sources'),
        leading: const Icon(Icons.link_rounded),
        title: Text(es ? 'Fuentes de contenido' : 'Content sources'),
        subtitle: Text(_enabled
            ? (es ? 'Configurar addon' : 'Configure addon')
            : (es ? 'Desactivadas · configuración conservada' :
                'Disabled · configuration kept')),
        enabled: _enabled && !_busy,
        onTap: _enabled && !_busy ? widget.onOpenSources : null,
      ),
    ]);
  }
}
