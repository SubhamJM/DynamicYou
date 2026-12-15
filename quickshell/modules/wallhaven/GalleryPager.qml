import QtQuick
import "./navigation"
import QtQuick.Layouts
import qs

RowLayout {
    id: pager

    required property var response
    required property bool busy
    readonly property int page: Number(response?.page ?? 0)
    readonly property int last: Number(response?.lastPage ?? 0)
    readonly property int count: response?.images?.length ?? 0
    readonly property bool atEnd: last > 0 && page >= last

    signal requested(int number)
    signal cleared()

    spacing: 8

    Text {
        text: "Page"
        color: Theme.subtext
        font.family: "Google Sans Flex"
        font.pixelSize: 13
    }

    PageNumberField {
        id: numberField
        page: pager.page
        lastPage: pager.last
        foreground: Theme.text
        accent: Theme.accent
        onAccent: Theme.onAccent
        errorColor: Theme.colors.error ?? Theme.accent
        enabled: !pager.busy
        onFinished: pager.forceActiveFocus()
        onRequested: number => pager.requested(number)
        WToolTip {
            visible: (numberField.hovered && !numberField.activeFocus)
                || (numberField.activeFocus && !numberField.validPage)
            text: numberField.validPage ? "Enter a page number and press Return"
                : numberField.Accessible.description
        }
    }

    Text {
        visible: pager.last > 0
        text: "of " + pager.last
        color: Theme.subtext
        font.family: "Google Sans Flex"
        font.pixelSize: 13
    }

    Rectangle {
        Layout.leftMargin: 5
        Layout.rightMargin: 5
        implicitWidth: 1
        implicitHeight: 14
        color: Qt.alpha(Theme.text, 0.15)
    }

    Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        elide: Text.ElideRight
        text: pager.count + (pager.count === 1 ? " wallpaper" : " wallpapers")
        color: Theme.subtext
        font.family: "Google Sans Flex"
        font.pixelSize: 12
    }

    GalleryButton {
        text: "Clear results"
        quiet: true
        onClicked: pager.cleared()
    }

    GalleryButton {
        visible: pager.page > 1
        iconName: "arrow_back"
        tooltip: "Previous page"
        enabled: !pager.busy
        onClicked: pager.requested(pager.page - 1)
    }

    GalleryButton {
        text: pager.atEnd ? "Last page" : "Next page"
        iconName: pager.atEnd ? "" : "arrow_forward"
        trailing: true
        primary: !pager.atEnd
        enabled: !pager.busy && !pager.atEnd
        onClicked: pager.requested(pager.page + 1)
    }
}
