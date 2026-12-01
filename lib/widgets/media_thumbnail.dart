import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_colors.dart';
import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// A bordered thumbnail with a friendly fallback while it loads (or when the
/// remote image is missing). Used by the download sheet, queue and library.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.url,
    this.width = 64,
    this.height = 64,
    this.icon = Icons.album_outlined,
    this.radius = CassetteRadii.sm,
  });

  final String? url;
  final double width;
  final double height;
  final IconData icon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: url == null || url!.isEmpty
          ? _fallback(c)
          : Image.network(
              url!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _fallback(c),
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.accent,
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _fallback(CassetteColors c) {
    return Center(
      child: Icon(icon, size: height * 0.42, color: c.inkMuted),
    );
  }
}
