import QtQuick
import QtTest
import "../../modules/wallhaven/navigation"

Item {
    width: 780
    height: 540

    Component {
        id: gallery
        GalleryList {
            width: 768
            height: 520
            generation: 7
            delegate: Item {
                required property var modelData
                readonly property var responseData: modelData
                width: ListView.view.width
                height: Number(modelData.page) === 1 ? 1580 : 1399
            }
        }
    }

    // Match the service's QObject responses. QVariantMap delegates are copies,
    // whereas a BooruResponseData instance survives delegate recycling.
    Component {
        id: response
        QtObject {
            property string provider: "wallhaven"
            property var tags
            property var page
            property int lastPage: 33
            property var images
            property bool failed: false
        }
    }

    TestCase {
        id: suite
        name: "WallhavenNavigation"
        when: windowShown

        property var view
        property var requests

        function page(number, tags = ["night sky"]) {
            return createTemporaryObject(response, suite, {
                tags: tags,
                page: number,
                images: [{id: "sample-" + number}]
            })
        }

        function open(pages) {
            const list = createTemporaryObject(gallery, suite.parent, {pages: pages})
            verify(list !== null)
            list.fetchPage.connect((tags, number) => requests.push({tags, number}))
            tryCompare(list, "count", pages.length)
            list.forceLayout()
            return list
        }

        function init() {
            requests = []
            view = open([page(1), page(8), page(9)])
        }

        function cleanup() {
            view = null
            requests = []
        }

        function waitForPosition(list, number, offset) {
            tryCompare(list, "restoring", false)
            const item = list.itemAt(1, list.contentY + 13)
            verify(item !== null)
            compare(Number(item.responseData.page), number)
            compare(Math.round(list.contentY - item.y), offset)
        }

        function test_jumpToCachedPage() {
            verify(view.navigate(view.pages[0], 8))
            waitForPosition(view, 8, 0)
            compare(requests.length, 0)
        }

        function test_returnToFirstPage() {
            verify(view.navigate(view.pages[0], 9))
            waitForPosition(view, 9, 0)
            verify(view.navigate(view.pages[2], 1))
            waitForPosition(view, 1, 0)
            compare(requests.length, 0)
        }

        function test_prevAndNext() {
            verify(view.navigate(view.pages[0], 8))
            waitForPosition(view, 8, 0)
            verify(view.adjacent(1))
            waitForPosition(view, 9, 0)
            verify(view.adjacent(-1))
            waitForPosition(view, 8, 0)
            compare(requests.length, 0)
        }

        function test_uncachedPreviousPage() {
            verify(view.navigate(view.pages[0], 8))
            waitForPosition(view, 8, 0)
            verify(view.adjacent(-1))
            compare(requests.length, 1)
            compare(requests[0].number, 7)
        }

        function test_boundaries_data() {
            return [
                {tag: "zero", number: 0},
                {tag: "negative", number: -1},
                {tag: "fraction", number: 1.5},
                {tag: "beyond last", number: 34},
                {tag: "non-finite", number: Infinity},
                {tag: "missing", number: undefined},
                {tag: "invalid", number: NaN}
            ]
        }

        function test_boundaries(data) {
            verify(!view.navigate(view.pages[0], data.number))
            compare(requests.length, 0)
            compare(view.requestedPage, 0)
        }

        function test_knownLastPage() {
            verify(view.navigate(view.pages[0], 33))
            compare(requests[0].number, 33)
        }

        function test_unknownLastPage() {
            view.pages[0].lastPage = 0
            verify(view.navigate(view.pages[0], 50))
            compare(requests[0].number, 50)
        }

        function test_staleDelegate() {
            const old = view.pages[0]
            view.pages = [page(1)]
            verify(!view.navigate(old, 2))
            compare(requests.length, 0)
        }

        function test_multiwordTags() {
            const tags = ["Tokyo tower", "2026", "blue hour"]
            const source = page(1, tags)
            view.pages = [source]
            verify(view.navigate(source, 2))
            compare(requests[0].tags, tags)
            requests[0].tags.push("another")
            compare(source.tags.length, 3)
        }

        function test_tagBoundariesMatter() {
            const source = page(1, ["night sky"])
            view.pages = [source, page(2, ["night", "sky"])]
            verify(view.navigate(source, 2))
            compare(requests.length, 1)
        }

        function test_stringPageNumbers() {
            view.pages = [page("1"), page("2")]
            verify(view.navigate(view.pages[0], 2))
            waitForPosition(view, 2, 0)
            compare(requests.length, 0)
        }

        function test_failedPageCanRetry() {
            view.pages[1].failed = true
            verify(view.navigate(view.pages[0], 8))
            compare(view.requestedPage, 8)
        }

        function test_emptyPageCanRetry() {
            view.pages[1].images = []
            verify(view.navigate(view.pages[0], 8))
            compare(view.requestedPage, 8)
        }

        function test_newestDuplicateWins() {
            const replacement = page(8)
            view.pages = [...view.pages, replacement]
            compare(view.cachedPage(view.pages[0], 8), replacement)
        }

        function test_inFlightRequest() {
            view.busy = true
            verify(!view.navigate(view.pages[0], 2))
            compare(requests.length, 0)
        }

        function test_duplicateClicks() {
            verify(view.navigate(view.pages[0], 2))
            verify(!view.navigate(view.pages[0], 2))
            compare(requests.length, 1)
        }

        function test_appendedPage() {
            verify(view.navigate(view.pages[0], 2))
            view.pages = [...view.pages, page(2)]
            view.finishRequest()
            waitForPosition(view, 2, 0)
            compare(view.requestedPage, 0)
        }

        function test_clearDuringRequest() {
            verify(view.navigate(view.pages[0], 2))
            view.pages = []
            view.finishRequest()
            compare(view.requestedPage, 0)
            compare(view.snapshot(), null)
            verify(!view.restoring)
        }

        function test_clearDuringJump() {
            verify(view.navigate(view.pages[0], 8))
            view.pages = []
            compare(view.destination, null)
            compare(view.snapshot(), null)
        }

        function test_supersededJump() {
            verify(view.navigate(view.pages[0], 8))
            verify(view.navigate(view.pages[0], 9))
            waitForPosition(view, 9, 0)
        }

        function test_noResults() {
            view.pages = []
            verify(!view.adjacent(1))
            verify(!view.restore(null))
            view.scrollByDistance(300)
            compare(requests.length, 0)
        }

        function test_closeBeforeLayout() {
            verify(view.navigate(view.pages[0], 8))
            const anchor = view.snapshot()
            compare(anchor.response.page, 8)
            compare(anchor.offset, 0)
        }

        function test_eightLoadedPages() {
            const pages = []
            for (let i = 1; i <= 8; i++)
                pages.push(page(i))

            const first = open(pages)
            verify(first.navigate(pages[0], 8))
            waitForPosition(first, 8, 0)
            first.scrollByDistance(400)
            first.remember()
            const saved = first.snapshot()

            const second = open(pages)
            verify(second.restore(saved))
            waitForPosition(second, 8, 400)
            compare(requests.length, 0)
        }

        function test_rollingCache() {
            const pages = []
            for (let i = 1; i <= 20; i++)
                pages.push(page(i))

            const first = open(pages)
            verify(first.navigate(pages[0], 8))
            waitForPosition(first, 8, 0)
            const saved = first.snapshot()

            const shifted = pages.slice(1)
            shifted.push(page(21))
            const second = open(shifted)
            verify(second.restore(saved))
            waitForPosition(second, 8, 0)
        }

        function test_restore_data() {
            return [
                {tag: "featured", index: 0, offset: 280},
                {tag: "page eight start", index: 1, offset: 0},
                {tag: "page eight mid-row", index: 1, offset: 400},
                {tag: "page eight near footer", index: 1, offset: 832},
                {tag: "page nine", index: 2, offset: 600}
            ]
        }

        function test_restore(data) {
            const pages = view.pages
            const source = pages[data.index]
            verify(view.navigate(source, source.page))
            waitForPosition(view, source.page, 0)
            view.scrollByDistance(data.offset)
            view.remember()
            const anchor = view.snapshot()
            compare(anchor.offset, data.offset)
            const reopened = open(pages)
            verify(reopened.restore(anchor))
            waitForPosition(reopened, source.page, data.offset)
            compare(requests.length, 0)
        }

        function test_lateSizing() {
            view.width = 0
            verify(view.restore({response: view.pages[1], offset: 244}))
            view.width = 768
            waitForPosition(view, 8, 244)
        }

        function test_evictedPage() {
            const source = view.pages[0]
            view.pages = view.pages.slice(1)
            verify(!view.restore({response: source, offset: 30}))
            compare(requests.length, 0)
        }

        function test_changedSearch() {
            verify(view.navigate(view.pages[0], 8))
            const saved = view.snapshot()
            view.generation++
            verify(!view.restore(saved))
            compare(view.requestedPage, 0)
        }

        function test_invalidOffset() {
            verify(view.restore({response: view.pages[1], offset: NaN}))
            waitForPosition(view, 8, 0)
        }

        function test_scrollCancelsJump() {
            verify(view.navigate(view.pages[0], 8))
            view.scrollByDistance(30)
            verify(!view.restoring)
            compare(view.contentY, view.originY + 30)
        }
    }
}
