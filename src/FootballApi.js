.pragma library

var LEAGUES = [
    { slug: "eng.1",          code: "EPL", name: "Premier League",   c1: "#581C87", c2: "#9333EA" },
    { slug: "uefa.champions", code: "UCL", name: "Champions League", c1: "#1E3A8A", c2: "#2563EB" },
    { slug: "eng.2",          code: "EFL", name: "Championship",     c1: "#065F46", c2: "#10B981" },
    { slug: "eng.fa",         code: "FAC", name: "FA Cup",           c1: "#991B1B", c2: "#DC2626" },
    { slug: "esp.1",          code: "LAL", name: "La Liga",          c1: "#9A3412", c2: "#EA580C" },
    { slug: "ger.1",          code: "BUN", name: "Bundesliga",       c1: "#7F1D1D", c2: "#EF4444" },
    { slug: "ita.1",          code: "SER", name: "Serie A",          c1: "#0C4A6E", c2: "#0284C7" },
    { slug: "fra.1",          code: "L1",  name: "Ligue 1",          c1: "#1E40AF", c2: "#3B82F6" },
    { slug: "sco.1",          code: "SPL", name: "Scottish Prem",    c1: "#1E293B", c2: "#475569" }
]

function findLeague(slug) {
    for (var i = 0; i < LEAGUES.length; i++) {
        if (LEAGUES[i].slug === slug) return LEAGUES[i]
    }
    return LEAGUES[0]
}

function normalizeColor(hex, fallbackSeed) {
    if (hex && hex.length >= 6) {
        var clean = hex.charAt(0) === "#" ? hex : ("#" + hex)
        // Avoid pure black or pure white badges that blend poorly
        var low = clean.toLowerCase()
        if (low === "#000000") return "#334155"
        if (low === "#ffffff") return "#E2E8F0"
        return clean
    }
    var palette = ["#2563EB", "#DC2626", "#059669", "#D97706", "#7C3AED", "#0891B2", "#DB2777", "#4F46E5"]
    var h = 0
    var s = String(fallbackSeed || "A")
    for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % palette.length
    return palette[Math.abs(h) % palette.length]
}

function isLightColor(hex) {
    if (!hex || hex.length < 7) return false
    var r = parseInt(hex.substr(1, 2), 16)
    var g = parseInt(hex.substr(3, 2), 16)
    var b = parseInt(hex.substr(5, 2), 16)
    return (0.299 * r + 0.587 * g + 0.114 * b) > 175
}

function formatDateYmd(offsetDays) {
    var d = new Date()
    d.setDate(d.getDate() + offsetDays)
    var y = d.getFullYear()
    var m = ("0" + (d.getMonth() + 1)).slice(-2)
    var day = ("0" + d.getDate()).slice(-2)
    return "" + y + m + day
}

function formatDayLabel(offsetDays) {
    if (offsetDays === 0) return "Today"
    if (offsetDays === -1) return "Yesterday"
    if (offsetDays === 1) return "Tomorrow"
    var d = new Date()
    d.setDate(d.getDate() + offsetDays)
    var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    return days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()]
}

function formatKickoff(isoStr) {
    if (!isoStr) return "TBD"
    var d = new Date(isoStr)
    if (isNaN(d.getTime())) return "TBD"
    var hh = ("0" + d.getHours()).slice(-2)
    var mm = ("0" + d.getMinutes()).slice(-2)
    return hh + ":" + mm
}

var _http = null
var _pending = {}

function setHttp(h) {
    _http = h
}

function handleResponse(reqId, ok, body, err) {
    var cb = _pending[reqId]
    if (!cb) return
    delete _pending[reqId]
    if (ok) {
        try {
            cb.onSuccess(JSON.parse(body))
        } catch (e) {
            cb.onError("Invalid JSON")
        }
    } else {
        cb.onError(err || "Network error")
    }
}

