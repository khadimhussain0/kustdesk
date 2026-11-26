// Kustdesk: landscape side panel with a laptop-style trackpad, physical-style
// mouse buttons and a shortcut-key page, plus zoom/pan-only gestures for the
// remote screen area. Uses only existing InputModel/CursorModel/CanvasModel
// calls, so the controlled PC runs stock RustDesk.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const String kOptionKustTrackpadLayout = 'kust-trackpad-layout';
const String kOptionKustTrackpadSide = 'kust-trackpad-side';

const Color _kPanelBg = Color(0xFF15171C);
const Color _kPadBg = Color(0xFF1E222A);
const Color _kPadEdge = Color(0xFF2B3039);
const Color _kBtnBg = Color(0xFF262B34);
const Color _kBtnEdge = Color(0xFF353B46);
const Color _kText = Color(0xFFCFD3D8);
const Color _kHint = Color(0xFF6B717B);

bool kustTrackpadLayoutEnabled() =>
    bind.mainGetLocalOption(key: kOptionKustTrackpadLayout) != 'N';

Future<void> kustSetTrackpadLayoutEnabled(bool enabled) async {
  await bind.mainSetLocalOption(
      key: kOptionKustTrackpadLayout, value: enabled ? 'Y' : 'N');
  await kustApplyOrientation(enabled);
}

bool kustTrackpadOnLeft() =>
    bind.mainGetLocalOption(key: kOptionKustTrackpadSide) == 'left';

Future<void> kustSetTrackpadOnLeft(bool onLeft) => bind.mainSetLocalOption(
    key: kOptionKustTrackpadSide, value: onLeft ? 'left' : 'right');

Future<void> kustApplyOrientation(bool landscape) =>
    SystemChrome.setPreferredOrientations(landscape
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : []);

const String kOptionKustTrackpadFraction = 'kust-trackpad-fraction';
const double kKustDividerWidth = 14;
const double _kMinPanelWidth = 180;

/// Saved panel share of the row width, or null for automatic.
double? kustTrackpadFraction() {
  final v = double.tryParse(
      bind.mainGetLocalOption(key: kOptionKustTrackpadFraction));
  return (v == null || v <= 0 || v >= 1) ? null : v;
}

Future<void> kustSetTrackpadFraction(double? fraction) =>
    bind.mainSetLocalOption(
        key: kOptionKustTrackpadFraction,
        value: fraction == null ? '' : fraction.toStringAsFixed(3));

double kustTrackpadPanelWidth(double rowWidth, double fraction) =>
    (rowWidth * fraction).clamp(_kMinPanelWidth, rowWidth * 0.5);

/// Panel share that makes the screen area match the PC screen's shape, so the
/// picture has no black bars and the trackpad gets all the leftover width.
double kustAutoFraction(
    double rowWidth, double rowHeight, int displayW, int displayH) {
  if (rowWidth <= 0 || rowHeight <= 0 || displayW <= 0 || displayH <= 0) {
    return 0.3;
  }
  final screenWidth = rowHeight * displayW / displayH;
  final panel = rowWidth - kKustDividerWidth - screenWidth;
  return kustTrackpadPanelWidth(rowWidth, panel / rowWidth) / rowWidth;
}

/// Draggable bar between the PC screen and the panel. Drag to resize,
/// double-tap to go back to automatic sizing.
class KustDivider extends StatelessWidget {
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback onDoubleTap;

