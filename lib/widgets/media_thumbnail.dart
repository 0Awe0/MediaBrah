import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_colors.dart';
import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// A bordered thumbnail with a friendly fallback while it loads (or when the
/// remote image is missing). Used by the download sheet, queue and library.
/// Supports both remote URLs and local file paths.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    this.url,
    this.filePath,
    this.width = 64,
    this.height = 64,
    this.icon = Icons.album_outlined,
    this.radius = CassetteRadii.sm,
    this.showLoadingIndicator = true,
  });

  final String? url;
  final String? filePath;
  final double width;
  final double height;
  final IconData icon;
  final double radius;
  final bool showLoadingIndicator;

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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.devicePixelRatioOf(context);
          final pixelWidth = (constraints.maxWidth * scale)
              .clamp(1, 2048)
              .ceil();
          final pixelHeight = (constraints.maxHeight * scale)
              .clamp(1, 2048)
              .ceil();
          return _buildImage(c, pixelWidth, pixelHeight);
        },
      ),
    );
  }

  Widget _buildImage(CassetteColors c, int pixelWidth, int pixelHeight) {
    ImageProvider<Object> sized(ImageProvider<Object> source) => ResizeImage(
      source,
      width: pixelWidth,
      height: pixelHeight,
      policy: ResizeImagePolicy.fit,
    );

    Widget networkOrFallback() {
      if (url == null || url!.isEmpty) return _fallback(c);
      return Image(
        image: sized(NetworkImage(url!)),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _fallback(c),
        frameBuilder: (context, child, frame, synchronouslyLoaded) {
          if (synchronouslyLoaded || frame != null) return child;
          if (!showLoadingIndicator) return _fallback(c);
          return Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
            ),
          );
        },
      );
    }

    if (filePath == null || filePath!.isEmpty) return networkOrFallback();
    return Image(
      image: sized(FileImage(File(filePath!))),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => networkOrFallback(),
      frameBuilder: showLoadingIndicator
          ? null
          : (_, child, frame, synchronouslyLoaded) =>
                synchronouslyLoaded || frame != null ? child : _fallback(c),
    );
  }

  Widget _fallback(CassetteColors c) {
    return Center(
      child: Icon(icon, size: height * 0.42, color: c.inkMuted),
    );
  }
}
