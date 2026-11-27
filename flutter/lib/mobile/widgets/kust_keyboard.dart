// Kustdesk: keyboard that lives in the trackpad panel (landscape) or under the
// PC screen (upright), replacing the phone's own keyboard. Letters go through
// RustDesk's text path, which types any character; Enter, Backspace, arrows,
// Esc, Tab and Ctrl/Alt/Win combos go out as real key presses via KustKeys.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/mobile/widgets/trackpad_panel.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const double kKustUprightKeyboardHeight = 368;
const double kKustKeyboardMinWidth = 400;

const Color _kBg = Color(0xFF202124);
const Color _kKey = Color(0xFF3C4043);
const Color _kKeySpecial = Color(0xFF2D2F33);
const Color _kEnter = Color(0xFF8AB4F8);
const Color _kStrip = Color(0xFF15171C);
const Color _kChip = Color(0xFF2A2F38);
const Color _kChipEdge = Color(0xFF3A404B);
const Color _kAccent = Color(0xFF0071FF);
const Color _kLine = Color(0xFF26292F);

Future<void> kustApplyUpright(bool upright) =>
    SystemChrome.setPreferredOrientations(upright
        ? [DeviceOrientation.portraitUp]
        : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);

/// True while the phone is listening for voice typing.
final ValueNotifier<bool> kustListening = ValueNotifier(false);

/// True for a few seconds after dictation typed something, so the trackpad's
/// mic button can offer Send (Enter) in its place.
final ValueNotifier<bool> kustSendReady = ValueNotifier(false);
Timer? _sendReadyTimer;

void _setSendReady(bool ready) {
  _sendReadyTimer?.cancel();
  kustSendReady.value = ready;
  if (ready) {
    _sendReadyTimer =
        Timer(const Duration(seconds: 6), () => kustSendReady.value = false);
  }
}

/// Presses Enter on the PC to send what was just dictated.
void kustSendEnter(FFI ffi) {
  HapticFeedback.selectionClick();
  _setSendReady(false);
  KustKeys.tap(ffi, KustKeys.enter);
  KustKeyboard.typed.value = '';
}

/// Listens with the phone's speech recognizer (no popup) and types the
/// recognized text on the PC. Listening ends after a pause; calling this again
/// while listening finishes early. Used by both mic buttons.
Future<void> kustDictate(FFI ffi) async {
  if (kustListening.value) {
    HapticFeedback.selectionClick();
    platformFFI.invokeMethod('kust_dictate_stop');
    return;
  }
  if (!ffi.inputModel.keyboardInputAllowed) return;
  HapticFeedback.selectionClick();
  _setSendReady(false);
  kustListening.value = true;
  String? text;
  try {
    text = await platformFFI.invokeMethodWithResult<String>('kust_dictate');
  } on PlatformException catch (e) {
    showToast(e.code == 'permission'
        ? 'Allow microphone access to use voice typing'
        : (e.message ?? 'Voice typing failed'));
    return;
  } finally {
    kustListening.value = false;
  }
  if (text == null || text.trim().isEmpty) return;
  var t = text.trim();
  final prev = KustKeyboard.typed.value;
  if (prev.isNotEmpty && !prev.endsWith(' ')) t = ' $t';
  // A held Ctrl/Alt/Win would turn the dictated text into shortcuts.
  KustKeys.releaseAll(ffi);
  bind.sessionInputString(sessionId: ffi.sessionId, value: t);
  KustKeyboard.typed.value = prev + t;
  _setSendReady(true);
}

/// Mic icon that shows a spinning red ring while listening.
class KustMicIcon extends StatelessWidget {
  final double size;
  final Color color;

  const KustMicIcon(
      {Key? key, this.size = 20, this.color = const Color(0xFFCFD3D8)})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: kustListening,
      builder: (_, listening, __) {
        if (!listening) return Icon(Icons.mic, size: size, color: color);
        const red = Color(0xFFFF5A5F);
        return SizedBox(
          width: size + 8,
          height: size + 8,
          child: Stack(alignment: Alignment.center, children: [
            const SizedBox.expand(
                child: CircularProgressIndicator(strokeWidth: 2, color: red)),
            Icon(Icons.mic, size: size - 4, color: red),
          ]),
        );
      },
    );
  }
}

enum _Layer { abc, sym, sym2 }

class KustKeyboard extends StatefulWidget {
  final FFI ffi;
  final bool upright;
  final VoidCallback onMouse;
  final VoidCallback onRotate;