  const KustDivider(
      {Key? key,
      required this.onDrag,
      required this.onDragEnd,
      required this.onDoubleTap})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
      onHorizontalDragEnd: (_) => onDragEnd(),
      onDoubleTap: onDoubleTap,
      child: Container(
        width: kKustDividerWidth,
        color: const Color(0xFF0E1013),
        alignment: Alignment.center,
        child: Container(
          width: 4,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF4A5160),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

/// Plays a bundled mouse sound on Android: 'down', 'up', 'tick' or 'preload'.
void _sound(FFI ffi, String name) {
  ffi.invokeMethod('kust_sound', name);
}

void _clickSound(FFI ffi) {
  _sound(ffi, 'down');
  Future.delayed(const Duration(milliseconds: 60), () => _sound(ffi, 'up'));
}

/// Sends real key presses by USB HID code, the path a physical keyboard uses,
/// so the PC sees Ctrl+V, the Win key and Shift+arrows as real keys. The
/// legacy `inputKey` path types letters as text, which breaks shortcuts.
class KustKeys {
  static const int ctrl = 0xE0, shift = 0xE1, alt = 0xE2, meta = 0xE3;
  static const int esc = 0x29, tab = 0x2B, del = 0x4C, enter = 0x28;
  static const int right = 0x4F, left = 0x50, down = 0x51, up = 0x52;
  static const int home = 0x4A, end = 0x4D, pgUp = 0x4B, pgDn = 0x4E;
  static const int f1 = 0x3A;
  static const int keyA = 0x04, keyC = 0x06, keyV = 0x19, keyZ = 0x1D;
  static const _gap = Duration(milliseconds: 20);

  /// Modifiers currently held down on the PC; they release after the next key.
  static final Set<int> held = {};
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static void _send(FFI ffi, int hid, bool down) =>
      ffi.inputModel.newKeyboardMode('', hid, down, false);

  static void toggle(FFI ffi, int hid) {
    final down = !held.contains(hid);
    if (down) {
      held.add(hid);
    } else {
      held.remove(hid);
    }
    _send(ffi, hid, down);
    changes.value++;
  }

  static Future<void> tap(FFI ffi, int hid) async {
    _send(ffi, hid, true);
    await Future.delayed(_gap);
    _send(ffi, hid, false);
    await Future.delayed(_gap);
    releaseAll(ffi);
  }

  static Future<void> combo(FFI ffi, int modifier, int hid) async {
    final pressModifier = !held.contains(modifier);
    if (pressModifier) {
      _send(ffi, modifier, true);
      await Future.delayed(_gap);
    }
    await tap(ffi, hid);
    if (pressModifier) _send(ffi, modifier, false);
  }

  static void releaseAll(FFI ffi) {
    if (held.isEmpty) return;
    for (final hid in held.toList()) {
      _send(ffi, hid, false);
    }
    held.clear();
    changes.value++;
  }

  static int? _hidForChar(String c) {
    if (c.length != 1) return null;
    final u = c.toLowerCase().codeUnitAt(0);
    if (u >= 0x61 && u <= 0x7A) return keyA + (u - 0x61);
    if (u >= 0x31 && u <= 0x39) return 0x1E + (u - 0x31);
    if (u == 0x30) return 0x27;
    if (c == ' ') return 0x2C;
    if (c == '\n') return enter;
    return null;
  }

  /// Phone-keyboard letters typed while Ctrl/Alt/Shift/Win is held go out as
  /// real keys so shortcuts like Ctrl+S work. Returns false if not handled.
  static bool tapCharIfModified(FFI ffi, String c) {
    if (held.isEmpty) return false;
    final hid = _hidForChar(c);
    if (hid == null) return false;
    tap(ffi, hid);
    return true;
  }
}

class TrackpadPanel extends StatelessWidget {
  final FFI ffi;
  final bool keysMode;
  final bool toolbarVisible;
  final VoidCallback onOpenKeyboard;
  final VoidCallback onCloseKeyboard;
  final VoidCallback onSwapSide;
  final VoidCallback onToggleToolbar;

  const TrackpadPanel({
    Key? key,
    required this.ffi,
    required this.keysMode,
    required this.toolbarVisible,
    required this.onOpenKeyboard,
    required this.onCloseKeyboard,
    required this.onSwapSide,
    required this.onToggleToolbar,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kPanelBg,
      padding: const EdgeInsets.all(6),
      child: keysMode
          ? _ShortcutKeys(ffi: ffi, onBack: onCloseKeyboard)
          : Column(children: [
              Expanded(child: _Trackpad(ffi: ffi)),
              const SizedBox(height: 5),
              SizedBox(height: 74, child: _MouseButtons(ffi: ffi)),
              const SizedBox(height: 5),
              SizedBox(
                height: 36,
                child: Row(children: [
                  _ToolButton(icon: Icons.keyboard, onTap: onOpenKeyboard),
                  const SizedBox(width: 5),
                  _ToolButton(icon: Icons.swap_horiz, onTap: onSwapSide),
                  const SizedBox(width: 5),
                  _ToolButton(
                      icon: Icons.more_horiz,
                      onTap: onToggleToolbar,
                      active: toolbarVisible),
                ]),
              ),
            ]),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  const _ToolButton(
      {required this.icon, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: active ? MyTheme.accent : _kBtnEdge),
    );
    return Expanded(
      child: Material(
        color: active ? MyTheme.accent : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Center(child: Icon(icon, size: 20, color: _kText)),
        ),
      ),
    );
  }
}

/// Laptop-style trackpad: one finger moves the cursor, a quick tap left-clicks,
/// two fingers scroll, a quick two-finger tap right-clicks.
class _Trackpad extends StatefulWidget {
  final FFI ffi;

  const _Trackpad({required this.ffi});

  @override
  State<_Trackpad> createState() => _TrackpadState();
}

class _TrackpadState extends State<_Trackpad> {
  static const _tapMaxMs = 250;
  static const _tapSlop = 12.0;
  static const _scrollStep = 14.0;

  final Map<int, Offset> _pointers = {};
  int _maxPointers = 0;
  double _moved = 0;
  double _scrollAcc = 0;
  bool _cursorChecked = false;
  bool _active = false;
  DateTime _downAt = DateTime.now();

  InputModel get _input => widget.ffi.inputModel;
  CursorModel get _cursor => widget.ffi.cursorModel;

  void _onDown(PointerDownEvent e) {
    if (_pointers.isEmpty) {
      _maxPointers = 0;
      _moved = 0;
      _scrollAcc = 0;
      _cursorChecked = false;
      _downAt = DateTime.now();
    }
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length > _maxPointers) _maxPointers = _pointers.length;
    if (!_active) setState(() => _active = true);
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    _moved += e.delta.distance;
    if (_pointers.length >= 2) {
      _scrollAcc += e.delta.dy / _pointers.length;
      while (_scrollAcc.abs() >= _scrollStep) {
        final dir = _scrollAcc > 0 ? 1 : -1;
        _input.scroll(dir);
        _scrollAcc -= dir * _scrollStep;
      }
    } else if (_maxPointers == 1) {
      _moveCursor(e.delta);
    }
  }

  void _onUp(PointerEvent e, {bool cancelled = false}) {
    if (_pointers.remove(e.pointer) == null) return;
    if (_pointers.isNotEmpty) return;
    setState(() => _active = false);
    if (cancelled) return;
    final quick =
        DateTime.now().difference(_downAt).inMilliseconds <= _tapMaxMs;
    if (quick && _moved <= _tapSlop) {
      HapticFeedback.selectionClick();
      _clickSound(widget.ffi);
      _click(_maxPointers >= 2 ? MouseButtons.right : MouseButtons.left);
    }
  }

  Future<void> _click(MouseButtons button) async {
    await _input.tapDown(button);
    await Future.delayed(const Duration(milliseconds: 30));
    await _input.tapUp(button);
  }

  @override
  void initState() {
    super.initState();
    // RustDesk's own key bar keeps Ctrl/Alt/Shift/Win flags that also get
    // applied to mouse clicks; a leftover Shift turns clicks into Shift+click.
    _input.resetModifiers();
  }

  void _moveCursor(Offset delta) {
    if (!_cursorChecked) {
      _cursorChecked = true;
      final visible = _cursor.getVisibleRect().inflate(1);
      if (!visible.contains(_cursor.offset)) {
        final size = widget.ffi.canvasModel.getSize();
        _cursor.move(size.width / 2, size.height / 2);
        return;
      }
    }
    final gain = 1.0 + (delta.distance / 6.0).clamp(0.0, 2.0);
    final d = delta * gain;
    if (_input.relativeMouseMode.value) {
      _input.sendMobileRelativeMouseMove(d.dx, d.dy);
    } else {
      _cursor.updatePan(d, Offset.zero, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: (e) => _onUp(e),
      onPointerCancel: (e) => _onUp(e, cancelled: true),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: _kPadBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: _active ? const Color(0xFF3C5D92) : _kPadEdge, width: 1),
        ),
        child: const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('TRACKPAD',
                style: TextStyle(
                    color: Color(0xFF3A404B),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3)),
            SizedBox(height: 6),
            Text('slide = move · tap = click\n2 fingers = scroll / right click',
                textAlign: TextAlign.center,
                style: TextStyle(color: _kHint, fontSize: 10, height: 1.5)),
          ]),
        ),
      ),
    );
  }
}

