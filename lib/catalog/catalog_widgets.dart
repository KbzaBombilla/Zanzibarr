import 'package:flutter/material.dart';

import '../settings/http_user_agent.dart';

/// Ağdan gelen katalog görseli (afiş, fon, profil fotoğrafı).
///
/// Yol yoksa ya da indirme başarısız olursa yer tutucu simge gösterilir;
/// katalog ekranları bu yüzden çevrimdışıyken de okunur kalır.
class CatalogPoster extends StatelessWidget {
  const CatalogPoster({
    super.key,
    required this.path,
    required this.icon,
    this.fit = BoxFit.cover,
    this.iconSize = 28,
  });

  final String? path;
  final IconData icon;
  final BoxFit fit;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fallback = ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          icon,
          color: theme.colorScheme.onSurfaceVariant,
          size: iconSize,
        ),
      ),
    );
    final url = path;
    if (url == null) return fallback;
    return Image.network(
      url,
      headers: httpUserAgentHeaders,
      fit: fit,
      errorBuilder: (_, _, _) => fallback,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : fallback,
    );
  }
}
