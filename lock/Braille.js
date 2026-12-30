.pragma library
.import "Cells.js" as Cells

const {sin, cos, sqrt, abs, min, max, floor, round} = Math
const {tau, noise, wrap} = Cells
const bits = [1, 8, 2, 16, 4, 32, 64, 128]
const dotHeight = Cells.aspect/2

// Eight addressable dots in one Unicode Braille character. Coordinates below
// are relative to the center, in dot units, with a circular projection.
function paper(g) {
    const radius = min(g.cx * 2, g.cy * 4 * dotHeight)
    function dot(x, y, ink) {
        const u = round(g.w + x), v = round(2*g.h + y/dotHeight)
        if (u < 0 || v < 0 || u >= g.w*2 || v >= g.h*4) return
        const index = (v >> 2) * g.w + (u >> 1)
        const code = g.chars[index] === " " ? 0x2800 : g.chars[index].charCodeAt(0)
        g.chars[index] = String.fromCharCode(code | bits[(v & 3)*2 + (u & 1)])
        g.inks[index] = code === 0x2800 ? ink : max(g.inks[index], ink)
    }
    function stroke(x, y, x2, y2, ink) {
        const length = max(1, Math.ceil(Math.hypot(x2-x, (y2-y)/dotHeight)))
        for (let i = 0; i <= length; ++i)
            dot(x + (x2-x)*i/length, y + (y2-y)*i/length, ink)
    }
    function ring(x, y, r, ink) {
        const steps = Math.ceil(tau*r/dotHeight)
        for (let i = 0; i < steps; ++i) dot(x + r*cos(i*tau/steps), y + r*sin(i*tau/steps), ink)
    }
    return {radius, dot, stroke, ring}
}

function jelly(g, t) {
    const p = paper(g)
    const r = p.radius * (0.45 + 0.05*sin(t*3))
    const y = -r*0.6 + 5*cos(t*3)
    for (let i = 0; i <= 12; ++i) {
        const k = i/6 - 1
        for (let a = 0; a < 1.58; a += 0.025)
            p.dot(k*r*sin(a), y - r*cos(a) + 2*sin(k*18)*sin(a), i % 6 ? 3 : 7)
        for (let j = 0; j < 1.95*r; ++j) {
            const wave = j/r * sin(j/7 - t*3 + i/3)
            p.dot(k*r*cos(j/r*0.45) + 4*wave, y+j, j > r ? 2 : 5)
        }
    }
    for (let x = -r; x <= r; ++x) p.dot(x, y + 2*sin(18*x/r), 7)
}

function orrery(g, t) {
    const p = paper(g)
    p.ring(0, 0, p.radius/8, 7)
    for (let i = 1; i <= 5; ++i) {
        const r = p.radius * (0.1 + i*0.16)
        const a = (t*3 + i*11) / Math.pow(i, 1.4)
        p.ring(0, 0, r, 1)
        p.ring(r*cos(a), r*sin(a), 2 + i/2, 6)
        for (let j = 0; j < 40; ++j)
            p.dot(r*cos(a-j/35), r*sin(a-j/35), 6 - floor(j/8))
        if (i === 4) p.ring(r*cos(a)+9*cos(t*4), r*sin(a)+9*sin(t*4), 1.5, 7)
    }
}

function corona(g, t) {
    const p = paper(g)
    const radius = p.radius * 0.47
    for (let i = 0; i < 360; ++i) {
        const a = tau*i/360
        const r = radius + 2*sin(9*a+t*4) + sin(22*a-t)
        const length = (0.03 + noise(i)*0.55) * (1 + sin(a*13+t*3)) * radius
        p.stroke(r*cos(a), r*sin(a), (r+length)*cos(a), (r+length)*sin(a), i%3 ? 3 : 6)
        p.dot((r-3)*cos(a), (r-3)*sin(a), 7)
    }
}

function butterfly(g, t) {
    const p = paper(g)
    const flap = 0.62 + 0.30*cos(t*5)
    for (const side of [-1, 1]) {
        p.stroke(0, -9, side*8, -21, 6)
        p.stroke(side, -10, 0, 15, 7)
        for (let i = 0; i < 230; ++i) {
            const a = Math.PI * i/230
            const length = p.radius * (0.76 - 0.34*cos(4*a) + 0.16*cos(a))
            for (const k of [0.42, 0.78, 0.94, 1]) {
                const x = side * k * length * flap * sin(a) * 1.35
                const y = -k * length * cos(a)
                p.dot(x, y, k === 1 ? 7 : 3)
                if (i%17 === 0 && k === 1) p.stroke(0, 0, x, y, 2)
            }
        }
    }
}