/// LEFT / wheel / RIGHT. Buttons press on touch-down and release on lift, so
/// holding LEFT while sliding on the trackpad drags.
class _MouseButtons extends StatefulWidget {
  final FFI ffi;

  const _MouseButtons({required this.ffi});

  @override
  State<_MouseButtons> createState() => _MouseButtonsState();
}

class _MouseButtonsState extends State<_MouseButtons> {
  Timer? _repeat;

  InputModel get _input => widget.ffi.inputModel;

  @override
  void initState() {
    super.initState();
    _sound(widget.ffi, 'preload');
  }

  void _scrollStep(int dir) {
    _sound(widget.ffi, 'tick');
    _input.scroll(dir);
  }

  void _startScroll(int dir) {
    _repeat?.cancel();
    _scrollStep(dir);
    _repeat = Timer.periodic(
        const Duration(milliseconds: 110), (_) => _scrollStep(dir));
  }

  void _stopScroll() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: _HoldButton(
          onDown: () {
            HapticFeedback.lightImpact();
            _sound(widget.ffi, 'down');
            _input.tapDown(MouseButtons.left);
          },
          onUp: () {
            _sound(widget.ffi, 'up');
            _input.tapUp(MouseButtons.left);
          },
          child: const Text('LEFT', style: _btnLabel),
        ),
      ),
      const SizedBox(width: 5),
      SizedBox(
        width: 48,
        child: Column(children: [
          Expanded(
            flex: 2,
            child: _HoldButton(
              onDown: () => _startScroll(1),
              onUp: _stopScroll,
              child:
                  const Icon(Icons.keyboard_arrow_up, size: 18, color: _kText),
            ),
          ),
          const SizedBox(height: 3),
          Expanded(flex: 3, child: _WheelStrip(ffi: widget.ffi)),
          const SizedBox(height: 3),
          Expanded(
            flex: 2,
            child: _HoldButton(
              onDown: () => _startScroll(-1),
              onUp: _stopScroll,
              child: const Icon(Icons.keyboard_arrow_down,
                  size: 18, color: _kText),
            ),
          ),
        ]),
      ),
      const SizedBox(width: 5),
      Expanded(
        child: _HoldButton(
          onDown: () {
            HapticFeedback.lightImpact();
            _sound(widget.ffi, 'down');
            _input.tapDown(MouseButtons.right);
          },
          onUp: () {
            _sound(widget.ffi, 'up');
            _input.tapUp(MouseButtons.right);
          },
          child: const Text('RIGHT', style: _btnLabel),
        ),
      ),
    ]);
  }
}

