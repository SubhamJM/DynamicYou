import QtQuick
import QtTest
import "../../modules/AudioDevices.js" as AudioDevices

TestCase {
    name: "AudioDevices"
    readonly property string sample: "Audio\n ├─ Sinks:\n │ * 41. Speaker [vol: 0.70]\n │   52. Headset [vol: 0.35 MUTED]\n ├─ Sources:\n │ * 57. Headset Mic\n ├─ Streams:\n 61. Player\nVideo\n ├─ Sources:\n │ * 29. Camera"

    function test_sections() {
        const devices = AudioDevices.parse(sample)
        compare(devices.sinks.length, 2)
        compare(devices.sinks[1].desc, "Headset")
        compare(devices.sources.length, 1)
        compare(devices.sources[0].id, "57")
    }

    function test_defaultChange() {
        const before = AudioDevices.parse(sample)
        const after = AudioDevices.parse(sample.replace("* 41", "  41").replace("  52", "* 52"))
        verify(!AudioDevices.equal(before.sinks, after.sinks))
        verify(AudioDevices.equal(before.sources, after.sources))
        verify(after.sinks[1].isDefault)
    }

    function test_volumeOnly() {
        verify(AudioDevices.equal(AudioDevices.parse(sample).sinks,
                                  AudioDevices.parse(sample.replace("0.70", "0.90")).sinks))
    }
}