  /// Text typed since the last Enter, shown in the typed-text line.
  static final ValueNotifier<String> typed = ValueNotifier('');

  const KustKeyboard({
    Key? key,
    required this.ffi,
    required this.upright,
    required this.onMouse,
    required this.onRotate,
  }) : super(key: key);

  @override
  State<KustKeyboard> createState() => _KustKeyboardState();
}

class _KustKeyboardState extends State<KustKeyboard> {
  _Layer _layer = _Layer.abc;
  bool _shift = false;
  Timer? _repeat;

  FFI get _ffi => widget.ffi;
  bool get _isMac => _ffi.ffiModel.pi.platform == kPeerPlatformMacOS;
  bool get _allowed => _ffi.inputModel.keyboardInputAllowed;

  @override
  void initState() {
    super.initState();
    _ffi.inputModel.resetModifiers();
  }

  @override
  void dispose() {
    _repeat?.cancel();
    KustKeys.releaseAll(_ffi);
    super.dispose();
  }

  void _char(String c) {
    if (!_allowed) return;
    HapticFeedback.selectionClick();
    if (_shift && _layer == _Layer.abc) c = c.toUpperCase();
    if (!KustKeys.tapCharIfModified(_ffi, c)) {
      _ffi.inputModel.inputKey(c == ' ' ? 'VK_SPACE' : c);
      KustKeyboard.typed.value += c;
    }
    if (_shift) setState(() => _shift = false);
  }

  void _backspace() {
    if (!_allowed) return;
    KustKeys.tap(_ffi, KustKeys.backspace);
    final t = KustKeyboard.typed.value;
    if (t.isNotEmpty) KustKeyboard.typed.value = t.substring(0, t.length - 1);
  }

  void _backspaceDown() {
    HapticFeedback.selectionClick();
    _backspace();
    _repeat?.cancel();
    _repeat = Timer(const Duration(milliseconds: 400), () {
      _repeat =
          Timer.periodic(const Duration(milliseconds: 70), (_) => _backspace());
    });
  }

  void _backspaceUp() {
    _repeat?.cancel();
    _repeat = null;
  }

  /// The keyboard's ⇧ also acts as the PC's Shift for non-letter keys
  /// (Shift+Enter, Shift+Tab, Shift+arrows, Ctrl+Shift+Z); it is used up by
  /// the key it modifies.
  List<int> _takeShift() {
    if (!_shift) return const [];
    setState(() => _shift = false);
    return const [KustKeys.shift];
  }

  void _enter() {
    if (!_allowed) return;
    HapticFeedback.selectionClick();
    final shift = _takeShift();
    KustKeys.chord(_ffi, shift, KustKeys.enter);
    // Shift+Enter is a new line inside the same message, so keep the line.
    if (shift.isEmpty) KustKeyboard.typed.value = '';
  }

  void _key(int hid) {
    if (!_allowed) return;
    HapticFeedback.selectionClick();
    KustKeys.chord(_ffi, _takeShift(), hid);
  }

