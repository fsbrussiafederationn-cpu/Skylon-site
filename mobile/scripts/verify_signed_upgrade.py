"""Install and exercise a signed upgrade on the disposable CI emulator."""
import re
import struct
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PACKAGE = 'com.skylon.lumoplatform'
ACTIVITY = PACKAGE + '/.MainActivity'
UI_PATH = '/sdcard/skylon-release-smoke.xml'
PIN = '438291'


def adb(*args, timeout=50):
    return subprocess.check_output(['adb', *args], text=True, timeout=timeout)


def launch():
    result = adb('shell', 'am', 'start', '-W', '-n', ACTIVITY)
    if 'Status: ok' not in result:
        raise RuntimeError(result)


def bounds(node):
    return tuple(int(value) for value in re.findall(r'\d+', node.attrib['bounds']))


def tap(node):
    x1, y1, x2, y2 = bounds(node)
    adb('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))


def wait_for(predicate, description, timeout=50):
    deadline = time.monotonic() + timeout
    labels = []
    while time.monotonic() < deadline:
        try:
            adb('shell', 'uiautomator', 'dump', UI_PATH, timeout=12)
            nodes = list(ET.fromstring(adb('exec-out', 'cat', UI_PATH, timeout=5)).iter('node'))
        except (subprocess.SubprocessError, ET.ParseError):
            time.sleep(1)
            continue
        labels = [node.get('text') for node in nodes if node.get('text')]
        for node in nodes:
            if node.get('resource-id', '').endswith(':id/permission_deny_button'):
                tap(node)
                break
            if predicate(node):
                return node
        time.sleep(1)
    raise RuntimeError(f'{description} not visible. Current labels: {labels}')


def text(value):
    return wait_for(lambda node: node.get('text') == value, repr(value))


def pin_field(hint):
    return wait_for(lambda node: node.get('class') == 'android.widget.EditText'
                    and node.get('text') == hint, hint)


def verify_screenshot(heading):
    frame = subprocess.check_output(['adb', 'exec-out', 'screencap'], timeout=20)
    width, height, pixel_format = struct.unpack_from('<III', frame)
    frame_size = width * height * 4
    if pixel_format not in (1, 2, 5) or len(frame) - frame_size not in (12, 16):
        raise RuntimeError(f'Unexpected Android capture format {pixel_format}')
    pixels = memoryview(frame)[-frame_size:]
    left, top, right, bottom = bounds(heading)
    if not (0 <= left < right <= width and 0 <= top < bottom <= height):
        raise RuntimeError('The website heading is outside the capture bounds.')
    for y in range(top, bottom):
        for x in range(left, right):
            offset = 4 * (y * width + x)
            if min(pixels[offset:offset + 3]) >= 160:
                print('Screen capture includes the visible SKYLON sign-in heading.')
                return
    raise RuntimeError('The screen capture does not show the website heading.')


def main():
    old_apk, new_apk, version = sys.argv[1:]
    print(adb('install', old_apk).strip(), flush=True)
    launch()
    text('Защита SKYLON')
    tap(pin_field('PIN-код'))
    adb('shell', 'input', 'text', PIN)
    tap(pin_field('Повторите PIN-код'))
    adb('shell', 'input', 'text', PIN)
    adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
    tap(text('Сохранить PIN-код'))

    adb('shell', 'am', 'force-stop', PACKAGE)
    launch()
    text('SKYLON Secure')
    adb('shell', 'am', 'force-stop', PACKAGE)
    print(adb('install', '-r', new_apk).strip(), flush=True)
    assert f'versionName={version}' in adb('shell', 'dumpsys', 'package', PACKAGE)
    launch()
    text('SKYLON Secure')
    for digit in PIN:
        tap(text(digit))
    tap(text('Разблокировать'))
    verify_screenshot(text('Вход в SKYLON'))
    print(f'Signed Android {version} retained the previous PIN and opened the live SKYLON site.')


if __name__ == '__main__':
    main()
