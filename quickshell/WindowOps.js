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
