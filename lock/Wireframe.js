.pragma library
.import "Cells.js" as Cells

const {cos, sin, sqrt, abs, floor, min, max} = Math
const {tau, aspect} = Cells

// Rotate before projecting. Darker, dotted edges recede behind the near ones.
function camera(g, yaw, pitch, scale) {
    const cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
    function project(x, y, z) {
        const u = x*cy + z*sy
        const depth = z*cy - x*sy
        const v = y*cp - depth*sp
        const dist = y*sp + depth*cp
        const size = g.radius*scale/(1 - 0.16*dist)
        return [g.cx + u*size*aspect, g.cy + v*size, dist]
    }
    function edge(a, b, highlight) {
        const z = (a[2]+b[2])/2
        const ink = highlight ? 7 : max(1, min(6, floor(4 + z*2)))
        g.line(a[0], a[1], b[0], b[1], z < -0.24 && !highlight ? "·" : "", ink)
    }
    function mesh(cols, rows, surface) {
        let previous = []
        for (let j = 0; j <= rows; ++j) {
            const current = []
            for (let i = 0; i <= cols; ++i) {
                const p = surface(i/cols, j/rows)
                if (i) edge(current[i-1], p)
                if (j) edge(previous[i], p)
                current.push(p)
            }
            previous = current
        }
    }
    return {project, edge, mesh}
}

function torus(g, t) {
    const c = camera(g, t*0.25, 0.75 + 0.62*sin(t), 0.71)
    c.mesh(24, 10, (u, v) => {
        const r = 0.88 + 0.34*cos(v*tau)
        return c.project(r*cos(u*tau), 0.34*sin(v*tau), r*sin(u*tau))
    })
}

function crystals(g, t) {
    for (let i = 0; i < 3; ++i) {
        const c = camera(g, t*(i%2 ? -1 : 1) + i, sin(t*0.6+i)*0.64, 0.86 - i*0.26)
        const top = c.project(0, -1, 0), bottom = c.project(0, 1, 0)
        for (let side = 0; side < 4; ++side) {
            const a = side*tau/4
            const p = c.project(cos(a), 0, sin(a))
            c.edge(p, top)
            c.edge(p, bottom)
            c.edge(p, c.project(-sin(a), 0, cos(a)))
            g.put(p[0], p[1], "◆", 7)
        }
    }
}

function icosahedron(g, t) {
    const c = camera(g, t*0.7, t*0.45, 0.44)
    const phi = (1+sqrt(5))/2
    const vertices = []
    for (const a of [-1, 1])
        for (const b of [-phi, phi]) vertices.push([a,b,0], [0,a,b], [b,0,a])
    const points = vertices.map(v => c.project(v[0], v[1], v[2]))
    for (let i = 0; i < vertices.length; ++i) {
        for (let j = 0; j < i; ++j) {
            const a = vertices[i], b = vertices[j]
            if (Math.hypot(a[0]-b[0], a[1]-b[1], a[2]-b[2]) < 2.01)
                c.edge(points[i], points[j])
        }
    }
    for (const p of points) g.put(p[0], p[1], "◇", 7)
}

function tesseract(g, t) {
    const c = camera(g, t*0.36, t*0.47, 0.36)
    const points = []
    for (let i = 0; i < 16; ++i) {
        const x = i & 1 ? 1 : -1, y = i & 2 ? 1 : -1
        const z = i & 4 ? 1 : -1, w = i & 8 ? 1 : -1
        const k = 1/(1-(w*cos(t)-x*sin(t))*0.32)
        const p = c.project(k*(x*cos(t)+w*sin(t)), y*k, z*k)
        points.push(p)
        for (const bit of [1,2,4,8])
            if (i & bit) c.edge(p, points[i ^ bit], bit === 8)
    }
}

function meridians(g, t) {
    const c = camera(g, t*0.65, 0.42*sin(t), 0.84)
    c.mesh(16, 12, (u, v) => {
        const a = tau*u + 0.48*sin(v*tau+t)
        return c.project(cos(a)*sin(v*Math.PI), cos(v*Math.PI), sin(a)*sin(v*Math.PI))
    })
}

function mobius(g, t) {
    const c = camera(g, -t*0.66, 0.66+0.22*cos(t), 0.69)
    c.mesh(42, 4, (u, v) => {
        const offset = (v-0.5)*0.8, a = u*tau
        const r = 0.9 + offset*cos(a/2)
        return c.project(r*cos(a), offset*sin(a/2), r*sin(a))
    })
}

function gyroscope(g, t) {
    for (let ring = 0; ring < 5; ++ring) {
        const c = camera(g, ring*1.27+t*0.51, ring+t*(1-ring*0.29), 0.87 - ring*0.15)
        let last = c.project(1,0,0)
        for (let i = 1; i <= 80; ++i) {
            const a = tau*i/80
            const p = c.project(cos(a),sin(a),0)
            c.edge(last,p)
            if (i%20 === 0) g.put(p[0], p[1], "■", 7)
            last = p
        }
    }
}

function coolingTower(g, t) {
    const c = camera(g, t*0.5, 0.32*sin(t*0.7), 0.73)
    const waist = 0.16 + 0.24*(1+sin(1.7*t))
    c.mesh(20, 12, (u, v) => {
        const y = 2*v-1
        const r = sqrt(waist*waist + 0.72*y*y)
        const a = tau*u + y*sin(t)
        return c.project(r*cos(a), y, r*sin(a))
    })
}

function membrane(g, t) {
    const c = camera(g, 0.36*sin(t/2), 0.54, 0.82)
    c.mesh(24, 15, (u, v) => {
        const x = 3*u-1.5, z = 2*v-1
        const d = Math.hypot(x-0.45*cos(t), z-0.35*sin(t))
        return c.project(x, 0.35*cos(8*d-t*4)/(1+d), z)
    })
}

function canyon(g, t) {
    const c = camera(g, 0.13*sin(t*0.7), 0.33, 0.72)
    c.mesh(28, 20, (u, v) => {
        const z = 3*v-1.5
        const x = (u-0.5)*4
        const bank = abs(x+0.28*sin(3*z-t*2))
        const cliff = min(1, max(0, (bank-0.5)*1.6))
        return c.project(x, 0.6 - cliff*(0.8+0.2*sin(7*z-t*5+3*x)), z)
    })
}

function chromosome(g, t) {
    const c = camera(g, sin(0.8*t)*0.32, 0.24, 0.78)
    let prevA, prevB
    for (let i = 0; i <= 64; ++i) {
        const x = (i/32-1)*1.65, a = x*4+t*1.9
        const y = 0.52*cos(a), z = 0.52*sin(a)
        const top = c.project(x,y,z), bottom = c.project(x,-y,-z)
        if (i%3 === 0) c.edge(top,bottom)
        if (i) {
            c.edge(prevA,top,true)
            c.edge(prevB,bottom,true)
        }
        prevA = top
        prevB = bottom
    }
}

function trefoil(g, t) {
    const c = camera(g, t*0.5, t*0.34, 0.26)
    c.mesh(64, 5, (u, v) => {
        const a = tau*u, b = tau*v
        const r = 2+cos(3*a)+0.31*cos(b)
        return c.project(r*cos(2*a), r*sin(2*a), sin(3*a)+0.31*sin(b))
    })
}

const scenes = [torus, crystals, icosahedron, tesseract, meridians, mobius, gyroscope,
                coolingTower, membrane, canyon, chromosome, trefoil]
