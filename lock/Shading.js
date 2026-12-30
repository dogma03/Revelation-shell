.pragma library
.import "Cells.js" as Cells

const {sin, cos, sqrt, abs, min, max, exp, atan2, floor} = Math
const {aspect, tau, wrap} = Cells
const tones = " .,:;irsXA253hMHGS#9B&@"

// An orthographic height field gives one visible sample per cell. Estimate its
// normal from adjacent samples so silhouettes do not need a separate mesh.
function relief(g, t, surface) {
    const lightX = cos(t)*0.75, lightY = sin(t)*0.42-0.4
    const dx = 1/(g.radius*aspect), dy = 1/g.radius
    const stride = g.w+2
    if (!g.depth) g.depth = new Float32Array(stride*(g.h+2))
    const depth = g.depth
    for (let y = -1; y <= g.h; ++y) {
        for (let x = -1; x <= g.w; ++x)
            depth[(y+1)*stride+x+1] = surface((x-g.cx)*dx, (y-g.cy)*dy)
    }
    for (let y = 0; y < g.h; ++y) {
        for (let x = 0; x < g.w; ++x) {
            const i = (y+1)*stride+x+1
            const z = depth[i]
            if (!Number.isFinite(z)) continue
            const nx = (depth[i-1]-depth[i+1])/(2*dx)
            const ny = (depth[i-stride]-depth[i+stride])/(2*dy)
            if (!Number.isFinite(nx+ny)) {
                g.put(x,y,"·",3)
                continue
            }
            const normal = 1/sqrt(1+nx*nx+ny*ny)
            const lit = (lightX*nx+lightY*ny+0.53)*normal
            const rim = (1-normal)**2
            const gloss = max(0,(0.45*lightX*nx + 0.45*lightY*ny + 0.91)*normal)**12
            g.shade(x,y,0.23 + 0.53*lit + 0.27*rim + 0.28*gloss,tones)
        }
    }
}

function moon(g,t) {
    g.stars(t,115)
    const craters = [[-0.35,-0.2,0.16],[0.23,0.38,0.19],[0.36,-0.4,0.11],[-0.14,0.54,0.08],[0.49,0.1,0.07]]
    const shift = 0.16*sin(t/2)
    relief(g,t*0.6,(x,y) => {
        const depth = 0.65-x*x-y*y
        if (depth < 0) return NaN
        let z = sqrt(depth)
        for (const crater of craters) {
            const a = x-crater[0]-shift
            if (abs(a) >= crater[2]) continue
            const b = y-crater[1]
            const d = (a*a+b*b)/(crater[2]**2)
            if (d < 1) z -= crater[2]*(1-d)**2
        }
        return z
    })
}

function porcelain(g,t) {
    relief(g,t*0.9,(x,y) => {
        if (abs(y) > 0.85) return NaN
        const radius = 0.4 + 0.19*cos(5*y-1.4) + 0.07*cos(9*y)
        return sqrt(radius*radius - x*x) + 0.022*sin(24*y+t)
    })
}

function rollingRing(g,t) {
    const a = t*0.53
    relief(g,t,(x,y) => {
        const u = x*cos(a)+y*sin(a)
        const v = (y*cos(a)-x*sin(a))*(1.3+0.32*sin(t*1.2))
        const d = Math.hypot(u,v) - 0.62
        return sqrt(0.055-d*d)+v*0.3
    })
}

function pleats(g,t) {
    relief(g,t/2,(x,y) => {
        const u = 8*x + 1.6*sin(3*y+t) + 0.35*sin(7*y-t)
        return 0.29*cos(u+t) + 0.13*sin(2*u+t)
    })
}

function beacon(g,t) {
    relief(g,t*1.7,(x,y) => {
        if (abs(y) > 0.77) return NaN
        const r = (y+0.84)*0.46
        const z = sqrt(r*r - x*x)
        return z + 0.05*sin(5*atan2(x,z)+10*y+t*4)
    })
}

function facets(g,t) {
    const a = cos(t/2), b = sin(t/2)
    relief(g,t,(x,y) => {
        const u = x*a-y*b, v = y*a+x*b
        const d = max(abs(u),abs(v),0.7*(abs(u)+abs(v)))
        if (d > 0.8) return NaN
        return min(0.36,0.8-d) + 0.13*abs(u+v)
    })
}

function columns(g,t) {
    relief(g,t,(x,y) => {
        const u = x+0.12*sin(t*1.8+y*3)
        const index = floor((u+0.26)/0.52)
        const r = 0.17 + 0.062*sin(5*y+t*2+index)
        if (abs(index) > 2 || abs(y) > 0.81+0.08*cos(t+index)) return NaN
        return sqrt(r*r-(u-index*0.52)**2)
    })
}

function hotMetal(g,t) {
    relief(g,t/2,(x,y) => {
        const d1 = (x-0.64*cos(t))**2+(y-0.31*sin(t*2))**2
        const d2 = (x+0.64*cos(t))**2+(y+0.31*sin(t*2))**2
        return sqrt(0.16 + 0.16*Math.log(exp(-6*d1)+exp(-6*d2)))
    })
}

function shell(g,t) {
    relief(g,t*0.61,(x,y) => {
        const r = Math.hypot(x,y)
        if (r > 0.88) return NaN
        const a = atan2(y,x) - t
        const rib = wrap(r*4.1-a/tau,1)
        return sqrt(0.79-r*r)*0.52 + 0.15*sqrt(rib*(1-rib)) + 0.022*r*cos(34*a)
    })
}

function pillows(g,t) {
    relief(g,t/2,(x,y) => {
        const u = x*2.4+t*0.4, v = y*2.4
        const k = 0.18+0.09*sin(t*2+floor(u)+floor(v))
        return k*sqrt(abs(sin(u*Math.PI)*sin(v*Math.PI)))
    })
}

function crater(g,t) {
    const cx = 0.24*cos(t), cy = 0.2*sin(t*2)
    relief(g,t*0.7,(x,y) => {
        const r = Math.hypot(x-cx,y-cy)
        return 0.24*sin(19*r-t*4)*exp(-1.65*r) - 0.71*exp(-9*r*r)
    })
}

function pinwheel(g,t) {
    relief(g,t*0.4,(x,y) => {
        const r = Math.hypot(x,y)
        const a = atan2(y,x)+t*0.76+r*0.8
        const w = 0.7+0.2*cos(a*6)
        if (r > w) return NaN
        return 0.52*sqrt(w*w-r*r)+0.1*sin(a*6)*r
    })
}

const scenes = [moon, porcelain, rollingRing, pleats, beacon, facets, columns, hotMetal,
                shell, pillows, crater, pinwheel]
