// Use the actual charge ceiling, and never predict charging while paused.
function chargeTime(state, percent, target, energy, full, watts) {
    if (state !== "Charging" || !(percent >= 0 && percent < target && target <= 100)
            || !(watts > 0 && full > 0 && energy >= 0 && energy <= full)) return -1
    const delta = full*target/100 - energy
    if (!(delta > 0)) return -1
    const time = 60*delta/watts
    return Number.isFinite(time) && time <= 1440 ? Math.max(1,Math.round(time)) : -1
}

// Use the same smoothed runtime as the battery panel. Work in local calendar
// days so that a target across a daylight-saving change still means local time.
function forecast(now, time, minutes, percent) {
    if (!Number.isFinite(now) || !Number.isFinite(minutes) || !(minutes >= 0)
            || !(percent >= 0 && percent <= 100) || !/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(time)) return null
    const target = new Date(now)
    const parts = time.split(":").map(Number)
    target.setHours(parts[0],parts[1],0,0)
    const tomorrow = target.getTime() < Math.floor(now/60000)*60000
    if (tomorrow) target.setDate(target.getDate()+1)
    const duration = Math.max(0,(target.getTime()-now)/60000)
    const left = Math.floor(minutes-duration)
    return {tomorrow, left, percent: minutes > 0 ? Math.max(0,Math.round(percent*(1-duration/minutes))) : 0}
}

// Hardware port names are independent of the desktop language. Do not assume
// every Bluetooth speaker is a headset when an explicit speaker port exists.
function headphones(output) {
    if (!output) return false
    const port = String(output.port || "").toLowerCase()
    if (/speaker|hdmi|lineout|line-out/.test(port)) return false
    const headset = /headphone|headset|earphone|earbud|airpods|наушник|гарнитур/i
    if (headset.test(port)) return true
    const device = (output.sink || "") + " " + (output.label || "")
    if (/speaker|динамик|колонк/i.test(device)) return false
    return headset.test(device) || /^bluez_(output|sink)\./i.test(output.sink || "")
}

function lostHeadphones(last, outputs) {
    if (!headphones(last)) return false
    const selected = outputs.find(o => o.selected)
    if (selected) return !headphones(selected)
    return !outputs.some(o => o.sink === last.sink && o.port === last.port)
}
