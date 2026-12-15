import QtQuick
import QtTest
import "../../modules/wallhaven/navigation"

Item {
    id: container
    width: 300
    height: 100

    PageNumberField {
        id: field
        page: 8
        lastPage: 33
        foreground: "white"
        accent: "lightblue"
        onAccent: "black"
        errorColor: "salmon"
        onFinished: container.forceActiveFocus()
    }

    SignalSpy {
        id: requests
        target: field
        signalName: "requested"
    }

    TestCase {
        name: "WallhavenPageInput"
        when: windowShown

        function init() {
            container.forceActiveFocus()
            field.page = 8
            field.lastPage = 33
            field.enabled = true
            field.resetNumber()
            requests.clear()
        }

        function focusEditor() {
            field.forceActiveFocus()
            tryCompare(field, "activeFocus", true)
            tryCompare(field, "selectedText", "8")
        }

        function test_initialLayout() {
            compare(field.height, 32)
            verify(field.width >= 46)
            compare(field.text, "8")
            verify(field.validPage)
        }

        function test_replaceWithKeyboard() {
            focusEditor()
            keyClick(Qt.Key_1)
            keyClick(Qt.Key_2)
            compare(field.text, "12")
            keyClick(Qt.Key_Return)
            compare(requests.count, 1)
            compare(requests.signalArguments[0][0], 12)
            compare(field.text, "8")
            verify(!field.activeFocus)
        }

        function test_keypadEnter() {
            focusEditor()
            keyClick(Qt.Key_9)
            keyClick(Qt.Key_Enter)
            compare(requests.count, 1)
            compare(requests.signalArguments[0][0], 9)
        }

        function test_cancel() {
            focusEditor()
            keyClick(Qt.Key_3)
            keyClick(Qt.Key_Escape)
            compare(field.text, "8")
            verify(!field.activeFocus)
            compare(requests.count, 0)
        }

        function test_focusLoss() {
            focusEditor()
            keyClick(Qt.Key_2)
            container.forceActiveFocus()
            compare(field.text, "8")
            compare(requests.count, 0)
        }

        function test_nonNumericKey() {
            focusEditor()
            keyClick(Qt.Key_A)
            compare(field.text, "8")
            compare(requests.count, 0)
        }

        function test_invalid_data() {
            return [
                {tag: "empty", input: ""},
                {tag: "zero", input: "0"},
                {tag: "past end", input: "34"},
                {tag: "signed", input: "-2"},
                {tag: "fraction", input: "2.1"},
                {tag: "exponential", input: "1e1"}
            ]
        }

        function test_invalid(data) {
            focusEditor()
            field.text = data.input
            verify(!field.validPage)
            keyClick(Qt.Key_Return)
            compare(requests.count, 0)
            verify(field.activeFocus)
        }

        function test_correctInvalidEntry() {
            focusEditor()
            keyClick(Qt.Key_0)
            keyClick(Qt.Key_Return)
            compare(requests.count, 0)
            keyClick(Qt.Key_5)
            keyClick(Qt.Key_Return)
            compare(requests.count, 1)
            compare(requests.signalArguments[0][0], 5)
        }

        function test_recycledPage() {
            field.text = "19"
            field.page = 9
            compare(field.text, "9")
            compare(requests.count, 0)
        }

        function test_unknownPageCount() {
            field.lastPage = 0
            field.text = "123"
            verify(field.validPage)
            field.submit()
            compare(requests.signalArguments[0][0], 123)
        }

        function test_metadataArrives() {
            field.lastPage = 0
            field.text = "45"
            verify(field.validPage)
            field.lastPage = 33
            verify(!field.validPage)
            field.submit()
            compare(requests.count, 0)
        }
    }
}
