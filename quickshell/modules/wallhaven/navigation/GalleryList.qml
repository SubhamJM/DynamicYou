import QtQuick

// One delegate per response. The first page has a taller featured row,
// so a page number cannot be converted directly to a contentY coordinate.
ListView {
    id: view

    property var pages: []
    property bool busy: false
    property int generation: 0
    property var bookmark: null
    property var destination: null
    property int requestedPage: 0
    property bool ready: false
    readonly property bool restoring: destination !== null
    readonly property int currentPage: Number(bookmark?.response?.page ?? 1)

    signal fetchPage(var tags, int page)

    clip: true
    spacing: 12
    boundsBehavior: Flickable.StopAtBounds
    model: pages
    currentIndex: -1

    function sameTags(left, right) {
        if (!left || !right)
            return false
        return left.length === right.length && Array.from(left).every((tag, i) => tag === right[i])
    }

    function cachedPage(source, number) {
        for (let i = pages.length - 1; i >= 0; --i) {
            const page = pages[i]
            if (page && !page.failed && Number(page.page) === number
                    && page.provider === source.provider
                    && sameTags(page.tags, source.tags)
                    && page.images?.length > 0)
                return page
        }
        return null
    }

    function navigate(source, number) {
        if (!source || !Number.isInteger(number) || number < 1)
            return false
        if (source.lastPage > 0 && number > source.lastPage)
            return false
        if (pages.indexOf(source) < 0)
            return false

        const cached = cachedPage(source, number)
        if (cached) {
            requestedPage = 0
            return restore({ response: cached, offset: 0 })
        }

        if (busy || requestedPage > 0)
            return false

        requestedPage = number
        fetchPage(Array.from(source.tags ?? []), number)
        return true
    }

    function adjacent(delta) {
        const source = bookmark?.response ?? pages[0]
        if (!source)
            return false
        return navigate(source, Number(source.page) + delta)
    }

    function finishRequest() {
        if (!requestedPage)
            return
        const response = pages[pages.length - 1]
        const number = requestedPage
        requestedPage = 0
        if (response && Number(response.page) === number)
            restore({ response: response, offset: 0 })
    }

    function resetNavigation() {
        settle.stop()
        requestedPage = 0
        destination = null
        bookmark = null
    }

    function remember() {
        if (!ready || restoring || !count || width <= 0 || height <= 0)
            return
        const item = itemAt(1, contentY + spacing + 1)
        if (!item || !item.responseData || item.height <= 0)
            return
        if (pages.indexOf(item.responseData) < 0)
            return
        bookmark = {
            response: item.responseData,
            offset: contentY - item.y
        }
    }

    function snapshot() {
        const anchor = destination ?? bookmark
        if (!anchor || pages.indexOf(anchor.response) < 0)
            return null
        return {
            response: anchor.response,
            offset: anchor.offset,
            generation: generation
        }
    }

    function restore(anchor) {
        if (!anchor || pages.indexOf(anchor.response) < 0)
            return false
        if (anchor.generation !== undefined && anchor.generation !== generation)
            return false
        cancelFlick()
        destination = anchor
        Qt.callLater(positionPage)
        return true
    }

    function positionPage() {
        if (!restoring || !ready || width <= 0 || height <= 0 || !count)
            return
        const index = pages.indexOf(destination.response)
        if (index < 0) {
            destination = null
            return
        }
        forceLayout()
        positionViewAtIndex(index, ListView.Beginning)
        settle.restart()
    }

    // Wait for the list to replace its estimated delegate heights before
    // applying the saved offset. A second navigation supersedes the first.
    Timer {
        id: settle
        interval: 50
        onTriggered: {
            if (!view.restoring)
                return
            view.forceLayout()
            const anchor = view.destination
            const index = view.pages.indexOf(anchor.response)
            const item = index >= 0 ? view.itemAtIndex(index) : null
            if (item) {
                const offset = Number.isFinite(anchor.offset) ? anchor.offset : 0
                view.contentY = item.y + Math.min(offset, item.height - 1)
                view.returnToBounds()
            }
            view.destination = null
            view.remember()
        }
    }

    function scrollByDistance(distance) {
        if (!count)
            return
        destination = null
        requestedPage = 0
        cancelFlick()
        const end = originY + Math.max(0, contentHeight - height)
        contentY = Math.max(originY, Math.min(end, contentY + distance))
    }

    Component.onCompleted: {
        ready = true
        Qt.callLater(positionPage)
        Qt.callLater(remember)
    }

    onGenerationChanged: resetNavigation()
    onPagesChanged: {
        if (!pages.length) {
            resetNavigation()
            return
        }
        if (bookmark && pages.indexOf(bookmark.response) < 0)
            bookmark = null
        Qt.callLater(remember)
    }
    onCountChanged: if (restoring) Qt.callLater(positionPage)
    onWidthChanged: if (restoring) Qt.callLater(positionPage)
    onHeightChanged: if (restoring) Qt.callLater(positionPage)
    onContentYChanged: Qt.callLater(remember)
    onMovementStarted: {
        destination = null
        requestedPage = 0
    }
    onMovementEnded: remember()
}
