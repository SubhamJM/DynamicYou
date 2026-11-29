import QtQuick
import QtMultimedia
import qs.services

Item {
    id: root
    required property var clickPack
    required property var errorPack
    required property int poolSize
    required property real volume

    readonly property alias errorPlayer: errorEffect

    function keyAt(index) {
        return keyPool.objectAt(index);
    }

    Instantiator {
        id: keyPool
        model: root.poolSize

        delegate: SoundEffect {
            required property int index
            source: TypingSoundPacks.variantUrl(root.clickPack, index)
            volume: root.volume
        }
    }

    SoundEffect {
        id: errorEffect
        source: TypingSoundPacks.variantUrl(root.errorPack, 0)
        volume: root.volume
    }
}
