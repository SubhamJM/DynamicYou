"""Report external USB peripherals while Device Hub is open."""

import json
import time

import pyudev


def classify(product, interfaces, phone, controller):
    name = product.lower()
    if phone or "android" in name or "iphone" in name:
        return "smartphone"
    if controller or any(k in name for k in ("gamepad", "controller", "joystick")):
        return "sports_esports"
    if ":08" in interfaces:
        return "hard_drive"
    if ":01" in interfaces:
        return "headphones"
    if "receiver" in name or "dongle" in name:
        return "settings_input_antenna"
    if "mouse" in name:
        return "mouse"
    if ":030101" in interfaces:
        return "keyboard"
    if ":030102" in interfaces:
        return "mouse"
    if ":0e" in interfaces:
        return "videocam"
    return "usb"


def devices(context):
    pads = set()
    for dev in context.list_devices(subsystem="input", ID_INPUT_JOYSTICK="1"):
        parent = dev.find_parent("usb", "usb_device")
        if parent is not None:
            pads.add(parent.sys_path)
    result = []
    for dev in context.list_devices(subsystem="usb", DEVTYPE="usb_device"):
        if (
            dev.sys_name.startswith("usb")
            or dev.attributes.get("removable") == b"fixed"
        ):
            continue
        interfaces = dev.get("ID_USB_INTERFACES", "")
        if interfaces.startswith(":09"):
            continue
        name = dev.attributes.get("product", b"").decode(errors="replace").strip()
        name = name or dev.get("ID_MODEL_FROM_DATABASE") or "USB device"
        icon = classify(
            name, interfaces, dev.get("ID_MTP_DEVICE") == "1", dev.sys_path in pads
        )
        result.append({"name": name, "icon": icon, "key": dev.sys_name})
    return result


def watch():
    context = pyudev.Context()
    monitor = pyudev.Monitor.from_netlink(context)
    monitor.filter_by("usb")
    monitor.filter_by("input")
    monitor.start()
    last = None
    while True:
        rows = devices(context)
        if rows != last:
            print(json.dumps(rows), flush=True)
            last = rows
        monitor.poll()
        time.sleep(0.25)
        while monitor.poll(timeout=0) is not None:
            pass


if __name__ == "__main__":
    watch()
