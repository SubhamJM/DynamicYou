import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import "../matusnip" as Matus

Item {
    id: root
    property var imageData
    property var fallbackTags: []
    property real rowHeight: 180
    property bool aspectCrop: false
    property bool lazyTagFetch: false
    property bool manualDownload: false
    property string previewDownloadPath: ""
    property string downloadPath: ""
    property string nsfwPath: ""
    property real imageRadius: 14
    property bool showBackground: true
    property bool enableTooltip: true
    property int maxTagStringLineLength: 50

    readonly property real imageAspect: Math.max(0.3, Number(imageData?.aspect_ratio ?? 1))
    readonly property string formattedTags: {
        const pid = String(root.imageData?.id ?? "")
        const detailed = pid !== "" ? (Wallhaven.wallpaperDetails?.[pid]?.tags ?? null) : null
        if (Array.isArray(detailed) && detailed.length > 0) {
            return detailed.slice(0, 4).map(t => String(t?.name ?? "").trim()).filter(Boolean).join(" · ")
        }
        const raw = String(root.imageData?.tags ?? "").trim()
        if (raw.length > 0) {
            return raw.split(/\s+/).filter(Boolean).slice(0, 4).map(t => t.replace(/_/g, " ")).join(" · ")
        }
        const fb = Array.isArray(root.fallbackTags) ? root.fallbackTags : []
        return fb.slice(0, 3).map(t => String(t).replace(/_/g, " ")).join(" · ")
    }

    implicitWidth: rowHeight * imageAspect
    implicitHeight: rowHeight

    Timer {
        id: tagFetchTimer
        interval: 350
        onTriggered: {
            if (imgMa.containsMouse && root.imageData?.id)
                Wallhaven.ensureWallpaperTags(root.imageData.id)
        }
    }

    Rectangle {
        id: cardFrame
        anchors.fill: parent
        radius: root.imageRadius
        color: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
        border.width: 1
        border.color: Qt.rgba(255, 255, 255, 0.10)
        scale: imgMa.pressed ? 0.992 : (imgMa.containsMouse ? 1.006 : 1.0)
        transformOrigin: Item.Center

        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Item {
            anchors.fill: parent

            Image {
                id: thumbImg
                anchors.fill: parent
                fillMode: root.aspectCrop ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                cache: false
                source: root.imageData?.preview_url ?? ""
                sourceSize.width: Math.max(1, Math.round(root.implicitWidth * 1.2))
                sourceSize.height: Math.max(1, Math.round(root.implicitHeight * 1.2))
            }

            // Sleek hover overlay: bottom obsidian gradient + resolution + concise curated tags
            Item {
                anchors.fill: parent
                opacity: imgMa.containsMouse ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                // Top-right subtle expand glyph
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 8
                    width: 24
                    height: 24
                    radius: 12
                    color: Qt.rgba(Theme.colors.bg.r, Theme.colors.bg.g, Theme.colors.bg.b, 0.72)

                    Text {
                        anchors.centerIn: parent
                        text: "open_in_full"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 13
                        font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        color: Theme.text
                    }
                }

                // Bottom scrim + resolution + formatted tags
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.min(parent.height * 0.52, hoverMetaRow.implicitHeight + 28)
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.45; color: Qt.rgba(Theme.colors.bg.r, Theme.colors.bg.g, Theme.colors.bg.b, 0.56) }
                        GradientStop { position: 1.0; color: Qt.rgba(Theme.colors.bg.r, Theme.colors.bg.g, Theme.colors.bg.b, 0.90) }
                    }

                    RowLayout {
                        id: hoverMetaRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 10
                            rightMargin: 10
                            bottomMargin: 8
                        }
                        spacing: 6

                        Rectangle {
                            visible: (root.imageData?.width ?? 0) > 0 && (root.imageData?.height ?? 0) > 0
                            implicitHeight: 20
                            implicitWidth: dimLabel.implicitWidth + 12
                            radius: 10
                            color: Qt.alpha(Theme.text, 0.14)

                            Text {
                                id: dimLabel
                                anchors.centerIn: parent
                                text: (root.imageData?.width ?? 0) + "×" + (root.imageData?.height ?? 0)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                color: Theme.text
                                renderType: Text.QtRendering
                                font.hintingPreference: Font.PreferNoHinting
                            }
                        }

                        Text {
                            visible: root.enableTooltip && root.formattedTags.length > 0
                            Layout.fillWidth: true
                            text: root.formattedTags
                            font.family: "Google Sans Flex"
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            color: Qt.alpha(Theme.text, 0.88)
                            elide: Text.ElideRight
                            renderType: Text.QtRendering
                            font.hintingPreference: Font.PreferNoHinting
                        }
                    }
                }
            }

            layer.enabled: width > 1 && height > 1
            layer.smooth: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: cardFrame.width
                    height: cardFrame.height
                    radius: root.imageRadius
                }
            }
        }

        // Subtle accent ring on hover
        Rectangle {
            anchors.fill: parent
            radius: root.imageRadius
            color: "transparent"
            border.width: 1.5
            border.color: Qt.alpha(Theme.accent, 0.78)
            opacity: imgMa.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        id: imgMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: {
            if (root.lazyTagFetch && root.imageData?.id && !root.imageData?.tags)
                tagFetchTimer.restart()
        }
        onExited: tagFetchTimer.stop()
        onClicked: Wallhaven.activePreview = root.imageData
    }
}
