import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';

/// `#RRGGBB`, `RRGGBB`, `#RGB` or `RGB`; null if it is none of these. The tablet stores `#RRGGBB` (HexColor.kt).
Color? parseHexColor(String text) {
  var s = text.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (!RegExp(r'^([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$').hasMatch(s)) return null;
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  return Color(0xFF000000 | int.parse(s, radix: 16));
}

String hexOf(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// White first (the default), then warm and calm tones that read well on black.
const _presets = [
  Color(0xFFFFFFFF),
  Color(0xFFF5E6D3), // cream
  Color(0xFFC8A27A), // latte
  Color(0xFFA67B5B), // coffee
  Color(0xFFFFB74D), // amber
  Color(0xFFE57373), // soft red
  Color(0xFF81C784), // green
  Color(0xFF64B5F6), // blue
];

/// A color setting: shows the current color, a tap opens the picker.
class ColorSetting extends StatelessWidget {
  const ColorSetting({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String value; // #RRGGBB
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = parseHexColor(value) ?? Colors.white;
    return Tile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(hexOf(color), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(width: 10),
          _Swatch(color: color, size: 32),
        ],
      ),
      onTap: () async {
        final picked = await showColorDialog(
          context,
          title: title,
          initial: color,
        );
        if (picked != null) onChanged(hexOf(picked));
      },
    );
  }
}

Future<Color?> showColorDialog(
  BuildContext context, {
  required String title,
  required Color initial,
}) => showDialog<Color>(
  context: context,
  builder: (_) => _ColorDialog(title: title, initial: initial),
);

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.title, required this.initial});
  final String title;
  final Color initial;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  // HSV, not Color: grey and black have no hue, so the hue slider would jump back while dragging
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final TextEditingController _hex = TextEditingController(
    text: hexOf(widget.initial),
  );
  bool _invalid = false;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _pick(HSVColor v) => setState(() {
    _hsv = v;
    _invalid = false;
    _hex.text = hexOf(v.toColor());
  });

  void _typed(String text) => setState(() {
    final c = parseHexColor(text);
    _invalid = c == null;
    if (c != null) _hsv = HSVColor.fromColor(c);
  });

  void _save() {
    // the typed value itself, so no HSV rounding changes it
    final c = parseHexColor(_hex.text);
    if (c == null) {
      setState(() => _invalid = true);
    } else {
      Navigator.pop(context, c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // how it will look: on the black of the idle screen
            Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '12:34',
                key: const Key('color-preview'),
                style: TextStyle(fontSize: 44, height: 1.1, color: color),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: _ShadeArea(hsv: _hsv, onChanged: _pick),
            ),
            const SizedBox(height: 4),
            _HueSlider(hue: _hsv.hue, onChanged: (h) => _pick(_hsv.withHue(h))),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _presets)
                  Semantics(
                    button: true,
                    label: hexOf(p),
                    child: InkWell(
                      key: Key('preset-${hexOf(p)}'),
                      customBorder: const CircleBorder(),
                      onTap: () => _pick(HSVColor.fromColor(p)),
                      child: _Swatch(
                        color: p,
                        size: 36,
                        selected: hexOf(p) == hexOf(color),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _hex,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
                LengthLimitingTextInputFormatter(7),
              ],
              onChanged: _typed,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'color.hex'.tr(),
                hintText: '#A67B5B',
                errorText: _invalid ? 'color.invalid'.tr() : null,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('common.cancel'.tr()),
        ),
        FilledButton(
          onPressed: _invalid ? null : _save,
          child: Text('common.save'.tr()),
        ),
      ],
    );
  }
}

/// Saturation from left to right, brightness from bottom to top, for the current hue.
class _ShadeArea extends StatelessWidget {
  const _ShadeArea({required this.hsv, required this.onChanged});
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void at(Offset p) => onChanged(
        hsv
            .withSaturation((p.dx / box.maxWidth).clamp(0.0, 1.0))
            .withValue(1 - (p.dy / box.maxHeight).clamp(0.0, 1.0)),
      );
      return RawGestureDetector(
        key: const Key('color-shade'),
        // takes the touch at once, so dragging here never scrolls the dialog
        gestures: {
          EagerGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => at(e.localPosition),
          onPointerMove: (e) => at(e.localPosition),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [
                        Colors.white,
                        HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xFF000000)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: hsv.saturation * box.maxWidth - 11,
                top: (1 - hsv.value) * box.maxHeight - 11,
                child: _Swatch(color: hsv.toColor(), size: 22, selected: true),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _HueSlider extends StatelessWidget {
  const _HueSlider({required this.hue, required this.onChanged});
  final double hue;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Container(
        height: 12,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: LinearGradient(
            colors: [
              for (var h = 0; h <= 360; h += 60)
                HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
            ],
          ),
        ),
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: Colors.transparent,
          inactiveTrackColor: Colors.transparent,
          thumbColor: Colors.white,
        ),
        child: Slider(
          padding: EdgeInsets.zero,
          value: hue.clamp(0, 360),
          max: 360,
          onChanged: onChanged,
        ),
      ),
    ],
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.size,
    this.selected = false,
  });
  final Color color;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 3 : 1,
        ),
      ),
    );
  }
}
