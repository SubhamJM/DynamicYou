import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import qs
import qs.services
import "../matusnip" as Matus

Rectangle {
    id: root
    property var responseData
    property var tagInputField

    property var onNextPageRequested
    property var onClearRequested

    property string previewDownloadPath
    property string downloadPath
    property string nsfwPath

    readonly property bool isWallhaven: root.responseData != null && root.responseData.provider === "wallhaven"

    property real imageSpacing: 6
    property real responsePadding: 6
    property bool cleanLayout: false
    property bool showPagingButtons: true
    property bool showTagsOnHover: true

    anchors.left: parent?.left
    anchors.right: parent?.right
    implicitHeight: columnLayout.implicitHeight + (cleanLayout ? 0 : root.responsePadding * 2)

    radius: cleanLayout ? 0 : 18
    color: cleanLayout ? "transparent" : Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)

    ColumnLayout {
        id: columnLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: cleanLayout ? 0 : responsePadding
        spacing: root.imageSpacing

        Text {
            id: messageText
            Layout.fillWidth: true
            visible: (root.responseData?.message?.length ?? 0) > 0 && (!cleanLayout || (root.responseData?.images?.length ?? 0) === 0)
            font.family: "Google Sans Flex"
            font.pixelSize: 13
            color: Theme.text
            text: root.responseData?.message ?? ""
            wrapMode: Text.WordWrap
            Layout.margins: 10
            textFormat: Text.MarkdownText
            renderType: Text.QtRendering
            onLinkActivated: (link) => Qt.openUrlExternally(link)
        }

        Item {
            id: gallery
            Layout.fillWidth: true
            readonly property var images: root.responseData?.images ?? []
            readonly property bool featured: images.length >= 3 && Number(root.responseData?.page ?? 1) === 1
            readonly property int gap: root.imageSpacing
            readonly property int cellWidth: Math.floor((width - gap * 2) / 3)
            readonly property int cellHeight: Math.round(cellWidth * 9 / 16)
            readonly property int rows: Math.ceil(images.length / 3) + (featured ? 1 : 0)
            implicitHeight: Math.max(0, rows * (cellHeight + gap) - gap)

            Repeater {
                model: gallery.images
                delegate: BooruImage {
                    required property var modelData
                    required property int index
                    readonly property bool lead: gallery.featured && index === 0
                    readonly property bool side: gallery.featured && (index === 1 || index === 2)
                    readonly property int col: side ? 2 : index % 3
                    readonly property int row: side ? index - 1 : Math.floor(index / 3) + (gallery.featured && !lead ? 1 : 0)
                    x: col * (gallery.cellWidth + gallery.gap)
                    y: row * (gallery.cellHeight + gallery.gap)
                    width: lead ? gallery.cellWidth * 2 + gallery.gap : col === 2 ? gallery.width - x : gallery.cellWidth
                    height: lead ? gallery.cellHeight * 2 + gallery.gap : gallery.cellHeight
                    imageData: modelData
                    fallbackTags: root.responseData?.tags ?? []
                    aspectCrop: true
                    lazyTagFetch: root.isWallhaven && root.showTagsOnHover
                    imageRadius: 12
                    enableTooltip: root.showTagsOnHover
                    previewDownloadPath: root.previewDownloadPath
                    downloadPath: root.downloadPath
                    nsfwPath: root.nsfwPath
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 5
            spacing: 8
            visible: root.showPagingButtons && Number(root.responseData?.page ?? 0) > 0

            Text {
                text: "Page " + (root.responseData?.page ?? "")
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                text: "·  " + gallery.images.length + (gallery.images.length === 1 ? " wallpaper" : " wallpapers")
                color: Theme.subtext
                font.family: "Google Sans Flex"
                font.pixelSize: 12
            }
            GalleryButton {
                text: "Clear results"
                quiet: true
                onClicked: {
                    if (root.tagInputField) root.tagInputField.clear()
                    if (root.onClearRequested) root.onClearRequested(root.responseData)
                    else Wallhaven.clearResponses()
                }
            }
            GalleryButton {
                text: "Next page"
                iconName: "arrow_forward"
                trailing: true
                primary: true
                enabled: !cooldown.running && Wallhaven.runningRequests === 0
                Timer { id: cooldown; interval: 500 }
                onClicked: {
                    cooldown.restart()
                    if (root.onNextPageRequested) root.onNextPageRequested(root.responseData)
                    if (root.tagInputField) {
                        root.tagInputField.text = `${root.responseData.tags.join(" ")} ${parseInt(root.responseData.page) + 1}`
                        root.tagInputField.accept()
                    }
                }
            }
        }
    }
}
