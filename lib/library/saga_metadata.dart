import 'dart:math' as math;

import '../catalog/catalog_service.dart';
import '../metadata/metadata_service.dart';

/// Read-only, exact-movie metadata for the selected saga. No catalogue or
/// playback state is changed. Existing metadata cache and HTTP concurrency
/// guard are shared with the rest of Marea.
class SagaMetadataLoader {
  SagaMetadataLoader({
    MetadataService? metadata,
    CatalogService Function()? createCatalog,
  }) : _metadata = metadata ?? MetadataService.shared,
       _createCatalog = createCatalog ?? CatalogService.new;

  final MetadataService _metadata;
  final CatalogService Function() _createCatalog;

  static MediaMetadata fromSummary(CatalogTitle title) => MediaMetadata(
    tmdbId: title.tmdbId.toString(),
    mediaType: title.mediaType,
    title: title.title,
    year: title.year,
    posterPath: title.posterPath,
  );

  Future<void> load({
    required Iterable<int> ids,
    required String language,
    int? collectionId,
    required void Function(int, MediaMetadata) onTitle,
    bool Function()? isActive,
  }) async {
    bool alive() => isActive?.call() ?? true;
    final ordered = ids.where((id) => id > 0).toSet().toList();
    if (ordered.isEmpty || !alive()) return;
    await _metadata.ensureReady();
    if (!alive()) return;

    final resolved = <int, MediaMetadata>{};
    void publish(int id, MediaMetadata data) {
      if (!MetadataService.isSagaMovie(data, id)) return;
      resolved[id] = data;
      if (alive()) onTitle(id, data);
    }

    // Render successful cached records immediately, before any HTTP request.
    for (final id in ordered) {
      final cached = _metadata.cachedSagaMovie(id, language: language);
      if (cached != null) publish(id, cached);
    }
    bool needsPoster(int id) => resolved[id]?.posterUrl() == null;
    if (!_metadata.isActive || !ordered.any(needsPoster) || !alive()) {
      return;
    }

    // One request can fill an official collection. A partial response,
    // a missing poster, or an HTTP error still falls back to exact movie IDs.
    if (collectionId != null && collectionId > 0) {
      final catalog = _createCatalog();
      try {
        final parts = await catalog.collectionParts(
          collectionId,
          language: language,
        );
        final requested = ordered.toSet();
        for (final part in parts) {
          if (!requested.contains(part.tmdbId) ||
              !part.isMovie ||
              !needsPoster(part.tmdbId)) {
            continue;
          }
          final data = fromSummary(part);
          _metadata.rememberSagaMovie(data, language: language);
          publish(part.tmdbId, data);
        }
      } catch (_) {
        // A collection failure must not discard the rest of the saga.
      } finally {
        catalog.dispose();
      }
    }

    final pending = ordered.where(needsPoster).toList();
    var next = 0;
    Future<void> worker() async {
      while (alive() && next < pending.length) {
        final id = pending[next++];
        try {
          // Existing by-ID lookup includes the localized image list and
          // falls back to unlabelled/English posters. No arbitrary cap on
          // large curated sagas; only three requests at a time.
          final data = await _metadata.lookupById(
            tmdbId: id,
            language: language,
            requirePoster: true,
          );
          if (data != null) publish(id, data);
        } catch (_) {
          // An individual failed lookup cannot stop the remaining films.
        }
      }
    }

    await Future.wait(
      List.generate(math.min(3, pending.length), (_) => worker()),
    );
  }
}
