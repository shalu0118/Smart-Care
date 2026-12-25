import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avatar_shapes.dart';
import 'body_avatar_data.dart';

const Color _kSkin = Color(0xFFEADCCF);
const Color _kGarment = Color(0xFFD2C4B6);
const Color _kHair = Color(0xFF3E3A39);
const Color _kOutline = Color(0xFF5B6770);

/// Opens the body avatar from the chatbot. [onSend] receives the finished prompt, for
/// example "I am experiencing pain in my Right Leg -> Knee -> Below Knee", and should
/// add it to the chat as the user's message and send it to the backend.
Future<void> showBodyAvatarSheet(
  BuildContext context, {
  required void Function(String prompt) onSend,
  AvatarGender initialGender = AvatarGender.male,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 0.94,
      child: _BodyAvatarSheet(
        initialGender: initialGender,
        onSend: (text) {
          Navigator.of(sheetContext).pop();
          onSend(text);
        },
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Sheet: avatar + the four steps + prompt with copy / send
// ---------------------------------------------------------------------------

class _BodyAvatarSheet extends StatefulWidget {
  final AvatarGender initialGender;
  final void Function(String prompt) onSend;
  const _BodyAvatarSheet({required this.initialGender, required this.onSend});

  @override
  State<_BodyAvatarSheet> createState() => _BodyAvatarSheetState();
}

class _BodyAvatarSheetState extends State<_BodyAvatarSheet> {
  late AvatarGender _gender = widget.initialGender;
  bool _front = true;
  String? _regionId; // step 1
  String? _side; // step 2: 'Left' or 'Right' (the person's own left and right)
  String? _sub; // step 3
  String? _fine; // step 4

  void _clear() {
    _regionId = null;
    _side = null;
    _sub = null;
    _fine = null;
  }

  void _setFront(bool front) {
    setState(() {
      _front = front;
      final id = _regionId;
      if (id != null && !regionInView(id, front)) {
        _clear();
      } else if (id != null && _sub != null) {
        final stillThere = kBodyRegions[id]!.subsFor(front).any((s) => s.label == _sub);
        if (!stillThere) {
          _sub = null;
          _fine = null;
        }
      }
    });
  }

  void _onTapRegion(String region, String side) {
    setState(() {
      if (region != _regionId) {
        _sub = null;
        _fine = null;
      }
      _regionId = region;
      _side = side;
    });
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard')),
    );
  }

  Widget _step(int n, String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Step $n: $title',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _chips(List<String> labels, String? selected, void Function(String) onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final l in labels)
          ChoiceChip(
            label: Text(l),
            selected: selected == l,
            onSelected: (_) => onPick(l),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final region = _regionId == null ? null : kBodyRegions[_regionId!];
    final subs = region == null ? <BodySubRegion>[] : region.subsFor(_front);
    BodySubRegion? subSel;
    for (final s in subs) {
      if (s.label == _sub) subSel = s;
    }
    final complete = region != null && _side != null && subSel != null && _fine != null;
    final prompt = complete
        ? buildBodyPrompt(side: _side!, region: region!, sub: _sub!, fine: _fine!)
        : null;

    return SafeArea(
      top: false,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.dividerColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('Show where it hurts', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                        label: const Text('Male'),
                        selected: _gender == AvatarGender.male,
                        onSelected: (_) => setState(() => _gender = AvatarGender.male),
                      ),
                      ChoiceChip(
                        label: const Text('Female'),
                        selected: _gender == AvatarGender.female,
                        onSelected: (_) => setState(() => _gender = AvatarGender.female),
                      ),
                    ]),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                        label: const Text('Front'),
                        selected: _front,
                        onSelected: (_) => _setFront(true),
                      ),
                      ChoiceChip(
                        label: const Text('Back'),
                        selected: !_front,
                        onSelected: (_) => _setFront(false),
                      ),
                    ]),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 430,
                  child: BodyAvatarView(
                    gender: _gender,
                    front: _front,
                    region: _regionId,
                    side: _side,
                    onTapRegion: _onTapRegion,
                  ),
                ),
                const SizedBox(height: 12),
                _step(
                  1,
                  'Major region',
                  region == null
                      ? Text('Tap a body part on the figure above.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor))
                      : Row(children: [
                          Chip(label: Text(region.label)),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => setState(_clear),
                            child: const Text('Clear'),
                          ),
                        ]),
                ),
                if (region != null)
                  _step(2, 'Side', _chips(['Left', 'Right'], _side, (s) => setState(() => _side = s))),
                if (region != null && _side != null)
                  _step(
                    3,
                    'Sub-region',
                    _chips([for (final s in subs) s.label], _sub, (l) {
                      setState(() {
                        _sub = l;
                        _fine = null;
                      });
                    }),
                  ),
                if (subSel != null)
                  _step(4, 'Specific location',
                      _chips(subSel.fine, _fine, (l) => setState(() => _fine = l))),
                if (prompt != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: theme.dividerColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(prompt, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _copy(prompt),
                              icon: const Icon(Icons.copy_outlined, size: 18),
                              label: const Text('Copy'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => widget.onSend(prompt),
                                icon: const Icon(Icons.send, size: 18),
                                label: const Text('Send to chat'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                else
                  Text('Finish the four steps to get the message for the chat.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The avatar itself: draws the figure and turns a touch into (region, side)
// ---------------------------------------------------------------------------

class _PartPath {
  final String region;
  final bool garment;
  final Path path;
  _PartPath(this.region, this.garment, this.path);
}

class _DecoPath {
  final int kind;
  final Path path;
  _DecoPath(this.kind, this.path);
}

class _PathSet {
  final List<_PartPath> parts;
  final List<_DecoPath> decos;
  _PathSet(this.parts, this.decos);

  factory _PathSet.from(String key) {
    return _PathSet(
      [for (final p in kAvatarParts[key]!) _PartPath(p.region, p.garment, avatarPath(p.d))],
      [for (final d in kAvatarDecos[key]!) _DecoPath(d.kind, avatarPath(d.d, close: d.closed))],
    );
  }
}

class _Fit {
  final double scale;
  final double dx;
  final double dy;
  _Fit._(this.scale, this.dx, this.dy);

  factory _Fit(Size size) {
    final s = math.min(size.width / kAvatarWidth, size.height / kAvatarHeight);
    return _Fit._(s, (size.width - kAvatarWidth * s) / 2, (size.height - kAvatarHeight * s) / 2);
  }
}

class BodyAvatarView extends StatefulWidget {
  final AvatarGender gender;
  final bool front;

  /// Highlighted major region id (head, chest, abdomen, back, hip, arm, leg) and
  /// the person's side ('Left' or 'Right'). Either may be null for no highlight.
  final String? region;
  final String? side;
  final void Function(String region, String side) onTapRegion;

  const BodyAvatarView({
    super.key,
    required this.gender,
    required this.front,
    required this.region,
    required this.side,
    required this.onTapRegion,
  });

  @override
  State<BodyAvatarView> createState() => _BodyAvatarViewState();
}

class _BodyAvatarViewState extends State<BodyAvatarView> {
  static final Map<String, _PathSet> _cache = {};

  _PathSet get _paths {
    final key = '${widget.gender == AvatarGender.male ? 'male' : 'female'}_${widget.front ? 'front' : 'back'}';
    return _cache.putIfAbsent(key, () => _PathSet.from(key));
  }

  void _handleTap(Offset pos, Size size) {
    final f = _Fit(size);
    final pt = Offset((pos.dx - f.dx) / f.scale, (pos.dy - f.dy) / f.scale);
    for (final p in _paths.parts.reversed) {
      if (p.path.contains(pt)) {
        final viewerLeft = pt.dx < kAvatarWidth / 2;
        // Facing us, the viewer's left is the person's right. From behind it is the person's left.
        final side = (widget.front == viewerLeft) ? 'Right' : 'Left';
        widget.onTapRegion(p.region, side);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _handleTap(d.localPosition, size),
        child: CustomPaint(
          size: size,
          painter: _AvatarPainter(
            paths: _paths,
            front: widget.front,
            region: widget.region,
            side: widget.side,
            highlight: primary,
          ),
        ),
      );
    });
  }
}

class _AvatarPainter extends CustomPainter {
  final _PathSet paths;
  final bool front;
  final String? region;
  final String? side;
  final Color highlight;

  _AvatarPainter({
    required this.paths,
    required this.front,
    required this.region,
    required this.side,
    required this.highlight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final f = _Fit(size);
    canvas.save();
    canvas.translate(f.dx, f.dy);
    canvas.scale(f.scale);
    final px = 1 / f.scale; // one screen pixel in canvas units

    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _kOutline;

    for (final p in paths.parts) {
      fill.color = p.garment ? _kGarment : _kSkin;
      canvas.drawPath(p.path, fill);
    }
    for (final d in paths.decos) {
      if (d.kind == 0) continue;
      fill.color = d.kind == 1 ? _kGarment : _kHair;
      canvas.drawPath(d.path, fill);
    }

    final r = region;
    final s = side;
    if (r != null && s != null) {
      final viewerLeft = (front && s == 'Right') || (!front && s == 'Left');
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(
        viewerLeft ? 0 : kAvatarWidth / 2,
        0,
        kAvatarWidth / 2,
        kAvatarHeight,
      ));
      final hFill = Paint()
        ..style = PaintingStyle.fill
        ..color = highlight.withAlpha(100);
      final hStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.2 * px
        ..color = highlight;
      for (final p in paths.parts) {
        if (p.region != r) continue;
        canvas.drawPath(p.path, hFill);
        canvas.drawPath(p.path, hStroke);
      }
      canvas.restore();
    }

    stroke.strokeWidth = 1.3 * px;
    for (final p in paths.parts) {
      canvas.drawPath(p.path, stroke);
    }
    for (final d in paths.decos) {
      stroke.strokeWidth = (d.kind == 0 ? 0.9 : 1.3) * px;
      canvas.drawPath(d.path, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter old) =>
      old.paths != paths || old.front != front || old.region != region || old.side != side || old.highlight != highlight;
}
