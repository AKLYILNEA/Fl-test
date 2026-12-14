import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form_row.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'card.dart';

const _defaultAssetPath = 'assets/images/xiaozhu.png';
const _prefKeyText = 'clock_card_custom_text';
const _prefKeyAuthor = 'clock_card_author';
const _prefKeyPortraitImage = 'clock_card_portrait_image';
const _prefKeyLandscapeImage = 'clock_card_landscape_image';
const _imagesDirName = 'clock_card_images';

class ClockCardData {
  const ClockCardData({
    this.customText,
    this.author,
    this.portraitImagePath,
    this.landscapeImagePath,
  });

  final String? customText;
  final String? author;
  final String? portraitImagePath;
  final String? landscapeImagePath;

  ClockCardData copyWith({
    String? customText,
    bool clearCustomText = false,
    String? author,
    bool clearAuthor = false,
    String? portraitImagePath,
    bool clearPortraitImage = false,
    String? landscapeImagePath,
    bool clearLandscapeImage = false,
  }) {
    return ClockCardData(
      customText: clearCustomText ? null : (customText ?? this.customText),
      author: clearAuthor ? null : (author ?? this.author),
      portraitImagePath: clearPortraitImage
          ? null
          : (portraitImagePath ?? this.portraitImagePath),
      landscapeImagePath: clearLandscapeImage
          ? null
          : (landscapeImagePath ?? this.landscapeImagePath),
    );
  }
}

class ClockCardNotifier extends Notifier<ClockCardData> {
  var _mutated = false;

