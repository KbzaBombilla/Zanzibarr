/// Memoize a read-only projection until one of its immutable inputs changes.
/// Keys are records of catalog snapshots and committed metadata revisions.
class CatalogProjection<T> {
  Object? _key;
  T? _value;
  T get(Object key, T Function() compute) {
    if (_key == key) return _value as T;
    final value = compute();
    _key = key;
    _value = value;
    return value;
  }
}

/// Exact identity index. IMDb wins whenever both records know IMDb;
/// otherwise compare TMDB. Preserve insertion order if either route matches.
class ExactCatalogIndex<T> {
  final _imdb = <String, (int, T)>{};
  final _tmdb = <int, (int, T)>{};
  final _tmdbWithoutImdb = <int, (int, T)>{};
  int _ordinal = 0;

  void add(T value, {String? imdb, int? tmdb}) {
    final row = (_ordinal++, value);
    if (imdb != null) _imdb.putIfAbsent(imdb, () => row);
    if (tmdb != null && tmdb > 0) {
      _tmdb.putIfAbsent(tmdb, () => row);
      if (imdb == null) _tmdbWithoutImdb.putIfAbsent(tmdb, () => row);
    }
  }

  T? find({String? imdb, int? tmdb}) {
    final a = imdb == null ? null : _imdb[imdb];
    final b = tmdb == null ? null :
        (imdb == null ? _tmdb[tmdb] : _tmdbWithoutImdb[tmdb]);
    if (a == null) return b?.$2;
    if (b == null) return a.$2;
    return a.$1 <= b.$1 ? a.$2 : b.$2;
  }
}