const TextStyle _btnLabel = TextStyle(
    color: _kText, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .6);

class _HoldButton extends StatefulWidget {
  final VoidCallback onDown;
  final VoidCallback onUp;
  final Widget child;

  const _HoldButton(
      {required this.onDown, required this.onUp, required this.child});

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  int? _pointer;

  void _release() {
    if (_pointer == null) return;
    setState(() => _pointer = null);
    widget.onUp();
  }

  @override
  void dispose() {
    if (_pointer != null) widget.onUp();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final down = _pointer != null;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        setState(() => _pointer = e.pointer);
        widget.onDown();
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) _release();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: Container(
        decoration: BoxDecoration(
          color: down ? MyTheme.accent : _kBtnBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: down ? MyTheme.accent : _kBtnEdge),
        ),
        alignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

/// Ridged strip between the arrows: drag it like a real wheel, tap it for a
/// middle click.
class _WheelStrip extends StatefulWidget {
  final FFI ffi;

  const _WheelStrip({required this.ffi});

  @override
  State<_WheelStrip> createState() => _WheelStripState();
}

class _WheelStripState extends State<_WheelStrip> {
  static const _step = 10.0;
  int? _pointer;
  double _acc = 0;
  double _moved = 0;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        setState(() => _pointer = e.pointer);
        _acc = 0;
        _moved = 0;
      },
      onPointerMove: (e) {
        if (e.pointer != _pointer) return;
        _moved += e.delta.distance;
        _acc += e.delta.dy;
        while (_acc.abs() >= _step) {
          final fingerDown = _acc > 0;
          _sound(widget.ffi, 'tick');
          HapticFeedback.selectionClick();
          widget.ffi.inputModel.scroll(fingerDown ? -1 : 1);
          _acc += fingerDown ? -_step : _step;
        }
      },
      onPointerUp: (e) {
        if (e.pointer != _pointer) return;
        setState(() => _pointer = null);
        if (_moved < 8) {
          HapticFeedback.selectionClick();
          _clickSound(widget.ffi);
          widget.ffi.inputModel.tap(MouseButtons.wheel);
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) setState(() => _pointer = null);
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: _pointer != null ? MyTheme.accent : _kBtnEdge, width: 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: CustomPaint(painter: _RidgePainter(), child: Container()),
        ),
      ),
    );
  }
}

