import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/marea_theme.dart';
import 'addon_catalog_client.dart';
import 'addon_catalog_session.dart';
import 'addon_catalog_preference.dart';
import 'addon_vps_catalog.dart';
import 'addon_title_details.dart';

/// Enabled in the experimental addons build only, not in stable Marea.
const addonsPreviewEnabled = bool.fromEnvironment('MAREA_ADDONS_PREVIEW');

class AddonLibraryPreviewScreen extends StatefulWidget {
  const AddonLibraryPreviewScreen({super.key, this.client, this.storage});
  final AddonCatalogClient? client;
  final FlutterSecureStorage? storage;

  @override
  State<AddonLibraryPreviewScreen> createState() =>
      _AddonLibraryPreviewScreenState();
}

class _AddonLibraryPreviewScreenState extends State<AddonLibraryPreviewScreen> {
  static const _key = addonManifestStorageKey;
  late final AddonCatalogClient _client = widget.client ?? AddonCatalogClient();
  late final FlutterSecureStorage _storage =
      widget.storage ?? const FlutterSecureStorage();
  final _url = TextEditingController();
  final _search = TextEditingController();
  Uri? _manifestUrl;
  AddonManifest? _manifest;
  AddonCatalog? _catalog;
  List<AddonTitle> _titles = const [];
  int? _nextSkip;
  String? _error;
  String _activeSearch = '';
  bool _busy = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    final generation = _generation;
    try {
      if (!await AddonCatalogPreference.read(_storage)) return;
      final saved = await _storage.read(key: _key);
      if (mounted && generation == _generation && saved != null && saved.isNotEmpty) {
        await _connect(saved, persist: false);
      }
    } catch (_) {
      // Secure storage is optional; no cleartext fallback.
    }
  }

  Future<void> _connect(String value, {bool persist = true}) async {
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uri = AddonCatalogClient.parseManifestUrl(value);
      final manifest = await _client.manifest(uri);
      if (!mounted || generation != _generation) return;
      if (manifest.catalogs.isEmpty) {
        throw const AddonCatalogException('Este addon no declara catálogos compatibles de películas o series.');
      }
      String? warning;
      if (persist) {
        try {
          await _storage.write(key: _key, value: uri.toString());
        } catch (_) {
          warning = 'No se pudo guardar la URL de forma segura. Solo se usará en esta sesión.';
        }
      }
      if (!mounted || generation != _generation) return;
      _url.clear();
      _search.clear();
      final catalog = manifest.catalogs.firstWhere((c) => !c.searchRequired,
          orElse: () => manifest.catalogs.first);
      setState(() {
        _manifestUrl = uri;
        _manifest = manifest;
        _catalog = catalog;
        _titles = const [];
        _nextSkip = null;
        _activeSearch = '';
        _busy = false;
        _error = warning;
      });
      if (!catalog.searchRequired) await _load();
    } on AddonCatalogException catch (error) {
      if (mounted && generation == _generation) setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  Future<void> _load({bool append = false}) async {
    final catalog = _catalog;
    final uri = _manifestUrl;
    if (catalog == null || uri == null || (append && _nextSkip == null)) return;
    final query = catalog.search ? (append ? _activeSearch : _search.text.trim()) : '';
    final skip = append ? _nextSkip! : 0;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      if (!append) {
        _activeSearch = query;
        _titles = const [];
        _nextSkip = null;
      }
    });
    try {
      final page = await _client.page(uri, catalog, skip: skip, search: query);
      if (!mounted || generation != _generation) return;
      final unique = <String, AddonTitle>{
        if (append) for (final title in _titles) '${title.type}:${title.id}': title,
        for (final title in page.titles) '${title.type}:${title.id}': title,
      };
      setState(() {
        _nextSkip = append && unique.length == _titles.length ? null : page.nextSkip;
        _titles = unique.values.toList(growable: false);
        _busy = false;
      });
    } on AddonCatalogException catch (error) {
      if (mounted && generation == _generation) setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  void _select(AddonCatalog? catalog) {
    if (catalog == null || _busy) return;
    _generation++;
    _search.clear();
    setState(() {
      _catalog = catalog;
      _titles = const [];
      _nextSkip = null;
      _error = null;
      _activeSearch = '';
    });
    if (!catalog.searchRequired) unawaited(_load());
  }

  Future<void> _forget() async {
    final generation = ++_generation;
    final oldManifest = _manifestUrl;
    setState(() {
      _manifestUrl = null;
      _manifest = null;
      _catalog = null;
      _titles = const [];
      _nextSkip = null;
      _busy = false;
      _error = null;
    });
    try {
      await _storage.delete(key: _key);
      if (oldManifest != null) {
        final scope = await addonLocalScope(oldManifest, _storage);
        await _storage.delete(key: AddonVpsConfig.storageKey(scope));
      }
    } catch (_) {
      if (mounted && generation == _generation) setState(() {
        _error = 'No se pudo borrar la URL del almacén seguro.';
      });
    }
  }

  Future<void> _configureVps() async {
    final manifest = _manifestUrl;
    if (manifest == null) return;
    try {
      final scope = await addonLocalScope(manifest, _storage);
      final previous = await AddonVpsConfig.read(_storage, scope);
      if (!mounted) return;
      final address = TextEditingController(text: previous?.base.toString() ?? '');
      final token = TextEditingController();
      try {
        final choice = await showDialog<String>(context: context, builder: (context) =>
          AlertDialog(title: const Text('Servidor privado de catálogo'),
            content: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min, children: [
                const Text('Opcional. Marea reutiliza el catálogo guardado en tu servidor sin volver a escanearlo. La reproducción sigue utilizando el addon. Si lo desactivas, Marea vuelve al modo directo.'),
                TextField(controller: address, keyboardType: TextInputType.url,
                  autocorrect: false, decoration: const InputDecoration(labelText: 'Dirección HTTPS del servidor')),
                TextField(controller: token, obscureText: true,
                  enableSuggestions: false, autocorrect: false,
                  decoration: InputDecoration(labelText: 'Token privado',
                    hintText: previous == null ? null : 'Vacío: conservar si no cambia la dirección')),
              ],
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
              if (previous != null) TextButton(onPressed: () => Navigator.pop(context, 'remove'),
                child: const Text('Desactivar')),
              FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Guardar')),
            ],
          ));
        if (!mounted || choice == null) return;
        if (choice == 'remove') {
          await _storage.delete(key: AddonVpsConfig.storageKey(scope));
        } else {
          var value = token.text;
          if (value.trim().isEmpty && previous != null &&
              (address.text.trim() == previous.base.toString() ||
                  address.text.trim() == '${previous.base}/')) value = previous.token;
          await AddonVpsConfig(address.text, value).save(_storage, scope);
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(choice == 'remove' ? 'Servidor desactivado.' :
              'Servidor guardado. Se comprobará al volver al catálogo.')));
      } finally {
        address.dispose();
        token.dispose();
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudo guardar. Revisa la dirección HTTPS y el token.')));
    }
  }

  @override
  void dispose() {
    _generation++;
    _url.dispose();
    _search.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  void _details(AddonTitle title) {
    final uri = _manifestUrl;
    final manifest = _manifest;
    if (uri == null || manifest == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AddonTitleDetails(client: _client, uri: uri,
          manifest: manifest, title: title),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final manifest = _manifest;
    final catalog = _catalog;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Addons'),
        actions: [
          if (manifest != null)
            IconButton(
              tooltip: 'Olvidar addon',
              icon: const Icon(Icons.link_off),
              onPressed: _busy ? null : _forget,
            ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: MareaTheme.backdrop(theme.brightness)),
        child: SafeArea(
          top: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18,10,18,14),
                sliver: SliverToBoxAdapter(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(manifest?.name ?? 'Conectar un addon',
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(manifest == null
                        ? 'Añade la dirección de instalación de un catálogo autorizado. La URL se guarda solo en el almacén seguro de este dispositivo.'
                        : 'Catálogo externo · No se copia ni modifica tu biblioteca R2.'),
                    if (manifest == null) ...[
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('addon-install-url'),
                        controller: _url,
                        obscureText: true,
                        keyboardType: TextInputType.url,
                        enableSuggestions: false,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'URL de instalación (manifest.json)',
                          prefixIcon: Icon(Icons.link),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        key: const ValueKey('addon-connect'),
                        onPressed: _busy ? null : () => unawaited(_connect(_url.text)),
                        icon: const Icon(Icons.extension_outlined),
                        label: const Text('Conectar'),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(onPressed: _busy ? null : _configureVps,
                        icon: const Icon(Icons.storage), label: const Text('Servidor privado de catálogo')),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<AddonCatalog>(
                        key: ValueKey(catalog?.id),
                        initialValue: catalog,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Catálogo'),
                        items: [
                          for (final c in manifest.catalogs)
                            DropdownMenuItem(value: c, child: Text(
                              '${c.name} · ${c.type == 'series' ? 'Series' : 'Películas'}',
                              overflow: TextOverflow.ellipsis,
                            )),
                        ],
                        onChanged: _busy ? null : _select,
                      ),
                      if (catalog?.search == true) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _search,
                          decoration: InputDecoration(
                            labelText: 'Buscar en el addon',
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.search),
                              onPressed: _busy ? null : () => unawaited(_load()),
                            ),
                          ),
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) { if (!_busy) unawaited(_load()); },
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text('${_titles.length} títulos',style: theme.textTheme.titleMedium),
                      if (catalog?.skip == false)
                        const Text('El proveedor no anuncia más páginas.'),
                      if (_nextSkip != null)
                        const Text('Títulos cargados hasta ahora. Hay más páginas disponibles.'),
                    ],
                    if (_busy) const Padding(padding: EdgeInsets.symmetric(vertical: 12),child: LinearProgressIndicator()),
                    if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(_error!,style: TextStyle(color:theme.colorScheme.error))),
                  ],
                )),
              ),
              if (manifest != null && _titles.isEmpty && !_busy && _error == null)
                const SliverToBoxAdapter(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No hay títulos en esta página.')),
                )),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18,0,18,18),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 226, mainAxisExtent: 242,
                    crossAxisSpacing: 12, mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final title = _titles[i];
                    const fallback = ColoredBox(
                      color: Color(0xFF253543),
                      child: Center(child: Icon(Icons.movie_outlined,size: 50,color: Colors.white60)),
                    );
                    return Material(
                      key: ValueKey('addon-title-${title.id}'),
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _details(title),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: title.poster == null ? fallback : Image.network(
                            title.poster.toString(), fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => fallback,
                          )),
                          Padding(padding: const EdgeInsets.all(9),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(title.name,maxLines: 1,overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall),
                              const SizedBox(height: 4),
                              Text(title.releaseInfo ?? (title.type == 'series' ? 'Serie' : 'Película'),
                                  maxLines: 1,overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall),
                              const SizedBox(height: 4),
                              Text('ADDON',style: theme.textTheme.labelSmall?.copyWith(
                                color: MareaColors.lagoon,fontWeight: FontWeight.bold)),
                            ]),
                          ),
                        ]),
                      ),
                    );
                  }, childCount: _titles.length),
                ),
              ),
              if (_nextSkip != null)
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.fromLTRB(18,0,18,28),
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => unawaited(_load(append: true)),
                    child: const Text('Cargar más'),
                  ),
                )),
            ],
          ),
        ),
      ),
    );
  }
}
