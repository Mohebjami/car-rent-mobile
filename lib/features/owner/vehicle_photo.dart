import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui.dart';
import '../fleet/domain.dart';

/// Edits always use the picked pixels, including when reopening a saved crop.
class VehiclePhoto {
  const VehiclePhoto(this.source, this.original, {this.edit});

  final XFile source;
  final Uint8List original;
  final ({Uint8List bytes, Rect window, double zoom, double ratio})? edit;

  Uint8List get preview => edit?.bytes ?? original;

  MultipartFile upload() => MultipartFile.fromBytes(
    preview,
    filename: edit != null
        ? 'vehicle.png'
        : source.name.contains('.')
        ? source.name
        : 'vehicle.jpg',
  );
}

Rect photoWindow(Size image, double ratio, double zoom, Offset center) {
  final fit = applyBoxFit(BoxFit.cover, image, Size(ratio, 1)).source / zoom;
  return Rect.fromLTWH(
    (center.dx - fit.width / 2).clamp(0, image.width - fit.width),
    (center.dy - fit.height / 2).clamp(0, image.height - fit.height),
    fit.width,
    fit.height,
  );
}

class _PhotoPainter extends CustomPainter {
  const _PhotoPainter(this.image, this.window);
  final ui.Image image;
  final Rect window;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      window,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      image != old.image || window != old.window;
}