class _RidgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2A2F38));
    final ridge = Paint()..color = const Color(0xFF3A404B);
    for (double y = 2; y < size.height; y += 5) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 2), ridge);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Keys a phone keyboard lacks, sent as real key presses. Ctrl/Alt/Shift
/// hold for the next key (tap again to cancel); Win opens Start on tap and
/// holds for a combo on long-press.
class _ShortcutKeys extends StatefulWidget {
  final FFI ffi;
  final VoidCallback onBack;

  const _ShortcutKeys({required this.ffi, required this.onBack});

  @override
  State<_ShortcutKeys> createState() => _ShortcutKeysState();
}

class _ShortcutKeysState extends State<_ShortcutKeys> {
  bool _fn = false;

  FFI get _ffi => widget.ffi;
  bool get _isMac => _ffi.ffiModel.pi.platform == kPeerPlatformMacOS;

  @override
  void initState() {
    super.initState();
    _ffi.inputModel.resetModifiers();
  }

  @override
  void dispose() {
    KustKeys.releaseAll(_ffi);
    super.dispose();
  }

  void _key(int hid) {
    HapticFeedback.selectionClick();
    KustKeys.tap(_ffi, hid);
  }

  void _shortcut(int hid) {
    HapticFeedback.selectionClick();
    KustKeys.combo(_ffi, _isMac ? KustKeys.meta : KustKeys.ctrl, hid);
  }

  void _modifier(int hid) {
    HapticFeedback.selectionClick();
    KustKeys.toggle(_ffi, hid);
  }

  void _win() {
    HapticFeedback.selectionClick();
    if (KustKeys.held.contains(KustKeys.meta)) {
      KustKeys.toggle(_ffi, KustKeys.meta);
    } else {
      KustKeys.tap(_ffi, KustKeys.meta);
    }
  }

