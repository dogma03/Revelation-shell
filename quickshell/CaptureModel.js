.pragma library

// Keep just the graph edges and node labels, never device parameters or buffers.
// pw-dump --monitor emits a snapshot, then arrays of changed or deleted objects.
function merge(graph, events) {
    if (!Array.isArray(events)) return false
    let changed = false
    for (const event of events) {
        if (!Number.isInteger(event?.id)) continue
        if (event.info === null) {
            if (graph.delete(event.id)) changed = true
            continue
        }
        const info = event.info
        if (!info) continue
        const old = graph.get(event.id)
        const type = event.type ? event.type.slice(event.type.lastIndexOf(":")+1) : old?.type
        if (type !== "Node" && type !== "Link" && type !== "Client") continue
        const known = old?.type === type
        const node = known ? old : {type}
        const state = info.state ?? node.state
        // Volume, format and buffer changes can arrive many times a second.
        // Only a change to the capture graph warrants another privacy check.
        if (type === "Link") {
            const input = info["input-node-id"] ?? info.props?.["link.input.node"] ?? node.input
            const output = info["output-node-id"] ?? info.props?.["link.output.node"] ?? node.output
            if (known && node.input === input && node.output === output && node.state === state) continue
            node.input = input
            node.output = output
        } else if (info.props) {
            const p = info.props
            node.client = p["client.id"]
            node.media = String(p["media.class"] || "")
            node.app = String(p["application.name"] || p["application.process.binary"] || "")
            node.name = String(p["node.description"] || p["node.name"] || "")
            node.screenRole = /^screen$/i.test(p["media.role"] || "")
            node.hints = ["media.role","media.name","node.name","node.description","device.api","application.id",
                "factory.name","application.process.binary","application.name"].map(k => p[k] || "").join(" ").toLowerCase()
            node.monitor = p["stream.capture.sink"] === true || p["stream.capture.sink"] === "true"
        } else if (known && node.state === state) continue
        node.state = state
        if (!known) graph.set(event.id,node)
        changed = true
    }
    return changed
}

// A portal source by itself can be an unconfirmed picker or a local recorder.
// Require an active link to a sharing client. Never use a mic, camera, generic
// video stream, or the application's mere presence as evidence of sharing.
function sharingClient(source, target, screenRole) {
    if (!screenRole && !/screen[. _-]?(?:cast|capture|share)|window[. _-]?capture|xdpw|xdg-desktop-portal-(?:wlr|hyprland)|gnome-shell.*screen|kwin.*screen/.test(source))
        return false
    if (/\b(?:obs(?:-studio)?|wf-recorder|kooha|ffmpeg|gpu-screen-recorder|vokoscreen|simplescreenrecorder|spectacle)\b/.test(target))
        return false
    return /webrtc|web-rtc|discord|vesktop|equibop|legcord|webcord|chrom(e|ium)|firefox|librewolf|waterfox|floorp|zen-browser|\bzen\b|brave|vivaldi|msedge|microsoft-edge|opera|browser|zoom|teams|telegram|signal-desktop|element-desktop|slack|jitsi|webex|screenshar/.test(target)
}

function list(graph, direct, sharingOnly = false) {
    const rows = new Map()
    function add(kind, name, sharing = false) {
        const app = String(name || "").replace(/[\u0000-\u001f]/g,"").trim().slice(0,100)
        const key = kind+"\n"+app
        if (!rows.get(key)?.sharing) rows.set(key,{kind,app,sharing})
    }
    for (const link of graph.values()) {
        if (link.type !== "Link" || link.state !== "active") continue
        const source = graph.get(Number(link.output)), target = graph.get(Number(link.input))
        if (sharingOnly && target?.media !== "Stream/Input/Video") continue
        if (!target?.media || !source?.media || [source,target].some(node =>
            ["suspended","idle","error"].includes(node.state))) continue
        const app = target.app || graph.get(Number(target.client))?.app || target.name
        if (target.media === "Stream/Input/Audio" && !target.monitor && /^Audio\/(?:Source|Duplex)/.test(source.media)) {
            add("mic",app)
        } else if (target.media === "Stream/Input/Video" && /^(?:Video\/Source|Stream\/Output\/Video)/.test(source.media)) {
            const hints = source.hints+" "+(graph.get(Number(source.client))?.hints || "")
            const camera = /camera|webcam|libcamera|v4l2|video4linux/.test(hints)
            const screen = /screen|portal|desktop|xdpw|window.?capture|wlroots/.test(hints)
            const targetHints = target.hints+" "+(graph.get(Number(target.client))?.hints || "")
            const sharing = !camera && screen && sharingClient(hints,targetHints,source.screenRole)
            if (!sharingOnly || sharing) add(camera ? "camera" : screen ? "screen" : "video",app,sharing)
            if (sharingOnly && sharing) break
        }
    }
    if (!sharingOnly) for (const app of direct || []) if (typeof app === "string") add("camera",app)
    return Array.from(rows.values())
}