function httpGetJson(url, onSuccess, onError) {
    if (!_http) {
        onError("HTTP helper not ready")
        return
    }
    var reqId = _http.get(url)
    _pending[reqId] = { onSuccess: onSuccess, onError: onError }
}

function fetchScoreboard(leagueSlug, offsetDays, onSuccess, onError) {
    var ymd = formatDateYmd(offsetDays)
    var url = "https://site.api.espn.com/apis/site/v2/sports/soccer/" + leagueSlug + "/scoreboard?dates=" + ymd
    httpGetJson(url, function(data) {
        var matches = []
        var evs = data.events || []
        for (var i = 0; i < evs.length; i++) {
            var ev = evs[i]
            var comp = (ev.competitions && ev.competitions.length > 0) ? ev.competitions[0] : null
            if (!comp || !comp.competitors || comp.competitors.length < 2) continue

            var home = comp.competitors[0]
            var away = comp.competitors[1]
            if (home.homeAway !== "home") {
                var tmp = home; home = away; away = tmp
            }

            var st = (comp.status && comp.status.type) ? comp.status.type : {}
            var state = st.state || "pre" // "pre", "in", "post"
            var detail = st.shortDetail || st.detail || ""
            if (state === "pre") detail = formatKickoff(ev.date)

            var hTeam = home.team || {}
            var aTeam = away.team || {}
            var hAbbr = (hTeam.abbreviation || "HOM").slice(0, 3).toUpperCase()
            var aAbbr = (aTeam.abbreviation || "AWY").slice(0, 3).toUpperCase()

            matches.push({
                id: String(ev.id),
                leagueSlug: leagueSlug,
                state: state,
                statusText: detail,
                kickoff: formatKickoff(ev.date),
                homeName: hTeam.shortDisplayName || hTeam.displayName || hAbbr,
                homeAbbr: hAbbr,
                homeColor: normalizeColor(hTeam.color, hAbbr),
                homeScore: home.score !== undefined ? String(home.score) : "0",
                awayName: aTeam.shortDisplayName || aTeam.displayName || aAbbr,
                awayAbbr: aAbbr,
                awayColor: normalizeColor(aTeam.color, aAbbr),
                awayScore: away.score !== undefined ? String(away.score) : "0"
            })
        }
        // Live matches first, then scheduled, then finished
        matches.sort(function(a, b) {
            var order = { "in": 0, "pre": 1, "post": 2 }
            return (order[a.state] || 1) - (order[b.state] || 1)
        })
        onSuccess(matches)
    }, onError)
}

function fetchStandings(leagueSlug, onSuccess, onError) {
    var url = "https://site.api.espn.com/apis/v2/sports/soccer/" + leagueSlug + "/standings"
    httpGetJson(url, function(data) {
        var rows = []
        var children = data.children || []
        if (children.length > 0 && children[0].standings && children[0].standings.entries) {
            var entries = children[0].standings.entries
            for (var i = 0; i < entries.length; i++) {
                var e = entries[i]
                var statsMap = {}
                var stList = e.stats || []
                for (var s = 0; s < stList.length; s++) {
                    statsMap[stList[s].name] = stList[s].displayValue
                }
                var team = e.team || {}
                var name = team.shortDisplayName || team.displayName || team.name || "?"
                var noteColor = (e.note && e.note.color) ? ("#" + e.note.color.replace("#", "")) : ""
                rows.push({
                    rank: statsMap["rank"] || String(i + 1),
                    name: name,
                    color: normalizeColor(team.color, name),
                    played: statsMap["gamesPlayed"] || "0",
                    gd: statsMap["pointDifferential"] || "0",
                    pts: statsMap["points"] || "0",
                    zoneColor: noteColor
                })
            }
        }
        onSuccess(rows)
    }, onError)
}

