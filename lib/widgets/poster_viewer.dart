import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'poster.dart';

/// Открывает постер на весь экран: затемнённый фон, зум/панорама, тап — закрыть.
void openPosterViewer(BuildContext context,
    {required String title, String? url, Object? heroTag}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      // Тап обрабатывает GestureDetector внутри (весь экран) — барьер
      // недостижим, а dismissible без semanticsLabel роняет debug-ассерт.
      pageBuilder: (_, anim, _) => FadeTransition(
        opacity: anim,
        child: _PosterViewer(title: title, url: url, heroTag: heroTag),
      ),
    ),
  );
}

class _PosterViewer extends StatelessWidget {
  final String title;
  final String? url;
  final Object? heroTag;
  const _PosterViewer({required this.title, this.url, this.heroTag});

  @override
  Widget build(BuildContext context) {
    Widget image = url != null && url!.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: url!,
            fit: BoxFit.contain,
            placeholder: (c, _) => const Center(
                child: CircularProgressIndicator(color: Colors.white70)),
            errorWidget: (c, u, e) =>
                Poster(title: title, width: 260, radius: 20),
          )
        : Poster(title: title, width: 260, radius: 20);
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        onTap: () => Navigator.of(context).maybePop(),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                maxScale: 5,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: image,
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Открывает фото на весь экран с листанием между ними: свайп — соседнее
/// фото, щипок — зум, тап — закрыть. [onPage] сообщает, на каком фото
/// закрыли, чтобы шапка встала на него же.
void openPhotoGallery(
  BuildContext context, {
  required List<String> urls,
  required int initial,
  required String title,
  ValueChanged<int>? onPage,
}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (_, anim, _) => FadeTransition(
        opacity: anim,
        child: _PhotoGallery(
          urls: urls,
          initial: initial,
          title: title,
          onPage: onPage,
        ),
      ),
    ),
  );
}

class _PhotoGallery extends StatefulWidget {
  final List<String> urls;
  final int initial;
  final String title;
  final ValueChanged<int>? onPage;
  const _PhotoGallery({
    required this.urls,
    required this.initial,
    required this.title,
    this.onPage,
  });

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        onTap: () => Navigator.of(context).maybePop(),
        child: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: widget.urls.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                widget.onPage?.call(i);
              },
              itemBuilder: (context, i) => InteractiveViewer(
                maxScale: 5,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CachedNetworkImage(
                    imageUrl: widget.urls[i],
                    fit: BoxFit.contain,
                    placeholder: (c, _) => const Center(
                      child: CircularProgressIndicator(color: Colors.white70),
                    ),
                    errorWidget: (c, u, e) => Center(
                      child: Poster(title: widget.title, width: 260, radius: 20),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.urls.length > 1)
              Positioned(
                top: top + 16,
                left: 16,
                child: PhotoCounter(index: _index, total: widget.urls.length),
              ),
            Positioned(
              top: top + 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Таблетка «3 / 12» поверх фото.
class PhotoCounter extends StatelessWidget {
  final int index;
  final int total;
  const PhotoCounter({super.key, required this.index, required this.total});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '${index + 1} / $total',
      style: const TextStyle(
        fontFamily: AppTheme.bodyFont,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
  );
}
