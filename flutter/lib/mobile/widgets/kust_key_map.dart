// Kustdesk: which physical key (USB HID usage code) types a character on a US
// layout. Kept free of app imports so it can be unit-tested on the VM.

const int kHidKeyA = 0x04;
const int kHidEnter = 0x28;
const int kHidSpace = 0x2C;
const int kHidEqualPlus = 0x2E;

/// US-layout symbol keys: unshifted character, shifted character, HID code.
const _symbolKeys = [
  ('-', '_', 0x2D),
  ('=', '+', kHidEqualPlus),
  ('[', '{', 0x2F),
  (']', '}', 0x30),
  ('\\', '|', 0x31),
  (';', ':', 0x33),
  ("'", '"', 0x34),
  ('`', '~', 0x35),
  (',', '<', 0x36),
  ('.', '>', 0x37),
  ('/', '?', 0x38),
];
const _shiftedDigits = '!@#\$%^&*()';

/// The key that types [c] on a US layout, and whether it needs Shift.
(int, bool)? kustKeyForChar(String c) {
  if (c.length != 1) return null;
  final u = c.codeUnitAt(0);
  if (u >= 0x61 && u <= 0x7A) return (kHidKeyA + (u - 0x61), false);
  if (u >= 0x41 && u <= 0x5A) return (kHidKeyA + (u - 0x41), true);
  if (u >= 0x31 && u <= 0x39) return (0x1E + (u - 0x31), false);
  if (u == 0x30) return (0x27, false);
  final digit = _shiftedDigits.indexOf(c);
  if (digit >= 0) return (0x1E + digit, true);
  if (c == ' ') return (kHidSpace, false);
  if (c == '\n') return (kHidEnter, false);
  for (final (plain, shifted, hid) in _symbolKeys) {
    if (c == plain) return (hid, false);
    if (c == shifted) return (hid, true);
  }
  return null;
}

/// The key to press for [c] while Ctrl/Alt/Win is held. "Ctrl +" means Ctrl
/// and the =/+ key, which is how Windows apps define zoom in; adding Shift
/// would make it a different shortcut in some apps.
(int, bool)? kustShortcutKeyForChar(String c) =>
    c == '+' ? (kHidEqualPlus, false) : kustKeyForChar(c);
