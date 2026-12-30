.pragma library
.import "Cells.js" as Cells

const {sin, cos, floor, min} = Math
const {aspect, tau, wrap, noise} = Cells

function path(g, count, ink, at) {
    let last = at(0)
    for (let i = 1; i <= count; ++i) {
        const next = at(i/count)
        g.line(last[0], last[1], next[0], next[1], "", ink)
        last = next
    }
}

function spirograph(g, t) {
    const r = g.radius*0.85
    for (let i = 0; i < 3; ++i) {
        const phase = t*0.73 + i*0.25
        path(g, 220, 2+i*2, u => {
            const a = u*tau
            return [g.cx + aspect*r*(0.66*cos(3*a) + 0.34*cos(8*a+phase)),
                    g.cy + r*(0.66*sin(3*a) - 0.34*sin(8*a+phase))]
        })
    }
}

function branches(g, t) {
    function fork(x, y, a, length, depth) {
        const u = x + aspect*length*cos(a), v = y + length*sin(a)
        g.line(x,y,u,v,"",min(6, depth+1))
        if (depth > 0) {
            const wind = 0.12*sin(t*2+y/6)
            const bend = 0.49 + 0.15*cos(t*0.73+depth)
            fork(u,v,a+wind-bend,length*0.76,depth-1)
            fork(u,v,a+wind+bend,length*0.76,depth-1)
        } else g.put(u,v,"✦",5)
    }
    fork(g.cx, g.h-2, -tau/4, g.radius*0.54, 7)
}

function oscillators(g, t) {
    for (let j = 0; j < 5; ++j) {
        const phase = t*1.6-j*0.15
        path(g, g.w, 2+j, u => {
            const envelope = sin(Math.PI*u)**2
            return [u*(g.w-1), g.cy + g.radius*envelope*
                (0.52*sin(24*u-phase) + 0.34*sin(43*u+phase*2) + 0.1*cos(72*u-phase))]
        })
    }
}

function stringArt(g, t) {
    const r = 0.87*g.radius
    for (let i = 0; i < 48; ++i) {
        const a = tau*i/48, b = a*(2.5 + 1.3*sin(t/3)) + t
        g.line(g.cx+aspect*r*cos(a), g.cy+r*sin(a), g.cx+aspect*r*cos(b), g.cy+r*sin(b), "", 1+i%5)
        g.put(g.cx+aspect*r*cos(a), g.cy+r*sin(a), "•", 7)
    }
}

function pinwheels(g, t) {
    for (let i = -1; i <= 1; ++i) {
        const x = g.cx + i*g.w*0.32, y = g.cy + sin(t+i)*g.h*0.12
        const r = min(g.w/12, g.radius*0.55)
        for (let blade = 0; blade < 6; ++blade) {
            const a = blade*tau/6 + (i ? -1 : 1)*t
            const u = x + aspect*r*cos(a), v = y + r*sin(a)
            const px = x + aspect*r*0.67*cos(a+0.62), py = y + r*0.67*sin(a+0.62)
            g.line(x,y,u,v,"",3)
            g.line(u,v,px,py,"",5)
            g.line(px,py,x,y,"",2)
        }
        g.put(x,y,"⊙",7)
    }
}

function unfolding(g, t) {
    for (let i = 0; i < 13; ++i) {
        const phase = wrap(i/13+t*0.12,1)
        const r = g.radius*phase
        const tilt = 0.8*sin(t+phase*3)
        path(g, 4, 1+floor(6*phase), u => [
            g.cx+aspect*r*cos(u*tau+tilt), g.cy+r*sin(u*tau+tilt)])
    }
}

function pendulumWave(g, t) {
    for (let i = 0; i < 15; ++i) {
        const x = (i+1)*g.w/16
        const a = 0.38*sin(t*(1.7+i/10))
        const length = g.h*(0.75-i*0.026)
        const u = x + length*aspect*sin(a), v = 3 + length*cos(a)
        g.line(x,2,u,v,"",2+i%3)
        g.put(x,2,"┬",6)
        g.text(u-1,v,"(●)",7)
    }
}

function loom(g, t) {
    for (let i = 0; i < 20; ++i) {
        const f = (i+0.5)/20
        const k = (0.5 + 0.48*cos(f*3+t))*g.h
        g.line(0, k, f*g.w, g.h-1, "", 1+i%4)
        g.line(g.w-1, g.h-k, (1-f)*g.w, 0, "", 2+i%4)
    }
}

function gears(g, t) {
    const r = min(g.w/10,g.radius*0.51)
    for (let i = -1; i <= 1; ++i) {
        const x = g.cx + i*r*aspect*1.93
        const a = i ? -t + tau/24 : t
        path(g, 48, 5, u => {
            const tooth = floor(u*48)%4 < 2 ? 1.05 : 0.87
            return [x + aspect*r*tooth*cos(a+tau*u), g.cy + r*tooth*sin(a+tau*u)]
        })
        for (let j = 0; j < 5; ++j) {
            const b = a+j*tau/5
            g.line(x,g.cy,x+aspect*r*0.8*cos(b),g.cy+r*0.8*sin(b),"",3)
        }
        g.ellipse(x,g.cy,r*0.42,r*0.24,"○",7)
    }
}

function drafting(g, t) {
    const r = g.radius*0.7
    for (let i = 0; i < 7; ++i) {
        const a = tau*i/7 + t/4
        const x = g.cx+aspect*r*0.7*cos(a), y = g.cy+r*0.7*sin(a)
        const arc = 0.58 + 0.41*sin(t*1.3+i/2)
        path(g, 75, 1+i%5, u => [
            x+aspect*r*0.7*cos(a+u*arc*tau), y+r*0.7*sin(a+u*arc*tau)])
        const pen = a+arc*tau
        g.put(x+aspect*r*0.7*cos(pen), y+r*0.7*sin(pen), "◆", 7)
    }
}

function constellations(g, t) {
    g.stars(t, 100)
    const points = []
    for (let i = 0; i < 48; ++i) {
        const x = g.cx + g.cx*sin(i*7.22+t*noise(i+2)*0.48)
        const y = g.cy + g.cy*cos(i*9.75+t*noise(i)*0.61)
        for (const point of points) {
            const d = Math.hypot((point[0]-x)/aspect, point[1]-y)
            if (d < 9) g.line(x,y,point[0],point[1],"", d < 5 ? 3 : 1)
        }
        points.push([x,y])
    }
    for (const point of points) g.put(point[0],point[1],"✧",7)
}

function origami(g, t) {
    const r = g.radius*0.85
    for (let i = 0; i < 10; ++i) {
        const a = i*tau/10 + t/4
        const bend = 0.3 + sin(t*1.5)*0.35
        const tip = [g.cx + r*aspect*cos(a), g.cy + r*sin(a)]
        const fold = [g.cx + r*0.63*aspect*cos(a+bend), g.cy + r*0.63*sin(a+bend)]
        const base = [g.cx + r*0.23*aspect*cos(a+1), g.cy + r*0.23*sin(a+1)]
        g.line(tip[0],tip[1],fold[0],fold[1],"",6)
        g.line(fold[0],fold[1],base[0],base[1],"",4)
        g.line(base[0],base[1],tip[0],tip[1],"",2)
    }
}

const scenes = [spirograph, branches, oscillators, stringArt, pinwheels, unfolding,
                pendulumWave, loom, gears, drafting, constellations, origami]