  @override
  ClockCardData build() {
    unawaited(_load());
    return const ClockCardData();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_mutated) {
        return;
      }
      final text = prefs.getString(_prefKeyText);
      final author = prefs.getString(_prefKeyAuthor);
      final portrait = _existingPath(prefs.getString(_prefKeyPortraitImage));
      final landscape = _existingPath(prefs.getString(_prefKeyLandscapeImage));
      state = ClockCardData(
        customText: text != null && text.isNotEmpty ? text : null,
        author: author != null && author.isNotEmpty ? author : null,
        portraitImagePath: portrait,
        landscapeImagePath: landscape,
      );
    } catch (_) {
      // Ignore storage errors in tests or restricted environments.
    }
  }

  String? _existingPath(String? path) {
    if (path == null || path.isEmpty) {
      return null;
    }
    return File(path).existsSync() ? path : null;
  }

  Future<void> updateText({
    required String text,
    required String author,
  }) async {
    _mutated = true;
    final trimmedText = text.trim();
    final trimmedAuthor = author.trim();
    state = state.copyWith(
      customText: trimmedText.isEmpty ? null : trimmedText,
      clearCustomText: trimmedText.isEmpty,
      author: trimmedAuthor.isEmpty ? null : trimmedAuthor,
      clearAuthor: trimmedAuthor.isEmpty,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (trimmedText.isEmpty) {
        await prefs.remove(_prefKeyText);
      } else {
        await prefs.setString(_prefKeyText, trimmedText);
      }
      if (trimmedAuthor.isEmpty) {
        await prefs.remove(_prefKeyAuthor);
      } else {
        await prefs.setString(_prefKeyAuthor, trimmedAuthor);
      }
    } catch (_) {}
  }

  Future<void> setImage({
    required String sourcePath,
    required bool isLandscape,
  }) async {
    final copied = await _copyToAppStorage(
      sourcePath,
      slot: isLandscape ? 'landscape' : 'portrait',
    );
    if (copied == null) {
      return;
    }
    _mutated = true;
    final previous = isLandscape
        ? state.landscapeImagePath
        : state.portraitImagePath;
    final other = isLandscape
        ? state.portraitImagePath
        : state.landscapeImagePath;
    state = isLandscape
        ? state.copyWith(landscapeImagePath: copied)
        : state.copyWith(portraitImagePath: copied);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        isLandscape ? _prefKeyLandscapeImage : _prefKeyPortraitImage,
        copied,
      );
    } catch (_) {}
    if (previous != null && previous != copied && previous != other) {
      unawaited(_deleteManagedFile(previous));
    }
  }

  Future<void> clearImage({required bool isLandscape}) async {
    _mutated = true;
    final previous = isLandscape
        ? state.landscapeImagePath
        : state.portraitImagePath;
    final other = isLandscape
        ? state.portraitImagePath
        : state.landscapeImagePath;
    state = isLandscape
        ? state.copyWith(clearLandscapeImage: true)
        : state.copyWith(clearPortraitImage: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(
        isLandscape ? _prefKeyLandscapeImage : _prefKeyPortraitImage,
      );
    } catch (_) {}
    if (previous != null && previous != other) {
      unawaited(_deleteManagedFile(previous));
    }
  }

  Future<String?> _copyToAppStorage(
    String sourcePath, {
    required String slot,
  }) async {
    try {
      final source = File(sourcePath);
      if (!await source.exists()) {
        return null;
      }
      final dir = Directory(p.join(await appPath.homeDirPath, _imagesDirName));
      await dir.create(recursive: true);
      final rawExt = p.extension(sourcePath).toLowerCase();
      final ext = rawExt.isEmpty || rawExt.length > 8 ? '.png' : rawExt;
      final destPath = p.join(
        dir.path,
        '${slot}_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await source.copy(destPath);
      return destPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteManagedFile(String path) async {
    try {
      final dirPath = p.join(await appPath.homeDirPath, _imagesDirName);
      if (p.isWithin(dirPath, path)) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {}
  }
}

final clockCardProvider = NotifierProvider<ClockCardNotifier, ClockCardData>(
  ClockCardNotifier.new,
);

class ClockCard extends ConsumerStatefulWidget {
  const ClockCard({super.key});

  @override
  ConsumerState<ClockCard> createState() => _ClockCardState();
}

class _ClockCardState extends ConsumerState<ClockCard>
    with WidgetsBindingObserver {
  Timer? _timer;
  late String _timeText;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timeText = _formatNow();
    _scheduleNextTick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTime();
    }
  }

  String _formatNow() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _syncTime() {
    final next = _formatNow();
    if (mounted && next != _timeText) {
      setState(() => _timeText = next);
    }
    _scheduleNextTick();
  }

  void _scheduleNextTick() {
    _timer?.cancel();
    final now = DateTime.now();
    final remainingMs = (60 - now.second) * 1000 - now.millisecond + 100;
    _timer = Timer(
      Duration(milliseconds: math.max(500, remainingMs)),
      _syncTime,
    );
  }

  Future<void> _openSettings(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final scale = DashboardDensityScope.scaleOf(context);
    return showSheet<void>(
      context: context,
      props: SheetProps(backgroundColor: DashboardColors.of(context).page),
      builder: (_) => DashboardDensityScope(
        density: density,
        scale: scale,
        child: const _ClockCardSettingsSheet(),
      ),
    );
  }

  String _formatAuthor(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('—') || trimmed.startsWith('-')) {
      return trimmed;
    }
    return '—— $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final scale = DashboardDensityScope.scaleOf(context);
    final isDesktop = density.isDesktop;
    final isCompact = density.isCompact;
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final data = ref.watch(clockCardProvider);

    final quote = data.customText?.isNotEmpty == true
        ? data.customText!
        : appLocalizations.clockCardDefaultText;
    final author = _formatAuthor(
      data.author?.isNotEmpty == true
          ? data.author!
          : appLocalizations.clockCardDefaultAuthor,
    );

    final activeImagePath = isDesktop
        ? (data.landscapeImagePath ?? data.portraitImagePath)
        : (data.portraitImagePath ?? data.landscapeImagePath);

    final padding = isDesktop
        ? EdgeInsetsDirectional.fromSTEB(isCompact ? 16 : 20, 14, 12, 14)
        : const EdgeInsetsDirectional.fromSTEB(20, 14, 14, 14);
    final gap = isCompact ? 10.0 : 12.0;
    final photoRadius = isCompact ? 14.0 : 16.0;
    final quoteFontSize = isDesktop ? (isCompact ? 13.5 : 15.0) : 16.5;
    final quoteStyle = AppTextStyle.body
        .of(context, emphasized: true)
        .copyWith(
          fontSize: quoteFontSize,
          height: 1.35,
          letterSpacing: 0.15,
          color: colorScheme.onSurface,
        );
    final authorStyle = (isDesktop ? AppTextStyle.caption1 : AppTextStyle.footnote)
        .of(context)
        .copyWith(
          color: colorScheme.onSurfaceVariant,
          letterSpacing: 0.2,
        );

    final card = DashboardCard(
      padding: padding,
      semanticLabel: appLocalizations.clockCard,
      onTap: () => _openSettings(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerWidth = constraints.maxWidth;
          final innerHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : (156 * scale - padding.vertical);
          final photoWidth = isDesktop
              ? math.min(innerHeight * 3 / 4, innerWidth * 0.43)
              : math.min(innerHeight * 4 / 3, innerWidth * 0.48);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashboardCardHeader(
                      glyph: AppGlyphs.clock,
                      title: _timeText,
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          quote,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: quoteStyle,
                        ),
                      ),
                    ),
                    if (author.isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: authorStyle,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: math.max(0, photoWidth),
                child: _BlurredSuperellipseFrame(
                  imagePath: activeImagePath,
                  radius: photoRadius,
                  borderWidth: 3.5,
                  alignment: isDesktop
                      ? const Alignment(0, -0.45)
                      : const Alignment(0, -0.35),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (isDesktop) {
      return card;
    }
    return SizedBox(height: 156 * scale, child: card);
  }
}

class _BlurredSuperellipseFrame extends StatelessWidget {
  const _BlurredSuperellipseFrame({
    required this.imagePath,
    required this.radius,
    required this.borderWidth,
    required this.alignment,
  });

  final String? imagePath;
  final double radius;
  final double borderWidth;
  final Alignment alignment;

  Widget _buildImage() {
    Widget fallback() => Image.asset(
      _defaultAssetPath,
      fit: BoxFit.cover,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
    );
    final path = imagePath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          alignment: alignment,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => fallback(),
        );
      }
    }
    return fallback();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.colorScheme.brightness == Brightness.dark;
    final outerShape = AppShape.all(radius);
    final innerRadius = math.max(2.0, radius - borderWidth);
    final innerShape = AppShape.all(innerRadius);
    final tint = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.24);
    final highlight = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.42);
    final subtleRim = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05);

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: outerShape.copyWith(side: BorderSide(color: subtleRim, width: 0.6)),
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: outerShape),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildImage(),
            Positioned.fill(
              child: ClipPath(
                clipper: _SuperellipseRingClipper(
                  outerShape: outerShape,
                  innerShape: innerShape,
                  inset: borderWidth,
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
                  child: ColoredBox(color: tint),
                ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(borderWidth),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: innerShape.copyWith(
                      side: BorderSide(color: highlight, width: 1.0),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuperellipseRingClipper extends CustomClipper<Path> {
  const _SuperellipseRingClipper({
    required this.outerShape,
    required this.innerShape,
    required this.inset,
  });

  final ShapeBorder outerShape;
  final ShapeBorder innerShape;
  final double inset;

  @override
  Path getClip(Size size) {
    final outerRect = Offset.zero & size;
    final innerRect = outerRect.deflate(inset);
    if (innerRect.isEmpty) {
      return outerShape.getOuterPath(outerRect);
    }
    final outerPath = outerShape.getOuterPath(outerRect);
    final innerPath = innerShape.getOuterPath(innerRect);
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(outerPath, Offset.zero)
      ..addPath(innerPath, Offset.zero);
  }

  @override
  bool shouldReclip(_SuperellipseRingClipper oldClipper) =>
      oldClipper.outerShape != outerShape ||
      oldClipper.innerShape != innerShape ||
      oldClipper.inset != inset;
}

class _ClockCardSettingsSheet extends ConsumerStatefulWidget {
  const _ClockCardSettingsSheet();

  @override
  ConsumerState<_ClockCardSettingsSheet> createState() =>
      _ClockCardSettingsSheetState();
}

class _ClockCardSettingsSheetState
    extends ConsumerState<_ClockCardSettingsSheet> {
  late final TextEditingController _textController;
  late final TextEditingController _authorController;

  @override
  void initState() {
    super.initState();
    final data = ref.read(clockCardProvider);
    _textController = TextEditingController(text: data.customText ?? '');
    _authorController = TextEditingController(text: data.author ?? '');
  }

  @override
  void dispose() {
    _textController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(clockCardProvider.notifier)
        .updateText(
          text: _textController.text,
          author: _authorController.text,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickImage({required bool isLandscape}) async {
    final path = await picker.pickImage();
    if (path == null || path.isEmpty) {
      return;
    }
    await ref
        .read(clockCardProvider.notifier)
        .setImage(sourcePath: path, isLandscape: isLandscape);
  }

  Future<void> _resetImage({required bool isLandscape}) async {
    await ref
        .read(clockCardProvider.notifier)
        .clearImage(isLandscape: isLandscape);
  }

  Widget _buildImageItem({
    required String title,
    String? subtitle,
    required String? ownPath,
    required String? effectivePath,
    required double previewWidth,
    required double previewHeight,
    required Alignment alignment,
    required bool isLandscape,
  }) {
    final appLocalizations = context.appLocalizations;
    return DecorationListItem(
      onPressed: () => _pickImage(isLandscape: isLandscape),
      leading: SizedBox(
        width: previewWidth,
        height: previewHeight,
        child: _BlurredSuperellipseFrame(
          imagePath: effectivePath,
          radius: 10,
          borderWidth: 2.0,
          alignment: alignment,
        ),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MinIconButtonTheme(
            child: IconButton(
              tooltip: appLocalizations.clockCardSelectImage,
              icon: const GlyphIcon(AppGlyphs.photos, size: 20),
              onPressed: () => _pickImage(isLandscape: isLandscape),
            ),
          ),
          if (ownPath != null)
            MinIconButtonTheme(
              child: IconButton(
                tooltip: appLocalizations.clockCardResetImage,
                icon: const GlyphIcon(AppGlyphs.reset, size: 20),
                onPressed: () => _resetImage(isLandscape: isLandscape),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final data = ref.watch(clockCardProvider);

    return Scaffold(
      backgroundColor: DashboardColors.of(context).page,
      title: appLocalizations.clockCard,
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.confirm,
        onPressed: _save,
      ),
      body: SingleChildScrollView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding,
          bottom: 24 + context.bottomInset,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            generateSection(
              atTop: true,
              items: [
                FormRow(
                  title: appLocalizations.clockCardText,
                  trailing: FormRowTextField(
                    controller: _textController,
                    hintText: appLocalizations.clockCardDefaultText,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  ),
                ),
                FormRow(
                  title: appLocalizations.clockCardAuthor,
                  trailing: FormRowTextField(
                    controller: _authorController,
                    hintText: appLocalizations.clockCardDefaultAuthor,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [LengthLimitingTextInputFormatter(20)],
                    onFieldSubmitted: (_) => _save(),
                  ),
                ),
              ],
            ),
            generateSection(
              items: [
                _buildImageItem(
                  title: appLocalizations.clockCardPortraitImage,
                  ownPath: data.portraitImagePath,
                  effectivePath:
                      data.portraitImagePath ?? data.landscapeImagePath,
                  previewWidth: 52,
                  previewHeight: 39,
                  alignment: const Alignment(0, -0.35),
                  isLandscape: false,
                ),
                _buildImageItem(
                  title: appLocalizations.clockCardLandscapeImage,
                  subtitle: data.landscapeImagePath == null
                      ? appLocalizations.clockCardLandscapeImageHint
                      : null,
                  ownPath: data.landscapeImagePath,
                  effectivePath:
                      data.landscapeImagePath ?? data.portraitImagePath,
                  previewWidth: 36,
                  previewHeight: 48,
                  alignment: const Alignment(0, -0.45),
                  isLandscape: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