function fetchMatchSummary(leagueSlug, eventId, homeName, onSuccess, onError) {
    var url = "https://site.api.espn.com/apis/site/v2/sports/soccer/" + leagueSlug + "/summary?event=" + eventId
    httpGetJson(url, function(d) {
        // 1. Key Events (Goals, Cards, Subs)
        var events = []
        var ke = d.keyEvents || []
        for (var i = 0; i < ke.length; i++) {
            var ev = ke[i]
            var typeTxt = (ev.type && ev.type.text) ? ev.type.text : ""
            var low = typeTxt.toLowerCase()
            var isGoal = !!ev.scoringPlay || low.indexOf("goal") >= 0
            var isYellow = low.indexOf("yellow") >= 0
            var isRed = low.indexOf("red") >= 0
            var isSub = low.indexOf("substitution") >= 0
            if (!isGoal && !isYellow && !isRed && !isSub) continue

            var clock = (ev.clock && ev.clock.displayValue) ? ev.clock.displayValue : ""
            var teamName = (ev.team && ev.team.displayName) ? ev.team.displayName : ""
            var isHome = teamName.length > 0 && homeName.length > 0 &&
                         (teamName.toLowerCase().indexOf(homeName.toLowerCase()) >= 0 ||
                          homeName.toLowerCase().indexOf(teamName.toLowerCase()) >= 0)

            var player = ""
            if (ev.participants && ev.participants.length > 0 && ev.participants[0].athlete) {
                player = ev.participants[0].athlete.shortName || ev.participants[0].athlete.displayName || ""
            }
            if (!player && ev.shortText) {
                player = ev.shortText
            }
            if (!player) player = typeTxt

            var badge = isGoal ? "GOAL" : (isRed ? "RED" : (isYellow ? "YC" : "SUB"))
            var badgeColor = isGoal ? "#10B981" : (isRed ? "#EF4444" : (isYellow ? "#FBBF24" : "#38BDF8"))

            events.push({
                clock: clock,
                player: player,
                badge: badge,
                badgeColor: badgeColor,
                isHome: isHome
            })
        }

        // 2. Stats comparison
        var stats = []
        if (d.boxscore && d.boxscore.teams && d.boxscore.teams.length >= 2) {
            var t0 = d.boxscore.teams[0].statistics || []
            var t1 = d.boxscore.teams[1].statistics || []
            var m0 = {}, m1 = {}
            for (var a = 0; a < t0.length; a++) m0[t0[a].name] = t0[a].displayValue
            for (var b = 0; b < t1.length; b++) m1[t1[b].name] = t1[b].displayValue

            var wanted = [
                { key: "possessionPct", label: "Possession" },
                { key: "totalShots", label: "Shots" },
                { key: "shotsOnTarget", label: "On Target" },
                { key: "wonCorners", label: "Corners" },
                { key: "foulsCommitted", label: "Fouls" },
                { key: "saves", label: "Saves" }
            ]
            for (var w = 0; w < wanted.length; w++) {
                var k = wanted[w].key
                if (m0[k] !== undefined && m1[k] !== undefined) {
                    var v0 = parseFloat(m0[k]) || 0
                    var v1 = parseFloat(m1[k]) || 0
                    var tot = v0 + v1
                    stats.push({
                        label: wanted[w].label,
                        homeVal: m0[k],
                        awayVal: m1[k],
                        homeRatio: tot > 0 ? (v0 / tot) : 0.5
                    })
                }
            }
        }

        // 3. Lineups (Starters)
        var lineups = []
        var rosters = d.rosters || []
        for (var r = 0; r < rosters.length; r++) {
            var rTeam = rosters[r].team ? (rosters[r].team.shortDisplayName || rosters[r].team.displayName) : ("Team " + (r + 1))
            var players = []
            var rList = rosters[r].roster || []
            for (var p = 0; p < rList.length; p++) {
                if (rList[p].starter) {
                    var ath = rList[p].athlete || {}
                    players.push({
                        jersey: rList[p].jersey || "",
                        name: ath.shortName || ath.displayName || ""
                    })
                }
            }
            if (players.length > 0) {
                lineups.push({ team: rTeam, players: players })
            }
        }

        onSuccess({ events: events, stats: stats, lineups: lineups })
    }, onError)
}
