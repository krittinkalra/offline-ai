"""Drives the Android app through adb for manual-style tests and recordings.

  python3 -I tool/adb_ui.py tap "<text or content-desc>"   tap the element
  python3 -I tool/adb_ui.py type "<text>"                  type into focus
  python3 -I tool/adb_ui.py dump                           list labelled elements
  python3 -I tool/adb_ui.py shot <file.png>                screenshot
"""
import os, re, subprocess, sys, xml.etree.ElementTree as ET

ADB = os.path.expanduser('~/Library/Android/sdk/platform-tools/adb')


def adb(*args, **kw):
    return subprocess.run([ADB, *args], capture_output=True, **kw)


def nodes():
    adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
    xml = adb('exec-out', 'cat', '/sdcard/ui.xml').stdout.decode('utf-8', 'replace')
    for n in ET.fromstring(xml).iter('node'):
        label = (n.get('text') or '') + ' ' + (n.get('content-desc') or '')
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', n.get('bounds')))
        yield label.strip(), ((x1 + x2) // 2, (y1 + y2) // 2), n


def main():
    cmd, *rest = sys.argv[1:]
    if cmd == 'dump':
        for label, c, n in nodes():
            if label or n.get('clickable') == 'true':
                print(c, n.get('class').split('.')[-1], repr(label[:70]))
    elif cmd == 'tap':
        want = rest[0].lower()
        matches = [(l, c) for l, c, _ in nodes() if want in l.lower()]
        if not matches:
            sys.exit(f'not found: {rest[0]}')
        label, (x, y) = matches[-1] if len(rest) > 1 and rest[1] == 'last' else matches[0]
        adb('shell', 'input', 'tap', str(x), str(y))
        print('tapped', repr(label[:50]), x, y)
    elif cmd == 'type':
        adb('shell', 'input', 'text', rest[0].replace(' ', '%s'))
    elif cmd == 'shot':
        open(rest[0], 'wb').write(adb('exec-out', 'screencap', '-p').stdout)


main()
