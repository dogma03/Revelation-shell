.pragma library

function duration(ms) {
    const s = Math.max(0,Math.ceil(ms/1000))
    const two = n => String(n).padStart(2,"0")
    return (s >= 3600 ? Math.floor(s/3600) + ":" : "") + two(Math.floor(s/60)%60) + ":" + two(s%60)
}

// Accept both compact and spaced units. A bare number is minutes.
function parse(text) {
    let rest = text.trim().replace(/^(?:timer|таймер)(?=\s|$)/i,"").trim()
    if (!rest || rest.length > 160) return null
    let seconds = 0, previous = 3601
    if (/^\d+(\s|$)/.test(rest) && !/^\d+\s+[чhмmсs](?:\d|\s|$)/i.test(rest)) {
        seconds = parseInt(rest,10)*60
        rest = rest.replace(/^\d+\s*/,"")
    } else {
        while (rest) {
            const token = /^(\d+)\s*([чhмmсs])(?=\s|\d|$)/i.exec(rest)
            if (!token) break
            const scale = /[чh]/i.test(token[2]) ? 3600 : /[мm]/i.test(token[2]) ? 60 : 1
            if (scale >= previous || (+token[1] >= 60 && previous !== 3601)) return null
            previous = scale
            seconds += Number(token[1])*scale
            rest = rest.slice(token[0].length).trim()
        }
    }
    if (!seconds || seconds > 86400 || /^\d+\s*[чhмmсs](?:\s|$)/i.test(rest)) return null
    return {ms:seconds*1000, label:rest.replace(/[\x00-\x1f\x7f]/g," ").slice(0,64)}
}

function valid(rows, now) {
    if (!Array.isArray(rows)) return []
    return rows.filter(r => r && typeof r.label === "string" && r.label.length <= 64
        && Number.isSafeInteger(r.due) && r.due > now-86400000 && r.due <= now+86400000)
        .sort((a,b) => a.due-b.due).slice(0,8)
}
