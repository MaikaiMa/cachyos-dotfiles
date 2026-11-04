pragma ComponentBehavior: Bound

import QtQuick
import qs
import qs.services
import qs.components

// One notification in the Settings list: app icon, summary, one line of body
// and a dismiss button, 48 px. The row is a button: click, Enter or Space
// run its verb (the default action, else the app's window forward), middle
// click dismisses. Under the pointer, with focus or while expanded the icon
// turns into a chevron button; that, and only that, expands the row: the app
// line with the arrival time slides in over the summary, the body wraps, then
// the image, the reply field and the action pills, the last two only while
// the sender's notification is alive. One Tab stop per row, the keys do the
// rest: Right expands and then enters the pills, Left collapses or steps
// back, Delete dismisses, Up, Down, Home and End move between rows from
// anywhere inside, Tab walks the reply field and the pills while open. A
// FocusScope, so focus inside keeps the chevron shown. Leaving collapses it,
// then it reports gone.
FocusScope {
    id: row

    // Named like the roles of the panel's model, which fills them in.
    required property string notificationId
    required property string appName
    required property string summary
    required property string body
    required property real timestamp
    property bool leaving: false
    property bool expanded: false

    // The list: focusNeighbour(id, delta), focusEdge(toEnd), dismissFromKey(id),
    // ensureVisible(id), leaveBackward() and the leftForward signal. Tab and
    // Shift+Tab go through it in model order, the ends included, because
    // Qt's own chain only knows the delegates that exist, in the order they
    // were made: the last control of the row points its KeyNavigation.tab at
    // exitProxy, the surface its backtab at backProxy, and focus landing on
    // a proxy is handed on at once.
    required property var navigator

    signal dismissClicked
    signal openRequested
    signal toggleRequested
    signal actionInvoked(string identifier)
    signal replySent(string text)
    signal gone

    readonly property var notification: Notifications.liveIds.includes(notificationId) ? Notifications.liveObject(notificationId) : null
    readonly property string iconSource: Notifications.iconFor(notificationId)
    // The icon may already be the image, then it is not shown twice.
    readonly property string fullImage: {
        const source = Notifications.imageFor(notificationId);
        return source === iconSource ? "" : source;
    }
    readonly property var actions: expanded ? Notifications.actionsFor(notification) : []
    readonly property bool replyShown: expanded && !!notification && notification.hasInlineReply
    readonly property bool imageShown: expanded && fullImage !== "" && fullImageItem.status === Image.Ready
    readonly property bool chevronShown: (expanded || pointer.hovered || activeFocus) && !leaving

    // The settled heights: the app line at its full height, the body as wrapped.
    readonly property real textBlockHeight: Theme.notificationRowPadding + (expanded ? Theme.notificationAppLineHeight : 0) + summaryLine.height + bodyLine.height
    readonly property real expandedHeight: {
        let height = textBlockHeight;
        if (imageShown)
            height += Theme.notificationRowPadding + Theme.notificationImageMaxSize;
        if (replyShown)
            height += Theme.notificationRowPadding + Theme.fieldHeight;
        if (actions.length > 0)
            height += Theme.notificationRowPadding + Theme.notificationActionHeight;
        return Math.max(Theme.notificationRowHeight, Math.ceil(height + Theme.notificationRowPadding));
    }
    // What the row settles at, for the panel's height while this one is open.
    readonly property real expansionExtra: expanded && !leaving ? expandedHeight - Theme.notificationRowHeight : 0

    implicitHeight: leaving ? 0 : expanded ? expandedHeight : Theme.notificationRowHeight
    height: implicitHeight
    opacity: leaving ? 0 : 1
    clip: true

    // Leaving keeps its quick collapse; expanding uses the island's grow and shrink.
    Behavior on implicitHeight {
        MorphAnimation {
            shrinking: !row.expanded
            durationOverride: row.leaving ? Motion.crossfadeDuration : -1
            easing.type: row.leaving ? Motion.crossfadeEasing : Easing.BezierSpline
        }
    }

    Behavior on opacity {
        Crossfade {}
    }

    function takeFocus() {
        surface.forceActiveFocus();
    }

    function focusPill(index: int) {
        const pill = pillRepeater.itemAt(index);
        if (pill)
            pill.forceActiveFocus();
    }

    // Tab or Shift+Tab out of the row: the next or previous row, else out of the list.
    function tabOn(delta: int) {
        if (navigator.focusNeighbour(notificationId, delta))
            return;
        if (delta > 0)
            navigator.leftForward();
        else
            navigator.leaveBackward();
    }

    // The last control of an open row is the reply's Send without pills, else the last pill.
    readonly property bool surfaceIsLast: !(expanded && (replyShown || actions.length > 0))

    Item {
        id: exitProxy

        onActiveFocusChanged: {
            if (activeFocus)
                row.tabOn(1);
        }
    }

    Item {
        id: backProxy

        onActiveFocusChanged: {
            if (activeFocus)
                row.tabOn(-1);
        }
    }

    // From the row, its pills or the reply field: to another row.
    Keys.onPressed: event => {
        if (event.modifiers !== Qt.NoModifier)
            return;
        switch (event.key) {
        case Qt.Key_Up:
            navigator.focusNeighbour(notificationId, -1);
            break;
        case Qt.Key_Down:
            navigator.focusNeighbour(notificationId, 1);
            break;
        case Qt.Key_Home:
            navigator.focusEdge(false);
            break;
        case Qt.Key_End:
            navigator.focusEdge(true);
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    // Focus arriving any way, Qt's chain included, shows the row.
    onActiveFocusChanged: {
        if (activeFocus)
            navigator.ensureVisible(notificationId);
    }

    onHeightChanged: {
        if (leaving && height === 0)
            gone();
    }
    onExpandedChanged: {
        if (!expanded)
            reply.clear();
    }

    // The whole row, its children included.
    HoverHandler {
        id: pointer

        enabled: !row.leaving
    }

    Rectangle {
        width: parent.width
        height: Math.max(Theme.notificationRowHeight, row.height)
        radius: Theme.notificationRowRadius
        color: pointer.hovered ? Colors.hovered(Colors.surfaceContainerHigh, false) : Colors.surfaceContainerHigh

        Behavior on color {
            ColorCrossfade {}
        }

        // Under the chevron, the dismiss button, the pills and the reply, which take their own clicks.
        Pressable {
            id: surface

            anchors.fill: parent
            enabled: !row.leaving
            middleEnabled: true
            accessibleName: Notifications.oneLine(row.summary)
            KeyNavigation.tab: row.surfaceIsLast ? exitProxy : null
            KeyNavigation.backtab: backProxy
            onActivated: row.openRequested()
            onMiddleActivated: row.dismissClicked()

            // Right opens the row, then enters its pills; Left closes it.
            Keys.onPressed: event => {
                if (event.modifiers !== Qt.NoModifier)
                    return;
                if (event.key === Qt.Key_Right) {
                    if (!row.expanded)
                        row.toggleRequested();
                    else if (row.actions.length > 0)
                        row.focusPill(0);
                } else if (event.key === Qt.Key_Left) {
                    if (row.expanded)
                        row.toggleRequested();
                } else if (event.key === Qt.Key_Delete) {
                    row.navigator.dismissFromKey(row.notificationId);
                } else {
                    return;
                }
                event.accepted = true;
            }

            // Inside the edge: the row clips, so a ring outside it would only show at the corners.
            FocusRing {
                inset: -1
                radius: Theme.notificationRowRadius - 1
                visible: surface.activeFocus
            }
        }

        // The app icon, and the chevron that takes its place.
        Item {
            id: slot

            x: Theme.notificationBadgeInset
            y: (Theme.notificationRowHeight - height) / 2
            width: Theme.notificationBadge
            height: Theme.notificationBadge

            AppIconDisc {
                anchors.fill: parent
                size: Theme.notificationBadge
                radius: Theme.notificationBadgeRadius
                source: row.iconSource
                opacity: row.chevronShown ? 0 : 1

                Behavior on opacity {
                    Crossfade {}
                }
            }

            IconButton {
                id: chevron

                anchors.fill: parent
                size: Theme.notificationBadge
                radius: Theme.notificationBadgeRadius
                iconName: row.expanded ? "expand_less" : "expand_more"
                iconSize: Theme.iconSize
                iconColor: chevron.hovered ? Colors.foreground : Colors.foregroundVariant
                opacity: row.chevronShown ? 1 : 0
                enabled: !row.leaving
                focusable: false
                accessibleName: row.expanded ? "Collapse" : "Expand"
                onActivated: row.toggleRequested()

                Behavior on opacity {
                    Crossfade {}
                }
            }
        }

        Column {
            id: textColumn

            anchors.left: slot.right
            anchors.leftMargin: Theme.notificationTextGap
            anchors.right: dismiss.left
            anchors.rightMargin: Theme.notificationColumnGap
            y: Theme.notificationRowPadding

            // Slides in over the summary on expand: the app, a dot, the arrival time.
            Label {
                id: appLine

                width: parent.width
                height: row.expanded ? Theme.notificationAppLineHeight : 0
                clip: true
                maximumLineCount: 1
                text: row.appName + " · " + Notifications.stampFor(row.timestamp)
                secondary: true
                font.weight: Font.Normal
                lineHeightPx: Theme.notificationAppLineHeight
                opacity: row.expanded ? 1 : 0

                Behavior on height {
                    MorphAnimation {
                        shrinking: !row.expanded
                    }
                }

                Behavior on opacity {
                    Crossfade {}
                }
            }

            Label {
                id: summaryLine

                width: parent.width
                maximumLineCount: 1
                text: Notifications.oneLine(row.summary)
                lineHeightPx: Theme.notificationSummaryLineHeight
            }

            Label {
                id: bodyLine

                width: parent.width
                text: row.expanded ? Notifications.plainText(row.body).trim() : Notifications.oneLine(row.body)
                color: Colors.foregroundVariant
                font.pixelSize: Theme.notificationBodyFontSize
                font.weight: Font.Normal
                lineHeightPx: Theme.notificationBodyLineHeight
                wrapMode: row.expanded ? Text.Wrap : Text.NoWrap
                maximumLineCount: row.expanded ? Theme.notificationBodyMaxLines : 1
            }
        }

        IconButton {
            id: dismiss

            anchors.right: parent.right
            anchors.rightMargin: Theme.notificationColumnGap
            y: (Theme.notificationRowHeight - height) / 2
            size: Theme.notificationDismissSize
            iconName: "close"
            iconSize: Theme.smallIconSize
            iconColor: dismiss.hovered ? Colors.foreground : Colors.foregroundVariant
            enabled: !row.leaving
            focusable: false
            accessibleName: "Dismiss"
            onActivated: row.dismissClicked()
        }

        // Below the text, each notificationRowPadding under the last: the image, the reply, the pills.
        Image {
            id: fullImageItem

            x: textColumn.x
            y: row.textBlockHeight + Theme.notificationRowPadding
            width: textColumn.width
            height: Theme.notificationImageMaxSize
            sourceSize.height: Theme.notificationImageMaxSize * 2
            source: row.expanded ? row.fullImage : ""
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            verticalAlignment: Image.AlignTop
            asynchronous: true
            visible: row.imageShown
        }

        InlineField {
            id: reply

            x: textColumn.x
            y: fullImageItem.y + (row.imageShown ? Theme.notificationImageMaxSize + Theme.notificationRowPadding : 0)
            width: textColumn.width
            height: Theme.fieldHeight
            visible: row.replyShown
            focusable: row.replyShown
            placeholder: row.notification && row.notification.inlineReplyPlaceholder ? row.notification.inlineReplyPlaceholder : "Reply"
            tabTarget: row.actions.length > 0 ? null : exitProxy
            accessibleName: "Reply to " + row.appName
            buttonText: "Send"
            buttonWidth: Theme.notificationReplyWidth
            button.tone: "accent"
            button.fontSize: Theme.notificationActionFontSize
            onSubmitted: text => row.replySent(text)
        }

        // The default action first; the right end stays free for a later snooze control.
        Row {
            id: actionRow

            x: textColumn.x
            y: reply.y + (row.replyShown ? Theme.fieldHeight + Theme.notificationRowPadding : 0)
            spacing: Theme.notificationActionGap
            visible: row.actions.length > 0

            Repeater {
                id: pillRepeater

                model: row.actions

                PillButton {
                    id: pill

                    required property var modelData
                    required property int index

                    text: modelData.text
                    tone: modelData.tone
                    fontSize: Theme.notificationActionFontSize
                    horizontalPadding: Theme.notificationActionPadding
                    maxWidth: Theme.notificationActionMaxWidth
                    baseColor: Colors.surfaceContainer
                    enabled: !row.leaving
                    // Tab from the last pill: the next row, in model order.
                    KeyNavigation.tab: pill.index === row.actions.length - 1 ? exitProxy : null
                    onActivated: row.actionInvoked(modelData.id)

                    // Along the pills; Left from the first goes back to the row.
                    Keys.onLeftPressed: event => {
                        event.accepted = true;
                        if (pill.index === 0)
                            row.takeFocus();
                        else
                            row.focusPill(pill.index - 1);
                    }
                    Keys.onRightPressed: event => {
                        event.accepted = true;
                        row.focusPill(pill.index + 1);
                    }
                }
            }
        }
    }
}
