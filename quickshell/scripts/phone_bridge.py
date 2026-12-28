"""On-demand KDE Connect session. Only explicit commands can pair or send."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import threading
import time
from urllib.parse import urlsplit, unquote

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

SERVICE = 'org.kde.kdeconnect'
BASE = '/modules/kdeconnect'
DEVICE = SERVICE + '.device'


def start(bus):
    if bus.name_has_owner(SERVICE):
        return
    exe = shutil.which('kdeconnectd')
    env = os.environ.copy()
    if not exe:
        prefix = Path.home() / '.local/lib/dynamic-you/phone/usr'
        exe = prefix / 'bin/kdeconnectd'
        if not exe.exists():
            raise ValueError('Install kdeconnect, then refresh.')
        for key, folder, default in [('LD_LIBRARY_PATH', 'lib', ''),
                                     ('QT_PLUGIN_PATH', 'lib/qt6/plugins', ''),
                                     ('PATH', 'bin', os.defpath),
                                     ('XDG_DATA_DIRS', 'share', '/usr/local/share:/usr/share')]:
            env[key] = os.pathsep.join(filter(None, [str(prefix / folder), env.get(key) or default]))
    proc = subprocess.Popen([exe], env=env, stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                            start_new_session=True)
    for _ in range(60):
        if bus.name_has_owner(SERVICE):
            return
        if proc.poll() is not None:
            break
        time.sleep(.08)
    raise ValueError('Could not start KDE Connect. Open it and refresh.')


def payload(kind, value):
    if not isinstance(value, str) or not value.strip() or '\0' in value:
        raise ValueError('Drop a file, link or selected text.')
    if len(value.encode()) > 65536:
        raise ValueError('Save large text as a file first.')
    if kind == 'text':
        return 'shareText', value
    url = urlsplit(value)
    if kind == 'url' and url.scheme in ('http', 'https') and url.hostname:
        return 'shareUrls', [value]
    if (kind != 'url' or url.scheme != 'file' or url.netloc not in ('', 'localhost')
            or not url.path.startswith('/') or url.query or url.fragment):
        raise ValueError('Only local files and web links are supported.')
    path = Path(unquote(url.path, errors='strict'))
    if not path.is_file() or not os.access(path, os.R_OK):
        raise ValueError('File unavailable. Zip folders before sharing.')
    return 'shareUrls', [path.as_uri()]


def emit(**values):
    print(json.dumps(values), flush=True)


class Link:
    def __init__(self, bus):
        self.bus = bus
        self.address = ''
        try:
            result = subprocess.check_output(['ip','-j','-4','addr','show','up','scope','global'], timeout=2)
            addresses = [(not dev['ifname'].startswith(('wl','en')), a['local'])
                         for dev in json.loads(result) for a in dev['addr_info']]
            if addresses:
                self.address = sorted(addresses)[0][1]
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
        self.pending = False
        self.daemon = self.interface(BASE, SERVICE + '.daemon')
        bus.add_signal_receiver(self.changed, bus_name=SERVICE, path_keyword='path')
        bus.add_signal_receiver(self.owner, signal_name='NameOwnerChanged',
                                dbus_interface='org.freedesktop.DBus', arg0=SERVICE)

    def interface(self, path, name):
        return dbus.Interface(self.bus.get_object(SERVICE, path, introspect=False), name)

    def properties(self, path, plugin=''):
        try:
            return self.interface(path + ('/' + plugin if plugin else ''),
                                  dbus.PROPERTIES_IFACE).GetAll(
                DEVICE + ('.' + plugin if plugin else ''), timeout=2)
        except dbus.DBusException:
            if not plugin:
                raise
            return {}

    def owner(self, name, old, new):
        if not new:
            emit(devices=[], error='KDE Connect stopped. Refresh to retry.')
        else:
            self.changed()

    def changed(self, *args, path=BASE):
        if not self.pending and (path == BASE or '/devices/' in path and
                                 (path.count('/') == 4 or path.endswith(('/battery', '/connectivity_report', '/notifications')))):
            self.pending = True
            GLib.timeout_add(200, self.snapshot)

    def read(self, key):
        path = BASE + '/devices/' + key
        p = self.properties(path)
        online = bool(p.get('isReachable'))
        paired = bool(p.get('isPaired'))
        plugins = []
        if online and paired:
            plugins = self.interface(path, DEVICE).loadedPlugins(timeout=2)
        battery = self.properties(path, 'battery') if 'kdeconnect_battery' in plugins else {}
        net = self.properties(path, 'connectivity_report') if 'kdeconnect_connectivity_report' in plugins else {}
        alerts = -1
        if 'kdeconnect_notifications' in plugins:
            try:
                alerts = len(self.interface(path + '/notifications', DEVICE + '.notifications')
                             .activeNotifications(timeout=1))
            except dbus.DBusException:
                pass
        return dict(alerts=alerts, key=key, name=p.get('name') or key, online=online, paired=paired,
                    incoming=bool(p.get('isPairRequestedByPeer')), pending=bool(p.get('isPairRequested')),
                    code=p.get('verificationKey', ''), battery=int(battery.get('charge', -1)),
                    charging=bool(battery.get('isCharging')), network=net.get('cellularNetworkType', ''),
                    strength=int(net.get('cellularNetworkStrength', -1)),
                    share='kdeconnect_share' in plugins, ping='kdeconnect_ping' in plugins,
                    ring='kdeconnect_findmyphone' in plugins)

    def snapshot(self, discover=False):
        self.pending = False
        try:
            devices = [self.read(k) for k in self.daemon.devices(timeout=3)]
            devices.sort(key=lambda d: (not d['online'], not d['paired'], d['name'].lower()))
            emit(devices=devices, address=self.address, host=self.daemon.announcedName(timeout=2))
            if discover and not any(d['online'] for d in devices):
                self.daemon.forceOnNetworkChange(timeout=3)
                self.changed()
        except dbus.DBusException:
            emit(devices=[], error='Cannot read devices. Refresh to retry.')
        return False

    def run(self, msg):
        op = msg['op']
        if op == 'refresh':
            self.daemon.forceOnNetworkChange(timeout=3)
            return
        key = msg['key']
        if key not in self.daemon.devices(timeout=2):
            raise ValueError('Device unavailable.')
        d = self.read(key)
        if not d['online']:
            raise ValueError('Device disconnected.')
        path = BASE + '/devices/' + key
        pairing = dict(pair='requestPairing', accept='acceptPairing', cancel='cancelPairing')
        if op in pairing and not d['paired']:
            if op == 'accept' and (not d['incoming'] or msg.get('code') != d['code']):
                raise ValueError('Pairing request changed. Check the code again.')
            getattr(self.interface(path, DEVICE), pairing[op])(timeout=3)
            return
        if not d['paired']:
            raise ValueError('Pair the device first.')
        if op == 'send' and d['share']:
            method, arg = payload(msg['kind'], msg['value'])
            getattr(self.interface(path + '/share', DEVICE + '.share'), method)(arg, timeout=4)
        elif op == 'ping' and d['ping']:
            self.interface(path + '/ping', DEVICE + '.ping').sendPing(timeout=3)
        elif op == 'ring' and d['ring']:
            self.interface(path + '/findmyphone', DEVICE + '.findmyphone').ring(timeout=3)
        else:
            raise ValueError('Enable the plugin in KDE Connect.')

    def command(self, msg):
        try:
            self.run(msg)
            emit(done=msg['op'], token=msg.get('token'))
        except (ValueError, OSError, KeyError, dbus.DBusException) as exc:
            emit(error=str(exc) if isinstance(exc, ValueError) else 'Request failed. Check KDE Connect.',
                 token=msg.get('token'))
        self.changed()
        return False


def main():
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    start(bus)
    loop = GLib.MainLoop()
    link = Link(bus)
    link.snapshot(discover=True)

    def listen():
        for line in sys.stdin:
            GLib.idle_add(link.command, json.loads(line))
        GLib.idle_add(loop.quit)

    threading.Thread(target=listen, daemon=True).start()
    loop.run()


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, dbus.DBusException) as exc:
        emit(devices=[], error=str(exc) if isinstance(exc, ValueError) else 'Check KDE Connect and refresh.')
