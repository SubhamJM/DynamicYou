"""Answer line-delimited position requests over a single session bus connection."""

import sys

import dbus


def read_position(bus, name):
    # Never activate a player that closed between selection and the query.
    if not name.startswith("org.mpris.MediaPlayer2."):
        return -1
    message = dbus.lowlevel.MethodCallMessage(
        name, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Get"
    )
    message.set_auto_start(False)
    message.append("org.mpris.MediaPlayer2.Player", "Position", signature="ss")
    reply = bus.send_message_with_reply_and_block(message, 0.8)
    return int(reply.get_args_list()[0])


if __name__ == "__main__":
    bus = dbus.SessionBus()
    for line in sys.stdin:
        serial, _, name = line.strip().partition(" ")
        try:
            position = read_position(bus, name)
        except (dbus.DBusException, ValueError, TypeError, IndexError):
            position = -1
        print(serial, position, flush=True)