  void _shortcut(int hid) {
    if (!_allowed) return;
    HapticFeedback.selectionClick();
    KustKeys.chord(
        _ffi, [_isMac ? KustKeys.meta : KustKeys.ctrl, ..._takeShift()], hid);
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

  Future<void> _dictate() => kustDictate(_ffi);

  void _setLayer(_Layer layer) {
    HapticFeedback.selectionClick();
    setState(() {
      _layer = layer;
      _shift = false;
    });
  }

  Widget _chip(String label, VoidCallback onTap,
      {IconData? icon,
      bool active = false,
      bool rotate = false,
      VoidCallback? onLongPress}) {
    final bg = active ? _kAccent : (rotate ? const Color(0xFF2D3A52) : _kChip);
    final edge =
        active ? _kAccent : (rotate ? const Color(0xFF3C5D92) : _kChipEdge);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7), side: BorderSide(color: edge));
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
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
                      child: Text(label,
                          style: const TextStyle(
                              color: Color(0xFFE1E4E8), fontSize: 11.5)),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chips() {
    final h = widget.upright ? 34.0 : 30.0;
    return ValueListenableBuilder<int>(
      valueListenable: KustKeys.changes,
      builder: (_, __, ___) {
        final held = KustKeys.held;
        return Container(
          color: _kStrip,
          padding: EdgeInsets.fromLTRB(
              3, widget.upright ? 6 : 5, 3, widget.upright ? 6 : 4),
          child: Column(children: [
            SizedBox(
              height: h,
              child: Row(children: [
                _chip('Esc', () => _key(KustKeys.esc)),
                _chip('Tab', () => _key(KustKeys.tab)),
                _chip('Ctrl', () => _modifier(KustKeys.ctrl),
                    active: held.contains(KustKeys.ctrl)),
                _chip('Alt', () => _modifier(KustKeys.alt),
                    active: held.contains(KustKeys.alt)),
                _isMac
                    ? _chip('Cmd', () => _modifier(KustKeys.meta),
                        active: held.contains(KustKeys.meta))
                    : _chip('Win', _win,
                        onLongPress: () => _modifier(KustKeys.meta),
                        active: held.contains(KustKeys.meta)),
                _chip('', widget.onRotate,
                    icon: widget.upright
                        ? Icons.stay_current_landscape
                        : Icons.stay_current_portrait,
                    rotate: true),
              ]),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: h,
              child: Row(children: [
                _chip('Copy', () => _shortcut(KustKeys.keyC)),
                _chip('Paste', () => _shortcut(KustKeys.keyV)),
                _chip('Undo', () => _shortcut(KustKeys.keyZ)),
                _chip('', () => _key(KustKeys.left),
                    icon: Icons.keyboard_arrow_left),
                _chip('', () => _key(KustKeys.up),
                    icon: Icons.keyboard_arrow_up),
                _chip('', () => _key(KustKeys.down),
                    icon: Icons.keyboard_arrow_down),
                _chip('', () => _key(KustKeys.right),
                    icon: Icons.keyboard_arrow_right),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Widget _ch(String c) => _GKey(
      label: _shift && _layer == _Layer.abc ? c.toUpperCase() : c,
      onTap: () => _char(c));

  List<Widget> _chars(String s) => s.split('').map(_ch).toList();

  Widget _bottomRow() => _row([
        _GKey(
            label: _layer == _Layer.abc ? '?123' : 'ABC',
            flex: 3,
            special: true,
            fontSize: 13,
            onTap: () =>
                _setLayer(_layer == _Layer.abc ? _Layer.sym : _Layer.abc)),
        _GKey(icon: Icons.mouse_outlined, special: true, onTap: widget.onMouse),
        _GKey(label: ',', special: true, onTap: () => _char(',')),
        _GKey(
            label: 'space',
            flex: 8,
            fontSize: 12,
            labelColor: const Color(0xFF9AA0A6),
            onTap: () => _char(' ')),
        _GKey(label: '.', special: true, onTap: () => _char('.')),
        _GKey(icon: Icons.keyboard_return, flex: 3, enter: true, onTap: _enter),
      ]);

  Widget _backspaceKey() => _GKey(
      icon: Icons.backspace_outlined,
      flex: 3,
      special: true,
      onDown: _backspaceDown,
      onUp: _backspaceUp);

  Widget _row(List<Widget> keys) => Expanded(child: Row(children: keys));

  Widget _keys() {
    final gap = SizedBox(height: widget.upright ? 8 : 6);
    final List<Widget> rows;
    switch (_layer) {
      case _Layer.abc:
        rows = [
          _row(_chars('qwertyuiop')),
          _row([
            const Spacer(),
            ..._chars('asdfghjkl'),
            const Spacer(),
          ]),
          _row([
            _GKey(
                icon: Icons.arrow_upward,
                flex: 3,
                special: true,
                active: _shift,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _shift = !_shift);
                }),
            ..._chars('zxcvbnm'),
            _backspaceKey(),
          ]),
          _bottomRow(),
        ];
        break;
      case _Layer.sym:
        rows = [
          _row(_chars('1234567890')),
          _row(_chars('@#\$_&-+()/')),
          _row([
            _GKey(
                label: '=\\<',
                flex: 3,
                special: true,
                fontSize: 13,
                onTap: () => _setLayer(_Layer.sym2)),
            ..._chars('*"\':;!?'),
            _backspaceKey(),
          ]),
          _bottomRow(),
        ];
        break;
      case _Layer.sym2:
        rows = [
          _row(_chars('~`|\\=^{}[]')),
          _row(_chars('<>%€£¥©°•×')),
          _row([
            _GKey(
                label: '?123',
                flex: 3,
                special: true,
                fontSize: 13,
                onTap: () => _setLayer(_Layer.sym)),
            ..._chars('÷¶π√✓…§'),
            _backspaceKey(),
          ]),
          _bottomRow(),
        ];
        break;
    }
    return Column(children: [
      rows[0],
      gap,
      rows[1],
      gap,
      rows[2],
      gap,
      rows[3],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.upright) {
      return Container(
        height: kKustUprightKeyboardHeight,
        color: _kBg,
        child: Column(children: [
          SizedBox(
              height: 40,
              child:
                  _TypedLine(fontSize: 14, borderTop: true, onMic: _dictate)),
          _chips(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(3, 8, 3, 10),
              child: _keys(),
            ),
          ),
        ]),
      );
    }
    return Container(
      color: _kBg,
      child: Column(children: [
        _chips(),
        SizedBox(height: 34, child: _TypedLine(fontSize: 13, onMic: _dictate)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 6, 3, 6),
            child: _keys(),
          ),
        ),
      ]),
    );
  }
}

/// Gboard-style key. Taps commit on release; [onDown]/[onUp] make a key that
/// acts on press and repeats while held (Backspace).
class _GKey extends StatefulWidget {
  final String? label;
  final IconData? icon;
  final int flex;
  final bool special;
  final bool enter;
  final bool active;
  final double fontSize;
  final Color? labelColor;
  final VoidCallback? onTap;
  final VoidCallback? onDown;
  final VoidCallback? onUp;

  const _GKey({
    this.label,
    this.icon,
    this.flex = 2,
    this.special = false,
    this.enter = false,
    this.active = false,
    this.fontSize = 18,
    this.labelColor,
    this.onTap,
    this.onDown,
    this.onUp,
  });

  @override
  State<_GKey> createState() => _GKeyState();
}

class _GKeyState extends State<_GKey> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    Color bg = widget.enter
        ? _kEnter
        : (widget.active ? _kEnter : (widget.special ? _kKeySpecial : _kKey));
    if (_pressed) bg = Color.lerp(bg, Colors.white, 0.18)!;
    final fg = (widget.enter || widget.active)
        ? const Color(0xFF202124)
        : (widget.labelColor ?? const Color(0xFFE8EAED));
    final radius = BorderRadius.circular(widget.enter ? 20 : 6);
    final content = Center(
      child: widget.icon != null
          ? Icon(widget.icon, size: 20, color: fg)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(widget.label ?? '',
                  style: TextStyle(color: fg, fontSize: widget.fontSize)),
            ),
    );
    return Expanded(
      flex: widget.flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.5),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) {
            _setPressed(true);
            widget.onDown?.call();
          },
          onPointerUp: (_) {
            _setPressed(false);
            widget.onUp?.call();
          },
          onPointerCancel: (_) {
            _setPressed(false);
            widget.onUp?.call();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              decoration: BoxDecoration(color: bg, borderRadius: radius),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// One-line view of the text typed since the last Enter, keeping the end of
/// long text visible.
class _TypedLine extends StatelessWidget {
  final double fontSize;
  final bool borderTop;
  final VoidCallback onMic;

  const _TypedLine(
      {required this.fontSize, required this.onMic, this.borderTop = false});

  @override
  Widget build(BuildContext context) {
    const line = BorderSide(color: _kLine);
    return Container(
      decoration: BoxDecoration(
        color: _kStrip,
        border: Border(top: borderTop ? line : BorderSide.none, bottom: line),
      ),
      padding: const EdgeInsets.only(left: 10),
      child: Row(children: [
        const Icon(Icons.edit, size: 14, color: Color(0xFF6AA8FF)),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            return ValueListenableBuilder<String>(
              valueListenable: KustKeyboard.typed,
              builder: (_, text, __) {
                if (text.isEmpty) {
                  return Text('Typed text appears here',
                      maxLines: 1,
                      style: TextStyle(
                          color: const Color(0xFF6B717B), fontSize: fontSize));
                }
                final maxChars =
                    (constraints.maxWidth / (fontSize * 0.56)).floor();
                final shown = text.length > maxChars && maxChars > 1
                    ? '…${text.substring(text.length - maxChars + 1)}'
                    : text;
                return Text(shown,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                        color: const Color(0xFFE8EAED), fontSize: fontSize));
              },
            );
          }),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onMic,
            child: const SizedBox(
              width: 46,
              height: double.infinity,
              child: Center(
                  child: KustMicIcon(size: 20, color: Color(0xFF8AB4F8))),
            ),
          ),
        ),
      ]),
    );
  }
}
