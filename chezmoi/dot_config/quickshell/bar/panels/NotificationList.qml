pragma ComponentBehavior: Bound

import QtQuick
import qs
import qs.services
import qs.components

// The notification history under a header with Clear all: newest first, one
// row expanded at a time. A dismissed row collapses before the service drops
// it, so the list keeps its delegates while items come and go. settledHeight
// is what the list takes once every leaving row has gone, header included,
// 0 without notifications: the owner sizes itself from it, so the island
// shrinks in one animation while a row collapses inside it.
Item {
    id: list

    // Tab from the last row: the owner focuses what follows the list.
    signal leftForward
    // Shift+Tab from what follows the list: the owner's KeyNavigation.backtab
    // points here, and focus landing on it goes to the last row in model
    // order, which Qt's chain cannot do for a row the view has not made.
    readonly property Item tail: tailProxy

    // Rows that are animating out; the service drops them once they are gone.
    property var leavingIds: []
    property bool clearing: false
    // One row at a time is expanded; expandedExtra is what it adds once settled.
    property string expandedId: ""
    property real expandedExtra: 0
    readonly property int settledCount: clearing ? 0 : Notifications.items.filter(item => !leavingIds.includes(item.id)).length
    readonly property real settledListHeight: Math.min(Theme.notificationListMaxHeight, settledCount * Theme.notificationRowHeight + Math.max(0, settledCount - 1) * Theme.notificationRowGap + (clearing ? 0 : expandedExtra))
    readonly property real settledHeight: settledCount > 0 ? Theme.notificationHeaderGap + Theme.notificationHeaderHeight + settledListHeight : 0

    // Collapses the expanded row.
    function reset() {
        expandedId = "";
    }

    function positionAtBeginning() {
        listView.positionViewAtBeginning();
    }

    function dismiss(id: string) {
        if (expandedId === id)
            expandedId = "";
        if (!leavingIds.includes(id))
            leavingIds = leavingIds.concat([id]);
    }

    // One row expands at a time, by its chevron or Right; an opened row is
    // scrolled into view once it has grown, so its pills can be seen.
    function toggleExpanded(id: string) {
        expandedId = expandedId === id ? "" : id;
        if (expandedId !== "")
            settleScroll.restart();
    }

    function rowIndex(id: string): int {
        for (let i = 0; i < rows.count; i++)
            if (rows.keyAt(i) === id)
                return i;
        return -1;
    }

    // Keyboard focus to the row at index, or the next one in direction that
    // is not on its way out (a dismissed row stays in the model until its
    // leave animation ends, and focus on it would die with it). The view
    // shows the row first, so the delegate exists. False past either end,
    // so a key can fall through to Qt's chain.
    function focusLive(index: int, direction: int): bool {
        while (index >= 0 && index < rows.count && leavingIds.includes(rows.keyAt(index)))
            index += direction;
        if (index < 0 || index >= rows.count)
            return false;
        listView.positionViewAtIndex(index, ListView.Contain);
        Qt.callLater(() => {
            const item = listView.itemAtIndex(index);
            if (item)
                item.takeFocus();
        });
        return true;
    }

    function focusRow(index: int): bool {
        return focusLive(index, 1);
    }

    // Up, Down, Tab and Shift+Tab from a row.
    function focusNeighbour(id: string, delta: int): bool {
        return focusLive(rowIndex(id) + delta, delta);
    }

    // Shift+Tab from the first row lands on Clear all.
    function leaveBackward() {
        clearButton.forceActiveFocus();
    }

    function ensureVisible(id: string) {
        const index = rowIndex(id);
        if (index >= 0)
            listView.positionViewAtIndex(index, ListView.Contain);
    }

    function focusEdge(toEnd: bool) {
        focusLive(toEnd ? rows.count - 1 : 0, toEnd ? -1 : 1);
    }

    // Delete on a focused row: the focus moves to the next live row, else the
    // previous one, else out of the list, before the row leaves.
    function dismissFromKey(id: string) {
        const index = rowIndex(id);
        dismiss(id);
        if (!focusLive(index + 1, 1) && !focusLive(index - 1, -1))
            leftForward();
    }

    // The row's verb: its default action, else the app's window forward;
    // the row leaves unless the sender marked the notification resident.
    function open(id: string) {
        const resident = Notifications.isResident(id);
        Notifications.act(id);
        if (!resident)
            dismiss(id);
    }

    function noteExtra(id: string, extra: real) {
        if (id === expandedId)
            expandedExtra = extra;
    }

    // A resident notification stays in the list after an action or a reply.
    function invokeAction(id: string, identifier: string) {
        const resident = Notifications.isResident(id);
        if (Notifications.invoke(id, identifier) && !resident)
            dismiss(id);
    }

    function sendReply(id: string, text: string) {
        const resident = Notifications.isResident(id);
        if (Notifications.reply(id, text) && !resident)
            dismiss(id);
    }

    function clearAll() {
        expandedId = "";
        clearing = true;
        clearTimer.restart();
    }

    function syncModel() {
        const items = Notifications.items;
        const ids = items.map(item => item.id);
        rows.sync(ids, id => {
            const item = items.find(candidate => candidate.id === id);
            return {
                appName: item.appName,
                summary: item.summary,
                body: item.body,
                timestamp: item.timestamp
            };
        });
        const kept = leavingIds.filter(id => ids.includes(id));
        if (kept.length !== leavingIds.length)
            leavingIds = kept;
        if (expandedId !== "" && !ids.includes(expandedId))
            expandedId = "";
    }

    height: Theme.notificationHeaderGap + Theme.notificationHeaderHeight + listView.height
    visible: rows.count > 0

    onExpandedIdChanged: {
        if (expandedId === "")
            expandedExtra = 0;
    }

    Component.onCompleted: syncModel()

    Connections {
        target: Notifications

        function onItemsChanged() {
            list.syncModel();
        }
    }

    KeyedListModel {
        id: rows

        keyRole: "notificationId"
        refresh: true
    }

    // Focus crossings into the list in model order; Qt's chain only knows the
    // delegates the view has made, in the order it made them.
    Item {
        id: tailProxy

        onActiveFocusChanged: {
            if (activeFocus)
                list.focusLive(rows.count - 1, -1);
        }
    }

    Item {
        id: headProxy

        onActiveFocusChanged: {
            if (activeFocus)
                list.focusLive(0, 1);
        }
    }

    Timer {
        id: settleScroll

        interval: Motion.growDuration + Motion.settleMargin
        onTriggered: {
            const index = list.rowIndex(list.expandedId);
            if (index >= 0)
                listView.positionViewAtIndex(index, ListView.Contain);
        }
    }

    Timer {
        id: clearTimer

        interval: Motion.crossfadeDuration + Motion.settleMargin
        onTriggered: {
            Notifications.clearAll();
            list.clearing = false;
            list.leavingIds = [];
        }
    }

    SectionHeader {
        id: header

        x: Theme.panelPadding
        y: Theme.notificationHeaderGap
        width: parent.width - 2 * Theme.panelPadding
        height: Theme.notificationHeaderHeight
        iconName: "notifications"
        text: "Notifications · " + list.settledCount
        numeric: true
        opacity: list.settledCount > 0 ? 1 : 0

        Behavior on opacity {
            Crossfade {}
        }

        PillButton {
            id: clearButton

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: clearButton.label.implicitHeight + 2 * Theme.textButtonPaddingVertical
            text: "Clear all"
            accessibleName: "Clear all notifications"
            tone: "accent"
            fontSize: Theme.secondaryFontSize
            horizontalPadding: Theme.textButtonPadding
            baseColor: "transparent"
            hoverColor: Colors.subtleFill
            enabled: !list.clearing
            // Into the list in model order, not Qt's creation order.
            KeyNavigation.tab: list.settledCount > 0 ? headProxy : null
            onActivated: list.clearAll()
        }
    }

    ListView {
        id: listView

        x: Theme.panelPadding
        y: header.y + header.height
        width: parent.width - 2 * Theme.panelPadding
        height: Math.min(Theme.notificationListMaxHeight, contentHeight)
        clip: true
        spacing: Theme.notificationRowGap
        boundsBehavior: Flickable.StopAtBounds
        model: rows

        delegate: NotificationRow {
            width: ListView.view.width
            navigator: list
            leaving: list.clearing || list.leavingIds.includes(notificationId)
            expanded: list.expandedId === notificationId
            onOpenRequested: list.open(notificationId)
            onToggleRequested: list.toggleExpanded(notificationId)
            onExpansionExtraChanged: list.noteExtra(notificationId, expansionExtra)
            onActionInvoked: identifier => list.invokeAction(notificationId, identifier)
            onReplySent: text => list.sendReply(notificationId, text)
            onDismissClicked: list.dismiss(notificationId)
            // Clear all hands the whole list to the service at once.
            onGone: {
                if (!list.clearing)
                    Notifications.dismiss(notificationId);
            }
        }
    }

    ScrollHint {
        view: listView
    }
}
