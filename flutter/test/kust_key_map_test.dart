import 'package:flutter_hbb/mobile/widgets/kust_key_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Ctrl plus a symbol presses the symbol key, not typed text', () {
    // Reported: Ctrl then "+" typed "+" instead of zooming in.
    expect(kustShortcutKeyForChar('+'), (0x2E, false));
    expect(kustShortcutKeyForChar('-'), (0x2D, false));
    expect(kustShortcutKeyForChar('/'), (0x38, false));
    expect(kustShortcutKeyForChar('?'), (0x38, true));
  });

  test('Ctrl with an uppercase letter keeps Shift (Ctrl+Shift+T)', () {
    expect(kustShortcutKeyForChar('t'), (0x17, false));
    expect(kustShortcutKeyForChar('T'), (0x17, true));
    expect(kustShortcutKeyForChar('!'), (0x1E, true));
    expect(kustShortcutKeyForChar(')'), (0x27, true));
  });

  test('characters with no US key are left to the text path', () {
    expect(kustShortcutKeyForChar('€'), isNull);
    expect(kustShortcutKeyForChar('ab'), isNull);
  });
}
