import QtQuick 2.9
import QtQuick.LocalStorage 2.0
import org.asteroid.controls 1.0
import "FootballApi.js" as Api

Application {
    id: app

    centerColor: "#18364A"
    outerColor: "#070D17"

    property string currentLeagueSlug: "eng.1"
    property var currentLeagueObj: Api.findLeague(currentLeagueSlug)
    property int dayOffset: 0

    property var matches: []
    property var standings: []
    property bool loadingMatches: false
    property bool loadingStandings: false
    property string statusToast: ""
    property string offlineError: ""

    // Match Center state
    property var activeMatch: null
    property var matchEvents: []
    property var matchStats: []
    property var matchLineups: []
    property bool loadingSummary: false
    property int refreshCooldown: 0

    readonly property int liveCount: {
        var c = 0
        for (var i = 0; i < matches.length; i++) {
            if (matches[i].state === "in") c++
        }
        return c
    }

    function showToast(msg) {
        statusToast = msg
        toastTimer.restart()
    }

    function closeTopPage() {
        if (layerStack.currentLayer) {
            layerStack.pop(layerStack.currentLayer)
        }
    }

    function openDb() {
        return LocalStorage.openDatabaseSync("PitchsideDB", "1.0", "Pitchside Settings", 50000)
    }

    function saveLeague(slug) {
        try {
            var db = openDb()
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
                tx.executeSql("INSERT OR REPLACE INTO kv (k, v) VALUES ('league', ?)", [slug])
            })
        } catch (e) {}
    }

    function loadLeague() {
        try {
            var db = openDb()
            db.transaction(function(tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
                var rs = tx.executeSql("SELECT v FROM kv WHERE k = 'league'")
                if (rs.rows.length > 0 && rs.rows.item(0).v) {
                    app.currentLeagueSlug = rs.rows.item(0).v
                }
            })
        } catch (e) {}
    }

    function selectLeague(slug) {
        currentLeagueSlug = slug
        currentLeagueObj = Api.findLeague(slug)
        saveLeague(slug)
        dayOffset = 0
        refreshMatches()
        refreshStandings()
    }

    function refreshMatches() {
        loadingMatches = true
        offlineError = ""
        Api.fetchScoreboard(currentLeagueSlug, dayOffset, function(list) {
            loadingMatches = false
            offlineError = ""
            matches = list
        }, function(err) {
            loadingMatches = false
            offlineError = err
            showToast(err)
        })
    }

    function refreshStandings() {
        loadingStandings = true
        Api.fetchStandings(currentLeagueSlug, function(rows) {
            loadingStandings = false
            standings = rows
        }, function(err) {
            loadingStandings = false
            if (offlineError.length === 0) offlineError = err
        })
    }

    function openMatchCenter(m) {
        activeMatch = m
        matchEvents = []
        matchStats = []
        matchLineups = []
        loadingSummary = true
        layerStack.push(matchCenterPage)
        Api.fetchMatchSummary(m.leagueSlug, m.id, m.homeName, function(res) {
            loadingSummary = false
            matchEvents = res.events || []
            matchStats = res.stats || []
            matchLineups = res.lineups || []
        }, function(err) {
            loadingSummary = false
            showToast("Summary: " + err)
        })
    }

    function triggerManualRefresh(target) {
        if (refreshCooldown > 0) {
            showToast("Wait " + refreshCooldown + "s before refreshing")
            return
        }
        refreshCooldown = 60
        cooldownTimer.restart()
        if (target === "matchday") {
            refreshMatches()
            showToast("Refreshing matches...")
        } else if (target === "standings") {
            refreshStandings()
            showToast("Refreshing standings...")
        } else if (target === "match" && activeMatch) {
            loadingSummary = true
            Api.fetchMatchSummary(activeMatch.leagueSlug, activeMatch.id, activeMatch.homeName, function(res) {
                loadingSummary = false
                matchEvents = res.events || []
                matchStats = res.stats || []
                matchLineups = res.lineups || []
            }, function(err) {
                loadingSummary = false
                showToast("Summary: " + err)
            })
            showToast("Refreshing match...")
        }
    }

    Timer {
        id: toastTimer
        interval: 3200
        onTriggered: app.statusToast = ""
    }

    Timer {
        id: cooldownTimer
        interval: 1000
        repeat: true
        running: app.refreshCooldown > 0
        onTriggered: {
            if (app.refreshCooldown > 0) app.refreshCooldown -= 1
        }
    }

    Connections {
        target: Http
        onFinished: Api.handleResponse(reqId, ok, body, error)
    }

    Timer {
        id: startupTimer
        interval: 200
        repeat: false
        onTriggered: {
            refreshMatches()
            refreshStandings()
        }
    }

    Component.onCompleted: {
        Api.setHttp(Http)
        loadLeague()
        currentLeagueObj = Api.findLeague(currentLeagueSlug)
        startupTimer.start()
    }

    // Custom Midnight Stadium Background (replaces plain stock look)
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#153247" }
            GradientStop { position: 0.45; color: "#0B1624" }
            GradientStop { position: 1.0; color: "#050911" }
        }
    }

    // Subtle top stadium glow
    Rectangle {
        width: parent.width * 0.9
        height: parent.height * 0.42
        radius: width / 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: -height * 0.45
        color: "#1E6091"
        opacity: 0.22
    }

    LayerStack {
        id: layerStack
        firstPage: mainPagerPage
    }

    // --- Main 2-Page Horizontal Swipeable View (Matchday | Standings) ---
    Component {
        id: mainPagerPage
        Item {
            ListView {
                id: pager
                anchors.fill: parent
                orientation: ListView.Horizontal
                snapMode: ListView.SnapOneItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                model: 2

                delegate: Item {
                    width: pager.width
                    height: pager.height

                    Loader {
                        anchors.fill: parent
                        sourceComponent: index === 0 ? matchdayView : standingsView
                    }
                }
            }

            PageDot {
                dotNumber: 2
                currentIndex: pager.currentIndex
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Dims.l(3.2)
                anchors.horizontalCenter: parent.horizontalCenter
                height: Dims.l(3)
            }
        }
    }

    // --- Page 1: Matchday ---
    Component {
        id: matchdayView
        Item {
            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: mdCol.height + Dims.h(18)
                clip: true

                Column {
                    id: mdCol
                    width: parent.width
                    topPadding: Dims.h(7)
                    spacing: Dims.h(2.0)

                    // Tracked uppercase brand header
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Dims.l(4.2)
                        font.bold: true
                        font.letterSpacing: 3.5
                        color: "#F1F5F9"
                        text: "PITCHSIDE"
                    }

                    // Centered League Selector Pill (easy to tap!)
                    Rectangle {
                        width: parent.width * 0.72
                        height: Dims.h(11.5)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: leagueBtnArea.pressed ? "#1E3A5F" : "#18FFFFFF"
                        border.color: "#38BDF8"
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: Dims.w(2)

                            Rectangle {
                                width: Dims.l(5.5)
                                height: Dims.l(5.5)
                                radius: Dims.l(1.6)
                                anchors.verticalCenter: parent.verticalCenter
                                color: app.currentLeagueObj.c2
                                Label {
                                    anchors.centerIn: parent
                                    font.pixelSize: Dims.l(2.6)
                                    font.bold: true
                                    color: "#FFFFFF"
                                    text: app.currentLeagueObj.code
                                }
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: Dims.l(4.1)
                                font.bold: true
                                color: "#FFFFFF"
                                text: app.currentLeagueObj.name + "  ▾"
                            }
                        }

                        MouseArea {
                            id: leagueBtnArea
                            anchors.fill: parent
                            onClicked: layerStack.push(competitionsPage)
                        }
                    }

                    // Day switcher + Live badge bar
                    Rectangle {
                        width: parent.width * 0.80
                        height: Dims.h(10.5)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.liveCount > 0 ? "#2410B981" : "#12FFFFFF"
                        border.color: app.liveCount > 0 ? "#6610B981" : "#22FFFFFF"
                        border.width: 1

                        // Prev day
                        Item {
                            anchors.left: parent.left
                            width: Dims.w(15)
                            height: parent.height
                            Label {
                                anchors.centerIn: parent
                                font.pixelSize: Dims.l(5.5)
                                color: "#93C5FD"
                                text: "‹"
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    app.dayOffset -= 1
                                    app.refreshMatches()
                                }
                            }
                        }

                        // Center day / live label
                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: Dims.l(3.8)
                            font.bold: app.liveCount > 0
                            color: app.liveCount > 0 ? "#6EE7B7" : "#CBD5E1"
                            text: {
                                if (app.loadingMatches) return "Loading..."
                                var lbl = Api.formatDayLabel(app.dayOffset)
                                if (app.liveCount > 0 && app.dayOffset === 0)
                                    return "● " + app.liveCount + " Live  •  " + lbl
                                return lbl
                            }
                        }

                        // Next day
                        Item {
                            anchors.right: parent.right
                            width: Dims.w(15)
                            height: parent.height
                            Label {
                                anchors.centerIn: parent
                                font.pixelSize: Dims.l(5.5)
                                color: "#93C5FD"
                                text: "›"
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    app.dayOffset += 1
                                    app.refreshMatches()
                                }
                            }
                        }
                    }

                    // Empty / Offline state
                    Rectangle {
                        visible: !app.loadingMatches && app.matches.length === 0
                        width: parent.width * 0.84
                        height: app.offlineError.length > 0 ? Dims.h(26) : Dims.h(18)
                        radius: Dims.w(5)
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.offlineError.length > 0 ? "#24F59E0B" : "#0EFFFFFF"
                        border.color: app.offlineError.length > 0 ? "#77F59E0B" : "#1EFFFFFF"
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            width: parent.width * 0.88
                            spacing: Dims.h(2.0)

                            Label {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                font.pixelSize: Dims.l(3.8)
                                font.bold: app.offlineError.length > 0
                                color: app.offlineError.length > 0 ? "#FDE68A" : "#94A3B8"
                                text: app.offlineError.length > 0
                                    ? app.offlineError
                                    : ("No matches on " + Api.formatDayLabel(app.dayOffset) + ".\nUse ‹ › to check other days.")
                            }

                            Rectangle {
                                visible: app.offlineError.length > 0
                                width: Dims.w(32)
                                height: Dims.h(8.5)
                                radius: height / 2
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: retryMatchArea.pressed ? "#38BDF8" : "#2838BDF8"
                                border.color: "#38BDF8"
                                border.width: 1
                                Label {
                                    anchors.centerIn: parent
                                    font.pixelSize: Dims.l(3.5)
                                    font.bold: true
                                    color: "#FFFFFF"
                                    text: "Retry"
                                }
                                MouseArea {
                                    id: retryMatchArea
                                    anchors.fill: parent
                                    onClicked: {
                                        app.refreshMatches()
                                        app.refreshStandings()
                                    }
                                }
                            }
                        }
                    }

                    // Match Cards
                    Repeater {
                        model: app.matches
                        delegate: Rectangle {
                            readonly property bool isLive: modelData.state === "in"
                            readonly property bool isPre: modelData.state === "pre"

                            width: parent.width * 0.86
                            height: Dims.h(26)
                            radius: Dims.w(5.5)
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: cardArea.pressed ? "#22FFFFFF" : "#10FFFFFF"
                            border.color: isLive ? "#8010B981" : "#22FFFFFF"
                            border.width: 1

                            Column {
                                anchors.fill: parent
                                anchors.margins: Dims.w(3.2)
                                spacing: Dims.h(1.6)

                                // Top row: League + Status
                                Item {
                                    width: parent.width
                                    height: Dims.h(4.5)

                                    Label {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.pixelSize: Dims.l(2.9)
                                        font.bold: true
                                        font.letterSpacing: 1.2
                                        color: "#80FFFFFF"
                                        text: app.currentLeagueObj.name.toUpperCase()
                                    }

                                    Label {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.pixelSize: Dims.l(3.2)
                                        font.bold: true
                                        color: isLive ? "#34D399" : (isPre ? "#60A5FA" : "#94A3B8")
                                        text: isLive ? ("● " + modelData.statusText) : (isPre ? "Scheduled" : modelData.statusText)
                                    }
                                }

                                // Middle row: Home | Score/Time | Away
                                Item {
                                    width: parent.width
                                    height: Dims.h(14.5)

                                    // Home team
                                    Column {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width * 0.34
                                        spacing: Dims.h(0.8)

                                        Rectangle {
                                            width: Dims.l(9)
                                            height: Dims.l(9)
                                            radius: width / 2
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            color: modelData.homeColor
                                            border.color: "#44FFFFFF"
                                            border.width: 1
                                            Label {
                                                anchors.centerIn: parent
                                                font.pixelSize: Dims.l(3.1)
                                                font.bold: true
                                                color: Api.isLightColor(modelData.homeColor) ? "#0F172A" : "#FFFFFF"
                                                text: modelData.homeAbbr
                                            }
                                        }

                                        Label {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            font.pixelSize: Dims.l(3.5)
                                            color: "#E2E8F0"
                                            text: modelData.homeName
                                        }
                                    }

                                    // Center Score or Kickoff Pill
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.width * 0.30
                                        height: Dims.h(9.5)
                                        radius: height / 2
                                        color: isLive ? "#3010B981" : "#1AFFFFFF"

                                        Label {
                                            anchors.centerIn: parent
                                            font.pixelSize: isPre ? Dims.l(4.0) : Dims.l(5.4)
                                            font.bold: true
                                            color: "#FFFFFF"
                                            text: isPre ? modelData.kickoff : (modelData.homeScore + " - " + modelData.awayScore)
                                        }
                                    }

                                    // Away team
                                    Column {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width * 0.34
                                        spacing: Dims.h(0.8)

                                        Rectangle {
                                            width: Dims.l(9)
                                            height: Dims.l(9)
                                            radius: width / 2
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            color: modelData.awayColor
                                            border.color: "#44FFFFFF"
                                            border.width: 1
                                            Label {
                                                anchors.centerIn: parent
                                                font.pixelSize: Dims.l(3.1)
                                                font.bold: true
                                                color: Api.isLightColor(modelData.awayColor) ? "#0F172A" : "#FFFFFF"
                                                text: modelData.awayAbbr
                                            }
                                        }

                                        Label {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            font.pixelSize: Dims.l(3.5)
                                            color: "#E2E8F0"
                                            text: modelData.awayName
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                onClicked: app.openMatchCenter(modelData)
                            }
                        }
                    }

                    // Bottom Manual Refresh Button (60s cooldown)
                    Rectangle {
                        width: parent.width * 0.62
                        height: Dims.h(11)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.refreshCooldown > 0 ? "#0CFFFFFF" : (mdRefArea.pressed ? "#2563EB" : "#1AFFFFFF")
                        border.color: app.refreshCooldown > 0 ? "#22FFFFFF" : "#38BDF8"
                        border.width: 1

                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: Dims.l(3.8)
                            font.bold: app.refreshCooldown === 0
                            color: app.refreshCooldown > 0 ? "#64748B" : "#E0F2FE"
                            text: app.refreshCooldown > 0 ? ("Refresh (" + app.refreshCooldown + "s)") : "↻  Refresh"
                        }

                        MouseArea {
                            id: mdRefArea
                            anchors.fill: parent
                            onClicked: app.triggerManualRefresh("matchday")
                        }
                    }
                }
            }
        }
    }

    // --- Page 2: League Standings ---
    Component {
        id: standingsView
        Item {
            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: stCol.height + Dims.h(18)
                clip: true

                Column {
                    id: stCol
                    width: parent.width
                    topPadding: Dims.h(7)
                    spacing: Dims.h(1.5)

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Dims.l(4.2)
                        font.bold: true
                        font.letterSpacing: 3.0
                        color: "#F1F5F9"
                        text: "STANDINGS"
                    }

                    // Centered League Pill
                    Rectangle {
                        width: parent.width * 0.68
                        height: Dims.h(10.5)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: "#18FFFFFF"
                        border.color: "#38BDF8"
                        border.width: 1
                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: Dims.l(3.9)
                            font.bold: true
                            color: "#93C5FD"
                            text: app.currentLeagueObj.name + "  ▾"
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: layerStack.push(competitionsPage)
                        }
                    }

                    // Column headers
                    Row {
                        width: parent.width * 0.84
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: Dims.h(5.5)
                        Label { width: parent.width * 0.12; font.pixelSize: Dims.l(3.2); color: "#64748B"; text: "#" }
                        Label { width: parent.width * 0.46; font.pixelSize: Dims.l(3.2); color: "#64748B"; text: "Club" }
                        Label { width: parent.width * 0.13; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Dims.l(3.2); color: "#64748B"; text: "P" }
                        Label { width: parent.width * 0.15; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Dims.l(3.2); color: "#64748B"; text: "GD" }
                        Label { width: parent.width * 0.14; horizontalAlignment: Text.AlignRight; font.pixelSize: Dims.l(3.2); color: "#64748B"; text: "Pts" }
                    }

                    Rectangle {
                        visible: !app.loadingStandings && app.standings.length === 0
                        width: parent.width * 0.84
                        height: app.offlineError.length > 0 ? Dims.h(26) : Dims.h(14)
                        radius: Dims.w(5)
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.offlineError.length > 0 ? "#24F59E0B" : "transparent"
                        border.color: app.offlineError.length > 0 ? "#77F59E0B" : "transparent"
                        border.width: app.offlineError.length > 0 ? 1 : 0

                        Column {
                            anchors.centerIn: parent
                            width: parent.width * 0.88
                            spacing: Dims.h(2.0)

                            Label {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                font.pixelSize: Dims.l(3.8)
                                font.bold: app.offlineError.length > 0
                                color: app.offlineError.length > 0 ? "#FDE68A" : "#94A3B8"
                                text: app.offlineError.length > 0
                                    ? app.offlineError
                                    : "Standings not available for this competition."
                            }

                            Rectangle {
                                visible: app.offlineError.length > 0
                                width: Dims.w(32)
                                height: Dims.h(8.5)
                                radius: height / 2
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: retryStandingsArea.pressed ? "#38BDF8" : "#2838BDF8"
                                border.color: "#38BDF8"
                                border.width: 1
                                Label {
                                    anchors.centerIn: parent
                                    font.pixelSize: Dims.l(3.5)
                                    font.bold: true
                                    color: "#FFFFFF"
                                    text: "Retry"
                                }
                                MouseArea {
                                    id: retryStandingsArea
                                    anchors.fill: parent
                                    onClicked: {
                                        app.refreshMatches()
                                        app.refreshStandings()
                                    }
                                }
                            }
                        }
                    }

                    Repeater {
                        model: app.standings
                        delegate: Rectangle {
                            width: parent.width * 0.86
                            height: Dims.h(11)
                            radius: Dims.w(3.2)
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: index < 4 ? "#16FFFFFF" : "#0DFFFFFF"
                            border.color: "#18FFFFFF"
                            border.width: 1

                            // Left zone accent bar
                            Rectangle {
                                visible: modelData.zoneColor.length > 0
                                width: Dims.w(1.2)
                                height: parent.height * 0.65
                                radius: width / 2
                                anchors.left: parent.left
                                anchors.leftMargin: Dims.w(1.2)
                                anchors.verticalCenter: parent.verticalCenter
                                color: modelData.zoneColor
                            }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: Dims.w(3.5)
                                anchors.rightMargin: Dims.w(3.5)

                                Label {
                                    width: parent.width * 0.12
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.pixelSize: Dims.l(3.8)
                                    font.bold: true
                                    color: index < 4 ? "#34D399" : "#CBD5E1"
                                    text: modelData.rank
                                }

                                Label {
                                    width: parent.width * 0.46
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    font.pixelSize: Dims.l(3.8)
                                    font.bold: index < 4
                                    color: "#FFFFFF"
                                    text: modelData.name
                                }

                                Label {
                                    width: parent.width * 0.13
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: Dims.l(3.6)
                                    color: "#94A3B8"
                                    text: modelData.played
                                }

                                Label {
                                    width: parent.width * 0.15
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: Dims.l(3.6)
                                    color: "#94A3B8"
                                    text: modelData.gd
                                }

                                Label {
                                    width: parent.width * 0.14
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    font.pixelSize: Dims.l(4.0)
                                    font.bold: true
                                    color: "#FFFFFF"
                                    text: modelData.pts
                                }
                            }
                        }
                    }

                    // Bottom Manual Refresh Button (60s cooldown)
                    Rectangle {
                        width: parent.width * 0.62
                        height: Dims.h(11)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.refreshCooldown > 0 ? "#0CFFFFFF" : (stRefArea.pressed ? "#2563EB" : "#1AFFFFFF")
                        border.color: app.refreshCooldown > 0 ? "#22FFFFFF" : "#38BDF8"
                        border.width: 1

                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: Dims.l(3.8)
                            font.bold: app.refreshCooldown === 0
                            color: app.refreshCooldown > 0 ? "#64748B" : "#E0F2FE"
                            text: app.refreshCooldown > 0 ? ("Refresh (" + app.refreshCooldown + "s)") : "↻  Refresh"
                        }

                        MouseArea {
                            id: stRefArea
                            anchors.fill: parent
                            onClicked: app.triggerManualRefresh("standings")
                        }
                    }
                }
            }
        }
    }

    // --- Scorebit-style Competitions Picker Page ---
    Component {
        id: competitionsPage
        Item {
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#153247" }
                    GradientStop { position: 0.5; color: "#0B1624" }
                    GradientStop { position: 1.0; color: "#050911" }
                }
            }

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: compCol.height + Dims.h(18)
                clip: true

                Column {
                    id: compCol
                    width: parent.width
                    topPadding: Dims.h(8)
                    spacing: Dims.h(2.0)

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Dims.l(4.2)
                        font.bold: true
                        font.letterSpacing: 3.0
                        color: "#F1F5F9"
                        text: "COMPETITIONS"
                    }

                    Repeater {
                        model: Api.LEAGUES
                        delegate: Rectangle {
                            readonly property bool isSelected: modelData.slug === app.currentLeagueSlug
                            width: parent.width * 0.84
                            height: Dims.h(15)
                            radius: Dims.w(5)
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: compArea.pressed ? "#26FFFFFF" : (isSelected ? "#1EFFFFFF" : "#10FFFFFF")
                            border.color: isSelected ? "#38BDF8" : "#22FFFFFF"
                            border.width: 1

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: Dims.w(3.5)
                                anchors.rightMargin: Dims.w(4)
                                spacing: Dims.w(3.5)

                                Rectangle {
                                    width: Dims.l(10)
                                    height: Dims.l(10)
                                    radius: Dims.l(2.8)
                                    anchors.verticalCenter: parent.verticalCenter
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: modelData.c1 }
                                        GradientStop { position: 1.0; color: modelData.c2 }
                                    }
                                    Label {
                                        anchors.centerIn: parent
                                        font.pixelSize: Dims.l(3.3)
                                        font.bold: true
                                        color: "#FFFFFF"
                                        text: modelData.code
                                    }
                                }

                                Label {
                                    width: parent.width - Dims.l(16)
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    font.pixelSize: Dims.l(4.4)
                                    font.bold: isSelected
                                    color: "#FFFFFF"
                                    text: modelData.name
                                }

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.pixelSize: Dims.l(5.0)
                                    color: isSelected ? "#38BDF8" : "#64748B"
                                    text: isSelected ? "✓" : "›"
                                }
                            }

                            MouseArea {
                                id: compArea
                                anchors.fill: parent
                                onClicked: {
                                    app.selectLeague(modelData.slug)
                                    app.closeTopPage()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Match Center Page (Events | Stats | Lineups) ---
    Component {
        id: matchCenterPage
        Item {
            id: mcRoot
            property int subTab: 0 // 0=Events, 1=Stats, 2=Lineups
            readonly property var m: app.activeMatch

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#153247" }
                    GradientStop { position: 0.5; color: "#0B1624" }
                    GradientStop { position: 1.0; color: "#050911" }
                }
            }

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: mcCol.height + Dims.h(18)
                clip: true

                Column {
                    id: mcCol
                    width: parent.width
                    topPadding: Dims.h(7)
                    spacing: Dims.h(2.0)

                    // Status
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Dims.l(3.4)
                        font.bold: true
                        font.letterSpacing: 1.5
                        color: (m && m.state === "in") ? "#34D399" : "#93C5FD"
                        text: m ? (m.state === "in" ? ("● LIVE " + m.statusText) : m.statusText) : ""
                    }

                    // Score Hero
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Dims.w(3.5)

                        Row {
                            spacing: Dims.w(1.5)
                            anchors.verticalCenter: parent.verticalCenter
                            Rectangle {
                                width: Dims.l(7.5); height: Dims.l(7.5); radius: width / 2
                                color: m ? m.homeColor : "#334155"
                                Label {
                                    anchors.centerIn: parent
                                    font.pixelSize: Dims.l(2.6); font.bold: true
                                    color: (m && Api.isLightColor(m.homeColor)) ? "#0F172A" : "#FFFFFF"
                                    text: m ? m.homeAbbr : ""
                                }
                            }
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: Dims.l(4.2); font.bold: true; color: "#FFFFFF"
                                text: m ? m.homeAbbr : ""
                            }
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: Dims.l(7.5)
                            font.bold: true
                            color: "#FFFFFF"
                            text: (m && m.state !== "pre") ? (m.homeScore + " - " + m.awayScore) : (m ? m.kickoff : "")
                        }

                        Row {
                            spacing: Dims.w(1.5)
                            anchors.verticalCenter: parent.verticalCenter
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: Dims.l(4.2); font.bold: true; color: "#FFFFFF"
                                text: m ? m.awayAbbr : ""
                            }
                            Rectangle {
                                width: Dims.l(7.5); height: Dims.l(7.5); radius: width / 2
                                color: m ? m.awayColor : "#334155"
                                Label {
                                    anchors.centerIn: parent
                                    font.pixelSize: Dims.l(2.6); font.bold: true
                                    color: (m && Api.isLightColor(m.awayColor)) ? "#0F172A" : "#FFFFFF"
                                    text: m ? m.awayAbbr : ""
                                }
                            }
                        }
                    }

                    // Sub-tabs pill bar: Events | Stats | Lineups
                    Rectangle {
                        width: parent.width * 0.80
                        height: Dims.h(9.5)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: "#14FFFFFF"

                        Row {
                            anchors.fill: parent
                            anchors.margins: Dims.w(0.8)
                            Repeater {
                                model: ["Events", "Stats", "XI"]
                                delegate: Rectangle {
                                    width: parent.width / 3
                                    height: parent.height
                                    radius: height / 2
                                    color: mcRoot.subTab === index ? "#2563EB" : "transparent"
                                    Label {
                                        anchors.centerIn: parent
                                        font.pixelSize: Dims.l(3.5)
                                        font.bold: mcRoot.subTab === index
                                        color: mcRoot.subTab === index ? "#FFFFFF" : "#94A3B8"
                                        text: modelData
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: mcRoot.subTab = index
                                    }
                                }
                            }
                        }
                    }

                    Label {
                        visible: app.loadingSummary
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        topPadding: Dims.h(4)
                        font.pixelSize: Dims.l(4.0)
                        color: "#94A3B8"
                        text: "Loading match details..."
                    }

                    // --- Sub-tab 0: Events ---
                    Column {
                        visible: !app.loadingSummary && mcRoot.subTab === 0
                        width: parent.width
                        spacing: Dims.h(1.4)

                        Label {
                            visible: app.matchEvents.length === 0
                            width: parent.width * 0.8
                            anchors.horizontalCenter: parent.horizontalCenter
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: Dims.h(4)
                            font.pixelSize: Dims.l(3.8)
                            color: "#94A3B8"
                            text: "No key events yet."
                        }

                        Repeater {
                            model: app.matchEvents
                            delegate: Rectangle {
                                width: parent.width * 0.84
                                height: Dims.h(11)
                                radius: Dims.w(3.2)
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: "#12FFFFFF"

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: Dims.w(3)
                                    anchors.rightMargin: Dims.w(3)
                                    spacing: Dims.w(2)

                                    Rectangle {
                                        width: Dims.w(11)
                                        height: Dims.h(6)
                                        radius: Dims.w(2)
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.badgeColor
                                        Label {
                                            anchors.centerIn: parent
                                            font.pixelSize: Dims.l(2.6)
                                            font.bold: true
                                            color: "#0F172A"
                                            text: modelData.badge
                                        }
                                    }

                                    Label {
                                        width: Dims.w(11)
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.pixelSize: Dims.l(3.5)
                                        font.bold: true
                                        color: "#93C5FD"
                                        text: modelData.clock
                                    }

                                    Label {
                                        width: parent.width - Dims.w(26)
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        font.pixelSize: Dims.l(3.6)
                                        color: "#FFFFFF"
                                        text: modelData.player
                                    }
                                }
                            }
                        }
                    }

                    // --- Sub-tab 1: Stats ---
                    Column {
                        visible: !app.loadingSummary && mcRoot.subTab === 1
                        width: parent.width * 0.82
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Dims.h(2.2)

                        Label {
                            visible: app.matchStats.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: Dims.h(4)
                            font.pixelSize: Dims.l(3.8)
                            color: "#94A3B8"
                            text: "Stats available once match starts."
                        }

                        Repeater {
                            model: app.matchStats
                            delegate: Column {
                                width: parent.width
                                spacing: Dims.h(0.8)

                                Item {
                                    width: parent.width
                                    height: Dims.h(4.5)
                                    Label {
                                        anchors.left: parent.left
                                        font.pixelSize: Dims.l(3.6); font.bold: true; color: "#FFFFFF"
                                        text: modelData.homeVal
                                    }
                                    Label {
                                        anchors.centerIn: parent
                                        font.pixelSize: Dims.l(3.4); color: "#94A3B8"
                                        text: modelData.label
                                    }
                                    Label {
                                        anchors.right: parent.right
                                        font.pixelSize: Dims.l(3.6); font.bold: true; color: "#FFFFFF"
                                        text: modelData.awayVal
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: Dims.h(1.8)
                                    radius: height / 2
                                    color: m ? m.awayColor : "#3B82F6"
                                    clip: true

                                    Rectangle {
                                        width: parent.width * modelData.homeRatio
                                        height: parent.height
                                        color: m ? m.homeColor : "#EF4444"
                                    }
                                }
                            }
                        }
                    }

                    // --- Sub-tab 2: Lineups (Starting XI) ---
                    Column {
                        visible: !app.loadingSummary && mcRoot.subTab === 2
                        width: parent.width * 0.82
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Dims.h(1.5)

                        Label {
                            visible: app.matchLineups.length === 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: Dims.h(4)
                            font.pixelSize: Dims.l(3.8)
                            color: "#94A3B8"
                            text: "Lineups announced ~1h before kickoff."
                        }

                        Repeater {
                            model: app.matchLineups
                            delegate: Column {
                                width: parent.width
                                spacing: Dims.h(1.0)

                                Label {
                                    width: parent.width
                                    topPadding: Dims.h(1.2)
                                    font.pixelSize: Dims.l(4.0)
                                    font.bold: true
                                    color: "#93C5FD"
                                    text: modelData.team + " XI"
                                }

                                Repeater {
                                    model: modelData.players
                                    delegate: Rectangle {
                                        width: parent.width
                                        height: Dims.h(9.0)
                                        radius: Dims.w(2.8)
                                        color: "#10FFFFFF"
                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: Dims.w(3)
                                            spacing: Dims.w(2.5)
                                            Label {
                                                width: Dims.w(8)
                                                anchors.verticalCenter: parent.verticalCenter
                                                font.pixelSize: Dims.l(3.4)
                                                font.bold: true
                                                color: "#60A5FA"
                                                text: modelData.jersey
                                            }
                                            Label {
                                                width: parent.width - Dims.w(12)
                                                anchors.verticalCenter: parent.verticalCenter
                                                elide: Text.ElideRight
                                                font.pixelSize: Dims.l(3.6)
                                                color: "#FFFFFF"
                                                text: modelData.name
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Manual Refresh Button (60s cooldown)
                    Rectangle {
                        width: parent.width * 0.62
                        height: Dims.h(11)
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: app.refreshCooldown > 0 ? "#0CFFFFFF" : (mcRefArea.pressed ? "#2563EB" : "#1AFFFFFF")
                        border.color: app.refreshCooldown > 0 ? "#22FFFFFF" : "#38BDF8"
                        border.width: 1

                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: Dims.l(3.8)
                            font.bold: app.refreshCooldown === 0
                            color: app.refreshCooldown > 0 ? "#64748B" : "#E0F2FE"
                            text: app.refreshCooldown > 0 ? ("Refresh (" + app.refreshCooldown + "s)") : "↻  Refresh"
                        }

                        MouseArea {
                            id: mcRefArea
                            anchors.fill: parent
                            onClicked: app.triggerManualRefresh("match")
                        }
                    }
                }
            }
        }
    }

    // --- Top Toast Notification Banner ---
    Rectangle {
        visible: app.statusToast.length > 0
        width: parent.width * 0.84
        height: toastLbl.implicitHeight + Dims.h(4)
        radius: Dims.w(4)
        anchors.top: parent.top
        anchors.topMargin: Dims.h(12)
        anchors.horizontalCenter: parent.horizontalCenter
        color: "#F00B1E30"
        border.color: "#38BDF8"
        border.width: 2
        z: 999

        Label {
            id: toastLbl
            anchors.centerIn: parent
            width: parent.width * 0.88
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.pixelSize: Dims.l(4.0)
            color: "#FFFFFF"
            text: app.statusToast
        }
    }
}
