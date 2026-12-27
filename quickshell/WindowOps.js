// Match all windows, including minimized windows and other outputs. A new
// snapshot after reconnect only establishes the baseline.
function observeApps(previous, clients, now) {
    const seen = new Set()
    const open = []
    for (const c of clients) {
        if (!c.pid && !c.app) continue
        const app = c.app.slice(0,180)
        const key = c.pid ? "pid:"+c.pid : "app:"+app
        if (seen.has(key)) continue
        seen.add(key)
        open.push({key,app,pid:c.pid})
    }
    const closed = []
    for (const c of previous?.open || []) {
        if (!seen.has(c.key)) closed.push({key:c.key,app:c.app,pid:c.pid,at:now})
    }
    for (const c of previous?.closed || []) {
        if (!seen.has(c.key) && c.at <= now && now-c.at < 21600000) closed.push(c)
    }
    return {open,closed:closed.slice(0,128)}
}

function clients(data) {
    const list = Array.isArray(data) ? data : data.clients
    if (!Array.isArray(list)) throw new Error("missing clients")
    return list.filter(c => c && Number.isSafeInteger(c.id) && c.id >= 0 && typeof c.monitor === "string")
        .map(c => ({
            id: c.id, app: String(c.appid || c.app_id || ""), title: String(c.title || ""),
            output: c.monitor, tags: Array.isArray(c.tags) ? c.tags.map(Number) : [],
            x: Number(c.x), y: Number(c.y), w: Number(c.width), h: Number(c.height),
            pid: Number.isSafeInteger(c.pid) && c.pid > 0 ? c.pid : 0,
            focused: !!c.is_focused, floating: !!c.is_floating, full: !!c.is_fullscreen,
            visibilityKnown: c.is_visible === true || c.is_visible === 1 || !!c.is_focused,
            scratch: !!(c.is_scratchpad || c.is_namedscratchpad || c.is_swallowedby),
            visible: c.is_visible !== false && c.is_visible !== 0 && !c.is_minimized && !c.is_swallowedby
        }))
}

function under(list, output, x, y) {
    let match = null, score = -1
    for (const c of list) {
        if (!c.visible || c.output !== output || !(c.w > 0 && c.h > 0)
            || !(x >= c.x && y >= c.y && x < c.x+c.w && y < c.y+c.h)) continue
        const rank = (c.full ? 8 : c.floating ? 4 : 0) + (c.focused ? 2 : 0)
        if (rank > score) { match = c; score = rank }
    }
    return match
}

// Build one targeted dispatch. No intermediate focus change or commands
// executed on whichever window happens to be selected at drop time.
function command(client, output, tag) {
    if (client && (!Number.isSafeInteger(client.id) || client.id < 0)) return []
    const target = client ? ["client,"+client.id] : []
    if (!output && client) return ["mmsg","dispatch","focusid"].concat(target)
    if (!/^[a-zA-Z0-9_.-]+$/.test(output) || !Number.isInteger(tag) || tag < 1 || tag > 9) return []
    const action = !client ? "viewcrossmon,"+tag+","+output
        : client.output === output ? "tagsilent,"+tag : "tagcrossmon,"+tag+","+output
    return ["mmsg","dispatch",action].concat(target)
}

// A rule gets exactly one chance per newly mapped client. During initial sync
// and reconnect, even clients without an app ID are treated as existing.
function route(previous, list, rules, outputs) {
    const seen = new Map(), commands = []
    for (const c of list) {
        const fresh = previous !== null && previous.get(c.id) !== true && !c.scratch
        seen.set(c.id, !fresh || !!(c.app && c.output))
        if (!fresh || !c.app || !c.output) continue
        const rule = rules.find(r => r.app === c.app)
        if (!rule) continue
        const target = rule.output && outputs.includes(rule.output) ? rule.output : c.output
        if (c.output === target && c.tags.length === 1 && c.tags[0] === rule.tag) continue
        const cmd = command(c, target, rule.tag)
        if (cmd.length) commands.push(cmd)
    }
    return {seen,commands}
}

// Check the union, not the sum, of client rectangles in global logical pixels.
// Expand by a small tiling gap. Never infer coverage from an unseen workspace.
function covered(screen, list, top, bottom, gap = 10) {
    const x0 = screen.x, x1 = x0+screen.width
    const y0 = screen.y+top, y1 = screen.y+screen.height-bottom
    if (!(x1 > x0 && y1 > y0)) return false
    const rects = [], edges = [x0,x1]
    for (const c of list) {
        if (c.output !== screen.name || !c.visible || !c.visibilityKnown) continue
        if (c.full) return true
        if (!(c.w > 0 && c.h > 0)) continue
        const l = Math.max(x0,c.x-gap), r = Math.min(x1,c.x+c.w+gap)
        const t = Math.max(y0,c.y-gap), b = Math.min(y1,c.y+c.h+gap)
        if (!(r > l && b > t)) continue
        if (l === x0 && r === x1 && t === y0 && b === y1) return true
        rects.push({l,r,t,b})
        edges.push(l,r)
    }
    if (!rects.length) return false
    edges.sort((a,b) => a-b)
    rects.sort((a,b) => a.t-b.t)
    for (let i=1; i<edges.length; ++i) {
        if (edges[i] === edges[i-1]) continue
        let end = y0
        for (const rect of rects) {
            if (rect.l >= edges[i] || rect.r <= edges[i-1]) continue
            if (rect.t > end) return false
            end = Math.max(end,rect.b)
            if (end >= y1) break
        }
        if (end < y1) return false
    }
    return true
}
