// Mirror Observatory: a desktop widget for mirror.safiabidi.com
// Launch/close from the app launcher ("Mirror Observatory") or run: mirror-observatory
// Left click: refresh.  Right click: archweb details.  Middle click: compact.  Esc or ✕: close.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // ---------- theme: follows Caelestia's live Material scheme ----------
    property var scheme: ({})
    function c(n, fb) { const v = scheme[n]; return v ? "#" + v : fb; }
    function a(col, alpha) { return Qt.rgba(col.r, col.g, col.b, alpha); }
    readonly property color surface: c("surfaceContainer", "#121212")
    readonly property color surfaceHi: c("surfaceContainerHighest", "#222222")
    readonly property color fg: c("onSurface", "#e5e5e5")
    readonly property color fgVar: c("onSurfaceVariant", "#ababab")
    readonly property color outline: c("outlineVariant", "#484848")
    readonly property color primary: c("primary", "#c6c6c6")
    readonly property color primaryCont: c("primaryContainer", "#474747")
    readonly property color secondary: c("secondary", "#9d9d9d")
    readonly property color tertiary: c("tertiary", "#ede6e8")
    readonly property color error: c("error", "#d98883")
    readonly property string sans: "Rubik"
    readonly property string mono: "CaskaydiaCove NF"
    readonly property string icons: "Material Symbols Rounded"

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/caelestia/scheme.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.scheme = JSON.parse(text()).colours; } catch (e) {} }
    }

    // ---------- data ----------
    readonly property string probe: Qt.resolvedUrl("scripts/probe.py").toString().replace("file://", "")
    property var full: null
    property var loc: null
    property string err: ""
    property real now: Date.now() / 1000
    property bool compact: false

    Process {
        id: fullProc
        command: ["python3", root.probe, "full"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.error) root.err = d.error; else { root.full = d; root.err = ""; }
                } catch (e) { root.err = "bad probe output"; }
            }
        }
    }
    Process {
        id: locProc
        command: ["python3", root.probe, "local"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.loc = JSON.parse(text); } catch (e) {} }
        }
    }
    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: fullProc.running = true }
    Timer { interval: 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: locProc.running = true }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = Date.now() / 1000 }

    function ago(s) {
        if (s === undefined || s === null || isNaN(s)) return "—";
        s = Math.max(0, Math.round(s));
        if (s < 60) return s + "s";
        if (s < 3600) return Math.floor(s / 60) + "m " + (s % 60).toString().padStart(2, "0") + "s";
        return Math.floor(s / 3600) + "h " + Math.floor((s % 3600) / 60).toString().padStart(2, "0") + "m";
    }
    function flag(cc) {
        return String.fromCodePoint(...cc.toUpperCase().split("").map(ch => 0x1F1E6 + ch.charCodeAt(0) - 65));
    }

    readonly property real syncAge: loc && loc.lastSyncLocal ? now - loc.lastSyncLocal : (full ? now - full.lastSync : NaN)
    readonly property real certDays: loc ? loc.certDays : NaN
    readonly property bool up: loc ? loc.up : true
    readonly property real delayShare: full ? full.parts.delay / (full.parts.delay + full.parts.duration + full.parts.jitter) : 0

    // ---------- small building blocks ----------
    component T: Text {
        color: root.fg
        font.family: root.sans
        font.pixelSize: 13
    }
    component Icon: Text {
        color: root.fgVar
        font.family: root.icons
        font.pixelSize: 18
    }
    component Tile: Rectangle {
        id: tile
        property string icon
        property string label
        property string value
        property color accent: root.primary
        property bool alert: false
        Layout.fillWidth: true
        implicitHeight: 64
        radius: 14
        color: alert ? root.a(root.error, 0.16) : root.a(root.surfaceHi, 0.9)
        border.width: alert ? 1 : 0
        border.color: root.a(root.error, 0.6)
        Behavior on color { ColorAnimation { duration: 400 } }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 2
            RowLayout {
                spacing: 4
                Icon { text: tile.icon; font.pixelSize: 15; color: tile.alert ? root.error : root.fgVar }
                T { text: tile.label; font.pixelSize: 10; color: root.fgVar; font.letterSpacing: 0.6 }
            }
            T {
                text: tile.value
                font.family: root.mono
                font.pixelSize: 17
                font.weight: Font.DemiBold
                color: tile.alert ? root.error : tile.accent
            }
        }
    }

    // ---------- the widget ----------
    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        WlrLayershell.namespace: "mirror-observatory"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        anchors { top: true; right: true }
        margins { top: 28; right: 28 }
        implicitWidth: 420
        implicitHeight: card.implicitHeight
        color: "transparent"

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: body.implicitHeight + 36
            radius: 24
            color: root.a(root.surface, 0.82)
            border.width: 1
            border.color: root.a(root.outline, 0.6)
            opacity: root.full ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: 600 } }
            Behavior on implicitHeight { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
            clip: true

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: ev => {
                    if (ev.button === Qt.RightButton && root.full) Quickshell.execDetached(["xdg-open", root.full.details]);
                    else if (ev.button === Qt.MiddleButton) root.compact = !root.compact;
                    else { fullProc.running = true; locProc.running = true; }
                }
            }

            Item { anchors.fill: parent; focus: true; Keys.onEscapePressed: Qt.quit() }

            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 14

                // header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Item {
                        implicitWidth: 14; implicitHeight: 14
                        Rectangle {
                            id: halo
                            anchors.centerIn: parent
                            width: 14; height: 14; radius: 7
                            color: root.up ? root.primary : root.error
                            SequentialAnimation on scale {
                                loops: Animation.Infinite
                                NumberAnimation { from: 1; to: 2.2; duration: 1600; easing.type: Easing.OutCubic }
                                PauseAnimation { duration: 600 }
                            }
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.5; to: 0; duration: 1600; easing.type: Easing.OutCubic }
                                PauseAnimation { duration: 600 }
                            }
                        }
                        Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: halo.color }
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        T { text: root.full ? root.full.host : "mirror.safiabidi.com"; font.pixelSize: 15; font.weight: Font.Medium }
                        T {
                            text: root.err ? "⚠ " + root.err
                                : root.full ? "archweb checked " + root.ago(root.now - root.full.lastCheck) + " ago · " + root.full.total + " https mirrors"
                                : "contacting archlinux.org…"
                            font.pixelSize: 11
                            color: root.err ? root.error : root.fgVar
                        }
                    }
                    Rectangle {
                        implicitWidth: chip.implicitWidth + 16; implicitHeight: 24; radius: 12
                        color: root.a(root.primaryCont, 0.8)
                        T { id: chip; anchors.centerIn: parent; text: (root.full ? root.flag(root.full.cc) + "  " : "") + "TIER 2"; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1; color: root.c("onPrimaryContainer", "#d0d0d0") }
                    }
                    Rectangle {
                        implicitWidth: 28; implicitHeight: 28; radius: 14
                        color: closeMa.containsMouse ? root.a(root.error, 0.25) : root.a(root.surfaceHi, 0.9)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Icon { anchors.centerIn: parent; text: "close"; font.pixelSize: 16; color: closeMa.containsMouse ? root.error : root.fgVar }
                        MouseArea { id: closeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.quit() }
                    }
                }

                // hero: rank gauge + score anatomy
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Item {
                        id: gauge
                        implicitWidth: 150; implicitHeight: 140
                        readonly property real target: root.full ? 1 - (root.full.rank - 1) / Math.max(1, root.full.total - 1) : 0
                        property real frac: target
                        Behavior on frac { NumberAnimation { duration: 1400; easing.type: Easing.OutExpo } }
                        property real shownRank: root.full ? root.full.rank : 0
                        Behavior on shownRank { NumberAnimation { duration: 1400; easing.type: Easing.OutExpo } }
                        onFracChanged: arc.requestPaint()

                        Canvas {
                            id: arc
                            anchors.fill: parent
                            antialiasing: true
                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                const cx = width / 2, cy = height / 2 + 6, r = 62, lw = 11;
                                const a0 = Math.PI * 0.75, sweep = Math.PI * 1.5;
                                ctx.lineCap = "round";
                                ctx.lineWidth = lw;
                                ctx.strokeStyle = root.a(root.surfaceHi, 1);
                                ctx.beginPath(); ctx.arc(cx, cy, r, a0, a0 + sweep); ctx.stroke();
                                // ghost: where faster syncing would put you
                                if (root.full) {
                                    const best = root.full.whatif[root.full.whatif.length - 1];
                                    const gf = 1 - (best.rank - 1) / Math.max(1, root.full.total - 1);
                                    ctx.lineWidth = 3; ctx.lineCap = "butt";
                                    ctx.setLineDash([3, 4]);
                                    ctx.strokeStyle = root.a(root.tertiary, 0.55);
                                    ctx.beginPath(); ctx.arc(cx, cy, r, a0, a0 + sweep * gf); ctx.stroke();
                                    ctx.setLineDash([]); ctx.lineWidth = lw; ctx.lineCap = "round";
                                    for (const w of root.full.whatif) {
                                        const f = 1 - (w.rank - 1) / Math.max(1, root.full.total - 1);
                                        const ang = a0 + sweep * f;
                                        ctx.fillStyle = root.tertiary;
                                        ctx.beginPath(); ctx.arc(cx + r * Math.cos(ang), cy + r * Math.sin(ang), 2.6, 0, Math.PI * 2); ctx.fill();
                                    }
                                }
                                const grad = ctx.createLinearGradient(0, height, width, 0);
                                grad.addColorStop(0, root.a(root.primary, 0.55));
                                grad.addColorStop(1, root.primary);
                                ctx.strokeStyle = grad;
                                ctx.beginPath(); ctx.arc(cx, cy, r, a0, a0 + sweep * Math.max(0.001, gauge.frac)); ctx.stroke();
                            }
                            Connections { target: root; function onSchemeChanged() { arc.requestPaint(); } function onFullChanged() { arc.requestPaint(); } }
                        }
                        ColumnLayout {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 6
                            spacing: -2
                            T {
                                Layout.alignment: Qt.AlignHCenter
                                text: "#" + Math.round(gauge.shownRank)
                                font.family: root.mono; font.pixelSize: 30; font.weight: Font.DemiBold
                            }
                            T {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.full ? "of " + root.full.total : ""
                                font.pixelSize: 11; color: root.fgVar
                            }
                        }
                        T {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            text: {
                                if (!root.full) return "";
                                const p = root.full.rank / root.full.total;
                                return p <= 0.5 ? "top " + Math.max(1, Math.round(100 * p)) + "%" : "bottom " + Math.round(100 * (1 - p) + 1) + "%";
                            }
                            font.pixelSize: 11; font.weight: Font.Medium; color: root.secondary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        T { text: "MIRROR SCORE"; font.pixelSize: 10; font.letterSpacing: 1.2; color: root.fgVar }
                        RowLayout {
                            spacing: 6
                            property real shown: root.full ? root.full.score : 0
                            Behavior on shown { NumberAnimation { duration: 1200; easing.type: Easing.OutExpo } }
                            T { text: parent.shown.toFixed(2); font.family: root.mono; font.pixelSize: 34; font.weight: Font.DemiBold }
                            T { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 6; text: "lower\nis better"; font.pixelSize: 9; color: root.fgVar; lineHeight: 0.9 }
                        }
                        // anatomy of the score
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 10
                            readonly property real tot: root.full ? root.full.parts.delay + root.full.parts.duration + root.full.parts.jitter : 1
                            Rectangle { anchors.fill: parent; radius: 5; color: root.surfaceHi }
                            Row {
                                anchors.fill: parent
                                spacing: 2
                                Rectangle { height: 10; radius: 5; color: root.error; width: root.full ? (parent.width - 4) * root.full.parts.delay / parent.parent.tot : 0; Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } } }
                                Rectangle { height: 10; radius: 5; color: root.primary; width: root.full ? (parent.width - 4) * root.full.parts.duration / parent.parent.tot : 0; Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } } }
                                Rectangle { height: 10; radius: 5; color: root.secondary; width: root.full ? (parent.width - 4) * root.full.parts.jitter / parent.parent.tot : 0; Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } } }
                            }
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 10
                            Repeater {
                                model: root.full ? [
                                    { n: "delay", v: root.full.parts.delay, col: root.error },
                                    { n: "duration", v: root.full.parts.duration, col: root.primary },
                                    { n: "jitter", v: root.full.parts.jitter, col: root.secondary }
                                ] : []
                                delegate: Row {
                                    required property var modelData
                                    spacing: 4
                                    Rectangle { width: 7; height: 7; radius: 3.5; color: parent.modelData.col; anchors.verticalCenter: parent.verticalCenter }
                                    T { text: parent.modelData.n + " " + parent.modelData.v.toFixed(2); font.pixelSize: 10; color: root.fgVar }
                                }
                            }
                        }
                    }
                }

                // insight: the actionable bit
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.full !== null
                    implicitHeight: insight.implicitHeight + 20
                    radius: 14
                    color: root.a(root.tertiary, 0.08)
                    border.width: 1
                    border.color: root.a(root.tertiary, 0.22)
                    RowLayout {
                        id: insight
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                        spacing: 10
                        Icon { text: "bolt"; color: root.tertiary; font.pixelSize: 20 }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            textFormat: Text.StyledText
                            text: {
                                if (!root.full) return "";
                                const w = root.full.whatif;
                                const pct = Math.round(root.delayShare * 100);
                                return "<b>" + pct + "%</b> of your score is sync delay ("
                                    + root.ago(root.full.delay) + "). Lag of 60m → <b>#" + w[0].rank
                                    + "</b>, 30m → <b>#" + w[1].rank + "</b>, 15m → <b>#" + w[2].rank + "</b>.";
                            }
                        }
                    }
                }

                // vitals
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Tile {
                        icon: "sync"; label: "LAST SYNC"
                        value: root.ago(root.syncAge)
                        alert: root.syncAge > 3 * 3600
                    }
                    Tile {
                        icon: "lock"; label: "TLS"
                        value: isNaN(root.certDays) ? "—" : root.certDays < 0 ? "FAIL" : Math.floor(root.certDays) + "d"
                        alert: !isNaN(root.certDays) && root.certDays < 14
                    }
                    Tile {
                        icon: "speed"; label: "RTT"
                        value: root.loc && root.loc.latencyMs ? root.loc.latencyMs + "ms" : root.up ? "—" : "DOWN"
                        alert: !root.up
                    }
                    Tile {
                        icon: "done_all"; label: "SYNCED"
                        value: root.full ? Math.round(root.full.completion * 100) + "%" : "—"
                        alert: root.full !== null && root.full.completion < 1
                    }
                }

                // delay history (one point per archweb check, persisted)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !root.compact
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        T { text: "SYNC DELAY HISTORY"; font.pixelSize: 10; font.letterSpacing: 1.2; color: root.fgVar; Layout.fillWidth: true }
                        T {
                            text: root.full ? root.full.history.length + " checks" : ""
                            font.pixelSize: 10; color: root.fgVar
                        }
                    }
                    Canvas {
                        id: spark
                        Layout.fillWidth: true
                        implicitHeight: 54
                        antialiasing: true
                        Connections { target: root; function onFullChanged() { spark.requestPaint(); } function onSchemeChanged() { spark.requestPaint(); } }
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const h = root.full ? root.full.history : [];
                            ctx.font = "11px Rubik";
                            if (h.length < 2) {
                                ctx.fillStyle = root.a(root.fgVar, 0.7);
                                ctx.fillText("collecting… a point lands every ~15 min", 2, height / 2 + 4);
                                return;
                            }
                            const max = Math.max(3600, ...h.map(p => p.delay)) * 1.1;
                            const t0 = h[0].t, t1 = h[h.length - 1].t;
                            const X = t => (t1 === t0 ? 0 : (t - t0) / (t1 - t0)) * (width - 4) + 2;
                            const Y = d => height - 4 - (d / max) * (height - 8);
                            // 1h reference line
                            ctx.strokeStyle = root.a(root.tertiary, 0.35);
                            ctx.setLineDash([3, 3]); ctx.lineWidth = 1;
                            ctx.beginPath(); ctx.moveTo(0, Y(3600)); ctx.lineTo(width, Y(3600)); ctx.stroke();
                            ctx.setLineDash([]);
                            ctx.fillStyle = root.a(root.tertiary, 0.6);
                            ctx.fillText("1h", width - 16, Y(3600) - 3);
                            // area + line
                            const g = ctx.createLinearGradient(0, 0, 0, height);
                            g.addColorStop(0, root.a(root.primary, 0.35));
                            g.addColorStop(1, root.a(root.primary, 0));
                            ctx.beginPath(); ctx.moveTo(X(h[0].t), height);
                            for (const p of h) ctx.lineTo(X(p.t), Y(p.delay));
                            ctx.lineTo(X(t1), height); ctx.closePath();
                            ctx.fillStyle = g; ctx.fill();
                            ctx.beginPath();
                            h.forEach((p, i) => i ? ctx.lineTo(X(p.t), Y(p.delay)) : ctx.moveTo(X(p.t), Y(p.delay)));
                            ctx.strokeStyle = root.primary; ctx.lineWidth = 1.8; ctx.stroke();
                            const last = h[h.length - 1];
                            ctx.fillStyle = root.primary;
                            ctx.beginPath(); ctx.arc(X(last.t), Y(last.delay), 3, 0, Math.PI * 2); ctx.fill();
                        }
                    }
                }

                // continental leaderboard
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !root.compact && root.full !== null
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        T { text: "AFRICA · HTTPS"; font.pixelSize: 10; font.letterSpacing: 1.2; color: root.fgVar; Layout.fillWidth: true }
                        T { text: root.full ? "you: #" + root.full.africaRank + " of " + root.full.africa.length : ""; font.pixelSize: 10; color: root.fgVar }
                    }
                    Repeater {
                        model: root.full ? root.full.africa : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property real maxScore: root.full ? Math.max(...root.full.africa.map(m => m.score)) : 1
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: 8
                            color: modelData.me ? root.a(root.primaryCont, 0.75) : "transparent"
                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                radius: 8
                                width: parent.width * row.modelData.score / row.maxScore
                                color: row.modelData.me ? "transparent" : root.a(root.surfaceHi, 0.8)
                            }
                            RowLayout {
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                spacing: 8
                                T { text: (row.index + 1); font.family: root.mono; font.pixelSize: 11; color: root.fgVar; Layout.preferredWidth: 14 }
                                T { text: root.flag(row.modelData.cc); font.pixelSize: 12 }
                                T {
                                    text: row.modelData.host
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    font.weight: row.modelData.me ? Font.DemiBold : Font.Normal
                                    color: row.modelData.me ? root.fg : root.fgVar
                                }
                                T { text: root.ago(row.modelData.delay); font.family: root.mono; font.pixelSize: 10; color: root.fgVar }
                                T { text: row.modelData.score.toFixed(2); font.family: root.mono; font.pixelSize: 11; Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; color: row.modelData.me ? root.fg : root.fgVar }
                            }
                        }
                    }
                }
            }
        }
    }
}
