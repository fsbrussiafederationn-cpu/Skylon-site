"""Install and exercise a signed upgrade on the disposable CI emulator."""
import re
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


def tap(node):
    x1, y1, x2, y2 = (int(value) for value in re.findall(r'\d+', node.attrib['bounds']))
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
    text('Вход в SKYLON')
    print(f'Signed Android {version} retained the previous PIN and opened the live SKYLON site.')


if __name__ == '__main__':
    main()
