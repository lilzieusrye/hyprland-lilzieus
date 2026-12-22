pragma Singleton
// ~/.config/quickshell/WeatherState.qml
// Shared weather provider for Bar.qml, CalendarWeather.qml, and Lock.qml.
// Reads weatherEnabled / weatherCity / weatherF from state/bar-state.json, caches forecasts at
// ~/.cache/lilzieus/weather-panel.json, uses HTTPS ipwho.is only when weatherEnabled && weatherCity == "".
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: ws

    property string state: "loading"          // loading | ok | error | disabled
    readonly property bool ok: enabled && state === "ok"
    property real tempC: 0
    property real feelsC: 0
    property int humidity: 0
    property real windKmh: 0
    property int rainPct: 0
    property int code: 0
    property bool isDay: true
    property var hourly: []                   // [{ h, t, code, day }] (8 entries, 2h apart)

    property real lat: 0
    property real lon: 0
    property string loc: ""
    property bool haveGeo: false
    property string geoCity: ""
    property real fetchedAt: 0
    property bool ready: false

    // Shared preferences from bar-state.json
    property bool enabled: true
    property bool useF: false
    property string city: ""

    readonly property var wxNames: ({
        0: "Clear sky", 1: "Mainly clear", 2: "Partly cloudy", 3: "Overcast",
        45: "Fog", 48: "Fog", 51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle",
        56: "Freezing drizzle", 57: "Freezing drizzle", 61: "Light rain", 63: "Rain", 65: "Heavy rain",
        66: "Freezing rain", 67: "Freezing rain", 71: "Light snow", 73: "Snow", 75: "Heavy snow",
        77: "Snow grains", 80: "Rain showers", 81: "Rain showers", 82: "Heavy showers",
        85: "Snow showers", 86: "Snow showers", 95: "Thunderstorm", 96: "Thunderstorm", 99: "Thunderstorm"
    })

    readonly property string condText: condFor(code, isDay)
    readonly property string windText: Math.round(useF ? windKmh * 0.621371 : windKmh) + (useF ? " mph" : " km/h")

    function condFor(c, day) {
        if (c === 0) return day ? "Sunny" : "Clear"
        if (c === 1) return day ? "Mostly sunny" : "Mostly clear"
        if (c === 3) return "Cloudy"
        return wxNames[c] ?? ""
    }

    function glyphFor(c, day) {
        if (c === 0 || c === 1) return day ? "clear_day" : "clear_night"
        if (c === 2) return day ? "partly_cloudy_day" : "partly_cloudy_night"
        if (c === 3) return "cloud"
        if (c === 45 || c === 48) return "foggy"
        if (c >= 95) return "thunderstorm"
        if (c === 56 || c === 57 || c === 66 || c === 67) return "weather_snowy"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "weather_snowy"
        return "rainy"
    }

    function nerdGlyphFor(c, day) {
        if (c === 0 || c === 1) return day ? "\uDB81\uDD99" : "\uDB81\uDD94"
        if (c === 2) return day ? "\uDB81\uDD95" : "\uDB83\uDF31"
        if (c === 3) return "\uDB81\uDD90"
        if (c === 45 || c === 48) return "\uDB81\uDD91"
        if (c >= 95) return "\uDB81\uDE7E"
        if (c === 56 || c === 57 || c === 66 || c === 67) return "\uDB81\uDE7F"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "\uDB81\uDD98"
        if (c === 65 || c === 82) return "\uDB81\uDD96"
        return "\uDB81\uDD97"
    }

    function fmtTemp(c, showSymbol) {
        const sym = (showSymbol === undefined) ? true : showSymbol
        return Math.round(useF ? c * 9 / 5 + 32 : c) + (sym ? "°" : "")
    }

    function fmtDeg(c) {
        return Math.round(useF ? c * 9 / 5 + 32 : c) + "°" + (useF ? "F" : "C")
    }

    function syncPrefs(nextCity, nextUseF) {
        const cleanCity = String(nextCity ?? "").trim()
        const cityChanged = cleanCity !== city
        city = cleanCity
        if (typeof nextUseF === "boolean") useF = nextUseF
        if (cityChanged) {
            haveGeo = false
            recheckTimer.restart()
        }
    }

    function readBarPrefs() {
        try {
            const j = JSON.parse(barFile.text())
            const nextEnabled = j.weatherEnabled !== false
            enabled = nextEnabled
            if (typeof j.weatherF === "boolean") useF = j.weatherF
            if (typeof j.weatherCity === "string") {
                const next = j.weatherCity.trim()
                if (next !== city) {
                    city = next
                    haveGeo = false
                }
            }
            if (!enabled) {
                state = "disabled"
            } else if (state === "disabled") {
                state = "loading"
                readCache()
            }
        } catch (e) {}
    }

    function readCache() {
        try {
            const o = JSON.parse(cacheFile.text())
            if (!o || typeof o.at !== "number") return
            if (Date.now() - o.at > 6 * 3600 * 1000) return
            fetchedAt = o.at
            geoCity = String(o.city ?? "").trim()
            haveGeo = typeof o.lat === "number" && typeof o.lon === "number"
            lat = o.lat ?? 0
            lon = o.lon ?? 0
            loc = String(o.loc ?? "")
            tempC = o.tempC ?? 0
            feelsC = o.feelsC ?? o.tempC ?? 0
            humidity = o.humidity ?? 0
            windKmh = o.windKmh ?? 0
            rainPct = o.rainPct ?? 0
            code = o.code ?? 0
            isDay = o.isDay === true
            hourly = Array.isArray(o.hourly) ? o.hourly : []
            state = "ok"
        } catch (e) {}
    }

    function saveCache() {
        try {
            cacheFile.setText(JSON.stringify({
                at: fetchedAt, city: geoCity, lat: lat, lon: lon, loc: loc,
                tempC: tempC, feelsC: feelsC, humidity: humidity, windKmh: windKmh,
                rainPct: rainPct, code: code, isDay: isDay, hourly: hourly
            }))
        } catch (e) {}
    }

    function applyForecast(j) {
        const c = j.current
        const h = j.hourly
        const key = String(c.time).slice(0, 13)
        let i0 = 0
        for (let i = 0; i < h.time.length; i++) {
            if (String(h.time[i]).slice(0, 13) >= key) { i0 = i; break }
        }
        const out = []
        for (let i = i0; i < h.time.length && out.length < 8; i += 2) {
            out.push({
                h: parseInt(String(h.time[i]).slice(11, 13)),
                t: h.temperature_2m[i],
                code: h.weather_code[i],
                day: h.is_day[i] === 1
            })
        }
        tempC = c.temperature_2m
        feelsC = c.apparent_temperature
        humidity = Math.round(c.relative_humidity_2m)
        windKmh = c.wind_speed_10m
        code = c.weather_code
        isDay = c.is_day === 1
        rainPct = Math.round(h.precipitation_probability[i0] ?? 0)
        hourly = out
        fetchedAt = Date.now()
        state = "ok"
    }

    function refresh() {
        if (!enabled) { state = "disabled"; return }
        if (geoProc.running || wxProc.running) return
        if (geoCity !== city) haveGeo = false
        if (haveGeo) wxProc.running = true
        else geoProc.running = true
    }

    function maybeRefresh(maxAgeMs) {
        if (!ready) return
        if (!enabled) { state = "disabled"; return }
        const ttl = (maxAgeMs === undefined) ? 600000 : maxAgeMs
        if (geoCity !== city) haveGeo = false
        const fresh = ok && geoCity === city && hourly.length > 0 && (Date.now() - fetchedAt) < ttl
        if (!fresh) refresh()
    }

    Component.onCompleted: {
        readBarPrefs()
        if (enabled) readCache()
        else state = "disabled"
        ready = true
        if (enabled) maybeRefresh(600000)
    }

    property FileView barFile: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/state/bar-state.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            ws.readBarPrefs()
            if (ws.ready) ws.maybeRefresh(600000)
        }
    }

    property FileView cacheFile: FileView {
        path: Quickshell.env("HOME") + "/.cache/lilzieus/weather-panel.json"
        blockLoading: true
        printErrors: false
    }

    property Process geoProc: Process {
        command: ws.city === ""
            ? ["curl", "-sf", "-m", "10", "https://ipwho.is/?fields=success,city,region,latitude,longitude"]
            : ["curl", "-sf", "-m", "10",
               "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(ws.city)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!ws.enabled) return
                try {
                    const j = JSON.parse(text)
                    if (ws.city === "" && j.success === false) throw new Error("ipwho failed")
                    const r = ws.city === "" ? j : j.results[0]
                    ws.lat = Number(r.latitude ?? r.lat)
                    ws.lon = Number(r.longitude ?? r.lon)
                    if (isNaN(ws.lat) || isNaN(ws.lon)) throw new Error("invalid coords")
                    ws.loc = ws.city === "" ? (r.city || r.region || "") : (r.name || ws.city)
                    ws.geoCity = ws.city
                    ws.haveGeo = true
                    ws.wxProc.running = true
                } catch (e) {
                    if (!ws.ok) ws.state = "error"
                }
            }
        }
    }

    property Process wxProc: Process {
        command: ["curl", "-sf", "-m", "15",
                  "https://api.open-meteo.com/v1/forecast?latitude=" + ws.lat + "&longitude=" + ws.lon
                  + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
                  + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
                  + "&forecast_days=2&timezone=auto"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!ws.enabled) return
                try {
                    ws.applyForecast(JSON.parse(text))
                    ws.saveCache()
                } catch (e) {
                    if (!ws.ok) ws.state = "error"
                }
            }
        }
    }

    property Timer recheckTimer: Timer {
        interval: 800
        onTriggered: ws.refresh()
    }
}
