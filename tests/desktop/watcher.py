"""Exercise the public SNI protocol in an isolated Xvfb and session bus."""
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

SERVICE = "org.kde.StatusNotifierWatcher"
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()


class Watcher(dbus.service.Object):
    def __init__(self):
        super().__init__(bus, "/StatusNotifierWatcher")
        self.name = None

    @dbus.service.method(SERVICE, in_signature="s", out_signature="")
    def RegisterStatusNotifierItem(self, name):
        self.name = str(name)

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature="s", out_signature="a{sv}")
    def GetAll(self, _):
        return {"IsStatusNotifierHostRegistered": dbus.Boolean(True)}


def until(predicate):
    deadline = time.monotonic() + 9
    ctx = GLib.MainContext.default()
    while time.monotonic() < deadline:
        for _ in range(15):
            if not ctx.iteration(False):
                break
        if predicate():
            return
        time.sleep(0.05)
    raise AssertionError(log.read_text())


with tempfile.TemporaryDirectory() as folder:
    log = Path(folder) / "events"
    os.environ.update(PEAKMON_DATA_DIR=folder, PEAKMON_WINDOW_CHECK="1")
    with log.open("w") as stream, subprocess.Popen([sys.argv[1]], stderr=stream) as process:
        try:
            until(lambda: "View Overview" in log.read_text())
            watcher = Watcher()
            bus.request_name(SERVICE)
            until(lambda: watcher.name and "SNI host true" in log.read_text())
            item = bus.get_object(watcher.name, "/StatusNotifierItem")
            tooltip = item.Get("org.kde.StatusNotifierItem", "ToolTip",
                               dbus_interface=dbus.PROPERTIES_IFACE)
            assert "CPU " in str(tooltip)
            item.Activate(12, 12, dbus_interface="org.kde.StatusNotifierItem")
            until(lambda: "View Quick" in log.read_text())
            subprocess.run([sys.argv[1]], check=True, timeout=5)
            until(lambda: log.read_text().count("View Overview") >= 2)
            for _ in range(2):
                item.Activate(12, 12, dbus_interface="org.kde.StatusNotifierItem")
            until(lambda: "View Hidden" in log.read_text())
            bus.release_name(SERVICE)
            until(lambda: log.read_text().count("View Overview") >= 3)
            until(lambda: "SNI watcher false" in log.read_text().split("SNI host true", 1)[1])
            watcher.name = None
            bus.request_name(SERVICE)
            until(lambda: watcher.name is not None)
            print("No tray, late host, real tooltip, activation, relaunch, hidden recovery and re-registration passed")
        finally:
            process.terminate()
            process.wait(timeout=8)