/// Render the same source rectangle as the preview, without controls or guides.
Future<Uint8List> renderPhoto(ui.Image image, Rect window) async {
  final recorder = ui.PictureRecorder();
  final width = window.width.round().clamp(1, 1550);
  final height = (width / window.size.aspectRatio).round().clamp(1, 1000);
  _PhotoPainter(
    image,
    window,
  ).paint(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  try {
    final output = await picture.toImage(width, height);
    try {
      final data = await output.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw const FormatException('File unreadable');
      if (data.lengthInBytes > 5 * 1024 * 1024) {
        throw const FormatException('File too large');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      output.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class PhotoEditor extends StatefulWidget {
  const PhotoEditor(this.photo, {super.key});
  final VehiclePhoto photo;

  @override
  State<PhotoEditor> createState() => _PhotoEditorState();
}

class _PhotoEditorState extends State<PhotoEditor> {
  ui.Image? image;
  late Size size;
  late Rect window;
  late double zoom, ratio;
  double startZoom = 1;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final decoded = await decodeImageFromList(widget.photo.original);
      if (!mounted) {
        decoded.dispose();
        return;
      }
      final edit = widget.photo.edit;
      setState(() {
        image = decoded;
        size = Size(decoded.width.toDouble(), decoded.height.toDouble());
        zoom = edit?.zoom ?? 1;
        ratio = edit?.ratio ?? carCoverRatio;
        window =
            edit?.window ??
            photoWindow(size, ratio, zoom, size.center(Offset.zero));
      });
    } catch (_) {
      if (mounted) setState(() => error = 'File unreadable');
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  void adjust(double scale, Offset center, {double? aspect}) {
    setState(() {
      zoom = scale.clamp(1, 4);
      ratio = aspect ?? ratio;
      window = photoWindow(size, ratio, zoom, center);
    });
  }

  Future<void> apply() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final bytes = await renderPhoto(image!, window);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.pop(
        context,
        VehiclePhoto(
          widget.photo.source,
          widget.photo.original,
          edit: (bytes: bytes, window: window, zoom: zoom, ratio: ratio),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FormatException ? e.message : 'File unreadable';
          saving = false;
        });
      }
    }
  }

  Widget frame() => AspectRatio(
    aspectRatio: ratio,
    child: LayoutBuilder(
      builder: (context, bounds) {
        return GestureDetector(
          key: const ValueKey('photo-frame'),
          onScaleStart: (_) => startZoom = zoom,
          onScaleUpdate: (event) {
            final viewport = bounds.biggest;
            final anchor = event.localFocalPoint - viewport.center(Offset.zero);
            final next = (event.scale * startZoom).clamp(1.0, 4.0);
            final units = window.width / viewport.width;
            final center =
                window.center -
                event.focalPointDelta * units +
                anchor * (units * (1 - zoom / next));
            adjust(next, center);
          },
          child: ClipRect(
            child: CustomPaint(
              painter: _PhotoPainter(image!, window),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext c) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    backgroundColor: Theme.of(c).colorScheme.surface,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    c.t('Adjust photo'),
                    style: Theme.of(c).textTheme.titleLarge,
                  ),
                ),
                CloseButton(onPressed: () => Navigator.pop(c)),
              ],
            ),
            if (error != null)
              Text(
                c.t(error!),
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            if (image == null && error == null) const LinearProgressIndicator(),
            if (image != null)
              AbsorbPointer(
                absorbing: saving,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      c.t('Drag to position, pinch to zoom.'),
                      style: TextStyle(color: c.muted),
                    ),
                    small,
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (value, label) in [
                          (carCoverRatio, 'Cover photo'),
                          (carGalleryRatio, 'Gallery'),
                        ])
                          ChoiceChip(
                            label: Text(c.t(label)),
                            selected: ratio == value,
                            showCheckmark: false,
                            onSelected: (_) =>
                                adjust(zoom, window.center, aspect: value),
                            labelStyle: TextStyle(
                              color: ratio == value
                                  ? AppColors.onMainColor
                                  : c.ink,
                            ),
                          ),
                      ],
                    ),
                    small,
                    frame(),
                    Row(
                      children: [
                        const Icon(Icons.zoom_in_rounded),
                        Expanded(
                          child: Slider(
                            min: 1,
                            max: 4,
                            value: zoom,
                            semanticFormatterCallback: (v) =>
                                '${(v * 100).round()}%',
                            onChanged: (v) => adjust(v, window.center),
                          ),
                        ),
                        Text('${(zoom * 100).round()}%'),
                      ],
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.restart_alt),
                          onPressed: () => adjust(1, size.center(Offset.zero)),
                          label: Text(c.t('Reset')),
                        ),
                        if (widget.photo.edit != null)
                          TextButton(
                            onPressed: () => Navigator.pop(
                              c,
                              VehiclePhoto(
                                widget.photo.source,
                                widget.photo.original,
                              ),
                            ),
                            child: Text(c.t('Use original')),
                          ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: saving ? null : apply,
                      icon: const Icon(Icons.check),
                      label: Text(c.t('Apply')),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class VehiclePhotoTile extends StatelessWidget {
  const VehiclePhotoTile({
    super.key,
    required this.photo,
    required this.cover,
    required this.onRemove,
    required this.onCover,
    required this.onChanged,
  });

  final VehiclePhoto photo;
  final bool cover;
  final VoidCallback onRemove, onCover;
  final ValueChanged<VehiclePhoto> onChanged;

  @override
  Widget build(BuildContext context) {
    Future<void> edit() async {
      final next = await showDialog<VehiclePhoto>(
        context: context,
        builder: (_) => PhotoEditor(photo),
      );
      if (context.mounted && next != null) onChanged(next);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cover ? Theme.of(context).colorScheme.primary : context.line,
        ),
      ),
      child: Column(
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: edit,
                excludeFromSemantics: true,
                child: AspectRatio(
                  aspectRatio: photo.edit?.ratio ?? carCoverRatio,
                  child: Image.memory(
                    photo.preview,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, .55),
                    cacheWidth: 900,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
              PositionedDirectional(
                end: 4,
                top: 4,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.overlayColor.withValues(
                      alpha: .64,
                    ),
                    foregroundColor: AppColors.onOverlayColor,
                  ),
                  tooltip: context.t('Remove'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onRemove,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (cover)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          context.t('Cover photo'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  )
                else
                  TextButton.icon(
                    onPressed: onCover,
                    icon: const Icon(Icons.star_outline_rounded, size: 18),
                    label: Text(context.t('Set as cover')),
                  ),
                TextButton.icon(
                  onPressed: edit,
                  icon: const Icon(Icons.crop_rounded, size: 18),
                  label: Text(context.t('Adjust photo')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
