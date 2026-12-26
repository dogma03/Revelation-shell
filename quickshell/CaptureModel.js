.pragma library

// Keep just the graph edges and node labels, never device parameters or buffers.
// pw-dump --monitor emits a snapshot, then arrays of changed or deleted objects.
function merge(graph, events) {
    if (!Array.isArray(events)) return
    for (const event of events) {
        if (!Number.isInteger(event?.id)) continue
        if (event.info === null) {
            graph.delete(event.id)
            continue
        }
        const info = event.info
        if (!info) continue
        const old = graph.get(event.id)
        const type = event.type?.split(":").pop() || old?.type
        if (type !== "Node" && type !== "Link" && type !== "Client") continue
        const node = old?.type === type ? old : {type}
        if (type === "Link") {
            node.input = info["input-node-id"] ?? info.props?.["link.input.node"] ?? node.input
            node.output = info["output-node-id"] ?? info.props?.["link.output.node"] ?? node.output
        } else if (info.props) {
            const p = info.props
            node.client = p["client.id"]
            node.media = String(p["media.class"] || "")
            node.app = String(p["application.name"] || p["application.process.binary"] || "")
            node.name = String(p["node.description"] || p["node.name"] || "")
            node.hints = ["media.role","media.name","node.name","node.description","device.api",
                "factory.name","application.process.binary","application.name"].map(k => p[k] || "").join(" ").toLowerCase()
            node.monitor = p["stream.capture.sink"] === true || p["stream.capture.sink"] === "true"
        }
        node.state = info.state ?? node.state
        graph.set(event.id,node)
    }
}

function list(graph, direct) {
    const rows = new Map()
    function add(kind, name) {
        const app = String(name || "").replace(/[\u0000-\u001f]/g,"").trim().slice(0,100)
        rows.set(kind+"\n"+app,{kind,app})
    }
    for (const link of graph.values()) {
        if (link.type !== "Link" || link.state !== "active") continue
        const source = graph.get(Number(link.output)), target = graph.get(Number(link.input))
        if (!target?.media || !source?.media || target.state === "suspended" || source.state === "suspended") continue
        const app = target.app || graph.get(Number(target.client))?.app || target.name
        if (target.media === "Stream/Input/Audio" && !target.monitor && /^Audio\/(?:Source|Duplex)/.test(source.media)) {
            add("mic",app)
        } else if (target.media === "Stream/Input/Video" && /^(?:Video\/Source|Stream\/Output\/Video)/.test(source.media)) {
            const hints = source.hints+" "+(graph.get(Number(source.client))?.hints || "")
            const camera = /camera|webcam|libcamera|v4l2|video4linux/.test(hints)
            const screen = /screencast|screen.?capture|screen.?share|screen|portal|desktop|xdpw|window.?capture|wlroots/.test(hints)
            add(camera ? "camera" : screen ? "screen" : "video",app)
        }
    }
    for (const app of direct || []) if (typeof app === "string") add("camera",app)
    return Array.from(rows.values())
}