function manta(g, t) {
    const p = paper(g)
    for (let i = -90; i <= 90; ++i) {
        const u = i/90
        const wave = sin(3*t - abs(u)*3) * u*u
        const x = u*p.radius*1.3
        const y = (0.48*wave + 0.34*abs(u) - 0.46)*p.radius
        for (let j = 0; j < 8; ++j)
            p.dot(x, y + j*0.11*p.radius*(1-abs(u))**2, j === 0 || j === 7 ? 7 : 2)
    }
    for (let i = 0; i < 0.86*p.radius; ++i)
        p.dot(sin(i/10-t*3)*i/4, p.radius*0.3+i, 5)
}

function flock(g, t) {
    const p = paper(g)
    for (let i = 0; i < 420; ++i) {
        const u = noise(i) * tau + t*0.8
        const size = 0.4 + 0.6*noise(i+470)
        const x = p.radius * (1.06*cos(u) + 0.5*size*sin(3*u + t/2))
        const y = p.radius * size * (0.58*sin(u*2) + 0.27*cos(t*1.7+u*3))
        p.dot(x, y, 2 + i%5)
        p.dot(x+1, y+sin(t*8+i), 3)
    }
}

function hourglass(g, t) {
    const p = paper(g)
    const h = floor(p.radius * 0.77)
    const progress = wrap(t/6, 1)
    const angle = Math.PI * Cells.clamp((progress-0.86)/0.14)
    const sand = min(1, progress/0.86)
    function point(x, y, ink) { p.dot(x*cos(angle) - y*sin(angle), y*cos(angle) + x*sin(angle), ink) }
    for (let y = -h; y <= h; ++y) {
        const w = abs(y)*0.65+1
        point(w, y, 7)
        point(-w, y, 7)
        for (let x = -floor(w); x <= w; ++x) {
            if (abs(y) === h) point(x, y, 7)
            else if ((y < 0 && -y/h < sqrt(1-sand)) || (y > 0 && y/h > sqrt(1-sand)))
                point(x, y, 2 + (x+y+2*h)%4)
        }
        if (y > 0 && sand < 1 && wrap(y-t*40, 4) < 2) point(0, y, 7)
    }
}

function fountains(g, t) {
    const p = paper(g)
    for (let i = 0; i < 190; ++i) {
        const age = wrap(t*0.55 + noise(i), 1)
        const speed = 0.5 + 0.5*noise(i+300)
        const side = i%2 ? 1 : -1
        for (let j = 0; j < 5; ++j) {
            const a = age - j*0.008
            p.dot(side*p.radius*(a*speed*1.8 - 1), p.radius*(0.8 - 6*a*(1-a)*speed), 6-j)
        }
    }
}

function globe(g, t) {
    const p = paper(g)
    for (let i = 0; i < 1800; ++i) {
        const v = 2*i/1800 - 1
        const a = i*2.39996
        const r = p.radius * (0.77 + 0.06*cos(8*v+t*3))
        const x = cos(a+t)*sqrt(1-v*v)
        const z = sin(a+t)*sqrt(1-v*v)
        if (z < 0 || sin(6*a + 3*cos(8*v)) < -0.3) continue
        p.dot(r*(0.94*x-0.34*v), r*(0.34*x+0.94*v), 2 + floor(5*z))
    }
}

function seedHead(g, t) {
    const p = paper(g)
    const x = -p.radius*0.46, y = -p.radius*0.23
    p.stroke(x, y, x-9, p.radius, 4)
    for (let i = 0; i < 80; ++i) {
        const angle = tau*noise(i)
        const r = p.radius*(0.24 + 0.20*noise(i+100))
        const drift = i%3 ? 0 : wrap(t/5 + noise(i+42), 1)
        const u = x + r*cos(angle) + drift*p.radius*2.8
        const v = y + r*sin(angle) + drift*14*sin(i+t)
        if (!drift) p.stroke(x, y, u, v, 2)
        p.stroke(u-2, v-2, u, v+1, 6)
        p.stroke(u+2, v-2, u, v+1, 6)
    }
}

function fern(g, t) {
    const p = paper(g)
    const size = p.radius*0.17
    let x = 0, y = 0
    for (let i = 0; i < 4100; ++i) {
        const n = noise(i)
        const oldX = x
        if (n < 0.01) { x = 0; y = 0.16*y }
        else if (n < 0.86) { x = 0.85*x + 0.04*y; y = -0.04*oldX + 0.85*y + 1.6 }
        else if (n < 0.93) { x = 0.2*x - 0.26*y; y = 0.23*oldX + 0.22*y + 1.6 }
        else { x = -0.15*x + 0.28*y; y = 0.26*oldX + 0.24*y + 0.44 }
        p.dot(size*(x + 0.012*y*y*sin(1.8*t-y/4)), size*(5-y), 2 + floor(y/2))
    }
}

const scenes = [jelly, orrery, corona, butterfly, manta, flock, hourglass,
                fountains, globe, seedHead, fern]
