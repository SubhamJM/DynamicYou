import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import qs
import qs.services
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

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

    readonly property real availableWidth: width
    property real rowTooShortThreshold: 190
    property real rowMaxHeight: 350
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

        Repeater {
            model: ScriptModel {
                values: {
                    let i = 0;
                    let rows = [];
                    const responseList = root.responseData?.images ?? [];
                    const minRowHeight = rowTooShortThreshold;
                    const paddingOffset = root.cleanLayout ? 0 : (responsePadding * 2);
                    const availableImageWidth = availableWidth - paddingOffset;

                    while (i < responseList.length) {
                        let row = { height: 0, images: [] };
                        let j = i;
                        let combinedAspect = 0;
                        let rowHeight = 0;

                        while (j < responseList.length) {
                            combinedAspect += responseList[j].aspect_ratio;
                            let imagesInRow = j - i + 1;
                            let totalSpacing = root.imageSpacing * (imagesInRow - 1);
                            let rowAvailableWidth = availableImageWidth - totalSpacing;
                            rowHeight = rowAvailableWidth / combinedAspect;
                            if (rowHeight < minRowHeight) {
                                combinedAspect -= responseList[j].aspect_ratio;
                                imagesInRow -= 1;
                                totalSpacing = root.imageSpacing * (imagesInRow - 1);
                                rowAvailableWidth = availableImageWidth - totalSpacing;
                                rowHeight = rowAvailableWidth / combinedAspect;
                                break;
                            }
                            j++;
                        }

                        if (j === i) {
                            row.images.push(responseList[i]);
                            row.height = Math.min(rowMaxHeight, availableImageWidth / responseList[i].aspect_ratio);
                            rows.push(row);
                            i++;
                        } else {
                            for (let k = i; k < j; k++) row.images.push(responseList[k]);
                            let imagesInRow = j - i;
                            let totalSpacing = root.imageSpacing * (imagesInRow - 1);
                            let rowAvailableWidth = availableImageWidth - totalSpacing;
                            row.height = Math.min(rowMaxHeight, rowAvailableWidth / combinedAspect);
                            rows.push(row);
                            i = j;
                        }
                    }
                    return rows;
                }
            }
            delegate: RowLayout {
                id: imageRow
                required property var modelData
                property var rowHeight: modelData.height
                spacing: root.imageSpacing
                Layout.alignment: Qt.AlignHCenter

                Repeater {
                    model: modelData.images
                    delegate: BooruImage {
                        required property var modelData
                        imageData: modelData
                        fallbackTags: root.responseData?.tags ?? []
                        aspectCrop: root.cleanLayout || root.responseData?.provider === "wallhaven"
                        lazyTagFetch: root.responseData?.provider === "wallhaven"
                        rowHeight: imageRow.rowHeight
                        imageRadius: 14
                        showBackground: !root.cleanLayout
                        enableTooltip: root.showTagsOnHover
                        previewDownloadPath: root.previewDownloadPath
                        downloadPath: root.downloadPath
                        nsfwPath: root.nsfwPath
                    }
                }
            }
        }

        // Expressive Pill Paging Controls
        RowLayout {
            id: pagingButtonsRow
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            Layout.topMargin: 10
            Layout.bottomMargin: 14
            spacing: 8
            visible: root.showPagingButtons && (root.responseData?.page ?? "") != "" && (root.responseData?.page ?? 0) > 0

            Item { Layout.fillWidth: true }

            MatusCtrl.MatusExpressiveButton {
                id: clearButton
                property bool clickHandled: false
                Layout.preferredHeight: 40
                buttonHeight: 40
                squareRadius: 16
                pressedRadius: 12
                horizontalPadding: 18
                fontSize: 12
                fontWeightAxis: 450
                iconSize: 15
                iconName: "clear_all"
                text: "Clear"
                accentColor: Theme.accent
                onAccentColor: Theme.onAccent
                onClicked: {
                    if (clickHandled) return;
                    clickHandled = true;
                    clearClickResetTimer.restart();
                    if (root.tagInputField) root.tagInputField.text = "";
                    if (root.onClearRequested) {
                        root.onClearRequested(root.responseData);
                    } else if (root.responseData.provider === "wallhaven") {
                        Wallhaven.clearResponses();
                    }
                }
                Timer {
                    id: clearClickResetTimer
                    interval: 500
                    onTriggered: clearButton.clickHandled = false
                }
            }

            MatusCtrl.MatusExpressiveButton {
                id: nextButton
                property bool clickHandled: false
                Layout.preferredHeight: 40
                buttonHeight: 40
                squareRadius: 16
                pressedRadius: 12
                horizontalPadding: 18
                fontSize: 12
                fontWeightAxis: 470
                iconSize: 16
                iconName: "arrow_forward"
                text: "Next page"
                active: true
                accentColor: Theme.accent
                onAccentColor: Theme.onAccent
                onClicked: {
                    if (clickHandled) return;
                    clickHandled = true;
                    clickResetTimer.restart();
                    if (root.onNextPageRequested) {
                        root.onNextPageRequested(root.responseData);
                    }
                    if (root.tagInputField) {
                        root.tagInputField.text = `${root.responseData.tags.join(" ")} ${parseInt(root.responseData.page) + 1}`;
                        root.tagInputField.accept();
                    }
                }
                Timer {
                    id: clickResetTimer
                    interval: 500
                    onTriggered: nextButton.clickHandled = false
                }
            }
        }
    }
}