  Widget _k(String label, VoidCallback onTap,
      {bool active = false,
      IconData? icon,
      bool highlight = false,
      VoidCallback? onLongPress}) {
    final bg = active
        ? MyTheme.accent
        : (highlight ? const Color(0xFF2D3A52) : _kBtnBg);
    final edge = active
        ? MyTheme.accent
        : (highlight ? const Color(0xFF3C5D92) : _kBtnEdge);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7), side: BorderSide(color: edge));
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: bg,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            onLongPress: onLongPress,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 17, color: Colors.white)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(label,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 11)),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(List<Widget> keys) => Expanded(child: Row(children: keys));

  List<Widget> _rows() {
    final held = KustKeys.held;
    final mods = _row([
      _k('Ctrl', () => _modifier(KustKeys.ctrl),
          active: held.contains(KustKeys.ctrl)),
      _k('Alt', () => _modifier(KustKeys.alt),
          active: held.contains(KustKeys.alt)),
      _k('Shift', () => _modifier(KustKeys.shift),
          active: held.contains(KustKeys.shift)),
      _isMac
          ? _k('Cmd', () => _modifier(KustKeys.meta),
              active: held.contains(KustKeys.meta))
          : _k('Win', _win,
              onLongPress: () => _modifier(KustKeys.meta),
              active: held.contains(KustKeys.meta)),
      _k('', widget.onBack, icon: Icons.mouse, highlight: true),
    ]);
    final fnKey = _k('Fn', () => setState(() => _fn = !_fn), active: _fn);
    if (_fn) {
      Widget f(int n) => _k('F$n', () => _key(KustKeys.f1 + n - 1));
      return [
        mods,
        _row([f(1), f(2), f(3), f(4), fnKey]),
        _row([f(5), f(6), f(7), f(8), _k('PgUp', () => _key(KustKeys.pgUp))]),
        _row([
          f(9),
          f(10),
          f(11),
          f(12),
          _k('PgDn', () => _key(KustKeys.pgDn)),
        ]),
      ];
    }
    final m = _isMac ? 'Cmd' : 'Ctrl';
    return [
      mods,
      _row([
        _k('Esc', () => _key(KustKeys.esc)),
        _k('Tab', () => _key(KustKeys.tab)),
        _k('Del', () => _key(KustKeys.del)),
        _k('', () => _key(KustKeys.enter), icon: Icons.keyboard_return),
        fnKey,
      ]),
      _row([
        _k('', () => _key(KustKeys.left), icon: Icons.keyboard_arrow_left),
        _k('', () => _key(KustKeys.up), icon: Icons.keyboard_arrow_up),
        _k('', () => _key(KustKeys.down), icon: Icons.keyboard_arrow_down),
        _k('', () => _key(KustKeys.right), icon: Icons.keyboard_arrow_right),
        _k('Home', () => _key(KustKeys.home)),
      ]),
      _row([
        _k('$m+C', () => _shortcut(KustKeys.keyC)),
        _k('$m+V', () => _shortcut(KustKeys.keyV)),
        _k('$m+Z', () => _shortcut(KustKeys.keyZ)),
        _k('$m+A', () => _shortcut(KustKeys.keyA)),
        _k('End', () => _key(KustKeys.end)),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: KustKeys.changes,
      builder: (_, __, ___) => Column(children: _rows()),
    );
  }
}

/// Screen-area gestures for the trackpad layout: drag pans, pinch zooms,
/// double-tap or the Fit button restores the original view. Never sends
/// clicks to the PC, and clips the picture so it can't spill onto the panel.
class TrackpadViewGestures extends StatefulWidget {
  final FFI ffi;
  final Widget child;

  const TrackpadViewGestures({Key? key, required this.ffi, required this.child})
      : super(key: key);

  @override
  State<TrackpadViewGestures> createState() => _TrackpadViewGesturesState();
}

class _TrackpadViewGesturesState extends State<TrackpadViewGestures> {
  double _lastScale = 1;
  bool _adjusted = false;

  void _clamp() {
    final c = widget.ffi.canvasModel;
    final view = c.getSize();
    final imgW = c.getDisplayWidth() * c.scale;
    final imgH = c.getDisplayHeight() * c.scale;
    final x = imgW <= view.width
        ? (view.width - imgW) / 2
        : c.x.clamp(view.width - imgW, 0.0).toDouble();
    final y = imgH <= view.height
        ? (view.height - imgH) / 2
        : c.y.clamp(view.height - imgH, 0.0).toDouble();
    if (x != c.x) c.panX(x - c.x);
    if (y != c.y) c.panY(y - c.y);
  }

  void _fit() {
    HapticFeedback.selectionClick();
    widget.ffi.canvasModel.reset();
    setState(() => _adjusted = false);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final c = widget.ffi.canvasModel;
    final before = Offset(c.x, c.y);
    final scaleBefore = c.scale;
    if (d.pointerCount >= 2 && d.scale != _lastScale) {
      c.updateScale(d.scale / _lastScale, d.localFocalPoint);
      _lastScale = d.scale;
    }
    c.panX(d.focalPointDelta.dx);
    c.panY(d.focalPointDelta.dy);
    _clamp();
    final changed = c.scale != scaleBefore || Offset(c.x, c.y) != before;
    if (changed && !_adjusted) setState(() => _adjusted = true);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => _lastScale = 1,
            onScaleUpdate: _onScaleUpdate,
            onDoubleTap: _fit,
            child: widget.child,
          ),
        ),
        if (_adjusted)
          Positioned(
            left: 10,
            top: 10,
            child: Material(
              color: const Color(0xCC15171C),
              shape: const StadiumBorder(
                  side: BorderSide(color: Color(0xFF3C5D92))),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _fit,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.fit_screen, size: 18, color: Colors.white),
                    SizedBox(width: 6),
                    Text('Fit screen',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
