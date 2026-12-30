.pragma library
.import "Cells.js" as Cells

const {sin, cos, atan2, abs, min, sqrt, floor, exp, round} = Math
const {tau, aspect, noise, wrap, clamp} = Cells

// Sample at cell centers in a common square coordinate system. The ordered
// threshold map turns continuous tones into a moving field of printed dots.
const bayer = [0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5]
function dither(g, sample) {
    for (let y = 0; y < g.h; ++y) {
        const v = (y-g.cy)/g.radius
        for (let x = 0; x < g.w; ++x) {
            const u = (x-g.cx)/(g.radius*aspect)
            const value = clamp(sample(u,v))
            const threshold = (bayer[(y%4)*4 + x%4]+0.5)/16
            if (value > threshold)
                g.put(x,y,value > 0.82 ? "█" : value > 0.48 ? "▪" : "·",1+round(6*value))
        }
    }
}

function lake(g,t) {
    const moonX = sin(t*0.42)*0.57
    dither(g, (x,y) => {
        const water = y > 0.22
        const u = water ? x + 0.08*sin(48*y+t*3) : x
        const v = water ? 0.44-y + 0.035*sin(95*y+t*4+x*2) : y
        const hill = -0.12 + 0.18*sin(3*u+t*0.2) + 0.055*cos(12*u)
        const d = Math.hypot(u-moonX, v+0.46)
        const light = v > hill ? 0.06 : d < 0.25 ? 0.98 : 0.24/(0.5+d)
        return water ? light*0.78 + 0.1*sin(y*70+t) : light
    })
}

function ripples(g,t) {
    dither(g,(x,y) => {
        const a = Math.hypot(x+0.63,y-0.16)
        const b = Math.hypot(x-0.63,y+0.16)
        return 0.48 + 0.25*(cos(a*16-3*t)+cos(b*16-4*t))
    })
}

function eclipse(g,t) {
    const offset = 0.94*sin(t*0.55)
    dither(g,(x,y) => {
        const r = Math.hypot(x,y)
        if (Math.hypot(x-offset,y-0.06) < 0.59) return 0.02
        if (r < 0.61) return 0.97
        const rays = 0.08*cos(atan2(y,x)*18+t*2)
        return 0.75*exp((0.61-r)*(6+30*rays))
    })
}

function bloom(g,t) {
    dither(g,(x,y) => {
        const r = Math.hypot(x,y)
        const angle = atan2(y,x)*7 - t + 4*r
        return (0.52+0.5*cos(20*r + 2*sin(angle)))*clamp(1.25-r)
    })
}

function dunes(g,t) {
    dither(g,(x,y) => {
        for (let i = 0; i < 5; ++i) {
            const u = x*(2+i*0.5) + t/(1+i) + i*3
            const height = 0.77 - i*0.32 + sin(u)*0.21
            if (y > height) return 0.15 + 0.62*(1 - (y-height)*2.6) + 0.12*cos(u)
        }
        return 0.06
    })
}

function lenticular(g,t) {
    const a = cos(t*0.45), b = sin(t*0.45)
    dither(g,(x,y) => {
        const d = Math.hypot(x,y)
        const k = d < 0.74 ? 1.9 - 1.65*d*d : 1
        return 0.48 + 0.45*sin(14*(x*a-y*b)*k+2*t)*cos(10*(x*b+y*a)*k)
    })
}

function silk(g,t) {
    dither(g,(x,y) => {
        const ripple = sin(y*4-t + sin(x*3+t*0.5))
        return 0.43 + 0.46*cos(8*x + ripple*3)*sin(y*5 + t + cos(5*x))
    })
}

function printRoll(g,t) {
    dither(g,(x,y) => {
        const u = wrap(x*3+t,2)-1
        const v = wrap(y*3+sin(x*2+t),2)-1
        return 0.5+0.42*cos(6*Math.hypot(u,v)-t*2)
    })
}

function ridges(g,t) {
    dither(g,(x,y) => {
        const a = sin(x*2.7+t/3) + cos(y*3.6+t/2)
        const b = 0.46*sin(6*x+3*y-t) + 0.27*cos(6*y-2*x+t)
        return 0.1 + 0.83*wrap(a+b+t*0.36,1)**3
    })
}

function veil(g,t) {
    dither(g,(x,y) => {
        const swirl = atan2(y,x)+t*0.55+Math.hypot(x,y)*4
        return 0.42 + 0.32*sin(4*swirl) + 0.25*cos(x*7+y*5-t*2)
    })
}

function penumbra(g,t) {
    const lamp = 0.68*sin(t*1.2)
    dither(g,(x,y) => {
        const d = Math.hypot(x-lamp, y+0.7)
        if (y < -0.7) return 0.22*exp(-d*4)
        const ray = (x-lamp)/(y+0.72)
        const aperture = clamp(1-abs(ray)*0.52)
        return aperture * (0.6+0.36*sin(14*ray+2*t)) * (1.2-d*0.31)
    })
}

function mist(g,t) {
    dither(g,(x,y) => {
        let total = 0
        for (let layer = 1; layer <= 4; ++layer) {
            const u = x*layer*2+t/layer
            total += sin(u + 0.7*cos(4*y+t))*cos(y*layer*3-t*0.6)/layer
        }
        return 0.47 + total*0.46
    })
}

const dithering = [lake, ripples, eclipse, bloom, dunes, lenticular, silk, printRoll,
                   ridges, veil, penumbra, mist]

function plasma(g,t) {
    for (let y = 0; y < g.h; ++y) {
        for (let x = 0; x < g.w; ++x) {
            const wave = sin(x/7+t) + cos(y/3-t*1.7) + cos((x+y)/8+2*t)
            g.shade(x,y,0.5+wave/6,"  ·:-=+*#%█")
        }
    }
}

function copper(g,t) {
    g.stars(t,120)
    for (let bar = 0; bar < 8; ++bar) {
        const phase = t*1.7 + bar*0.6
        for (let x = 0; x < g.w; ++x) {
            const y = g.cy + g.cy*0.6*sin(phase+0.027*x)
            for (let j = -2; j <= 2; ++j) g.put(x,y+j,"▄███▀"[j+2],7-abs(j)*2)
        }
    }
}

function metaballs(g,t) {
    const balls = []
    for (let i = 0; i < 5; ++i)
        balls.push([g.cx*(1+0.72*sin(t+i*2)),g.cy*(1+0.66*cos(1.5*t+i)),g.radius**2*(0.024+i*0.006)])
    for (let y = 0; y < g.h; ++y)
        for (let x = 0; x < g.w; ++x) {
            let value = 0
            for (const b of balls) value += b[2]/(1+((x-b[0])/aspect)**2+(y-b[1])**2)
            if (value > 0.34) g.shade(x,y,1-abs(value-0.89)*0.95," .+o#%@█")
        }
}

function rotozoom(g,t) {
    const k = 0.19+0.12*cos(t*0.87)
    const a = k*cos(t*0.55), b = k*sin(t*0.55)
    for (let y = 0; y < g.h; ++y)
        for (let x = 0; x < g.w; ++x) {
            const u = (x-g.cx)/aspect, v = y-g.cy
            const p = u*a-v*b+t, q = u*b+v*a
            const cell = wrap(floor(p)+floor(q),2)
            const edge = min(wrap(p,1),wrap(q,1)) < 0.08
            if (edge || cell) g.put(x,y,edge ? "▓" : "░",edge ? 6 : 2)
        }
}

function wormhole(g,t) {
    const cx = g.cx + aspect*4*sin(t*0.55)
    const cy = g.cy + 3*cos(t*0.8)
    for (let y = 0; y < g.h; ++y)
        for (let x = 0; x < g.w; ++x) {
            const u = (x-cx)/aspect, v = y-cy
            const r = Math.hypot(u,v)
            if (r < 2) continue
            const distance = 72/r + t*1.7
            const angle = 16*atan2(v,u)/tau + t*0.48
            const check = wrap(floor(distance)+floor(angle),2)
            g.shade(x,y,(check ? 0.96 : 0.44)*min(1,r/14)," .:▒▓█")
        }
}

function hyperspace(g,t) {
    for (let i = 0; i < 190; ++i) {
        const a = i*2.4
        const r = wrap(noise(i)+t/3,1)**3 * g.h*1.2
        const dx = aspect*r*cos(a), dy = r*sin(a)
        const k = 1 - 0.18*min(1,r/20)
        g.line(g.cx+dx*k,g.cy+dy*k,g.cx+dx,g.cy+dy,r < 8 ? "." : "",min(7,1+floor(r/4)))
    }
}

function twist(g,t) {
    for (let y = 0; y < g.h; ++y) {
        const a = sin(t*1.5 + y/9)*2 + t
        const center = g.cx + 0.3*g.cx*cos(t+y/12)
        for (let side = 0; side < 4; ++side) {
            const left = cos(a+side*tau/4), right = cos(a+(side+1)*tau/4)
            if (right <= left) continue
            const width = g.w*0.19
            g.rect(center+left*width,y,(right-left)*width,1,"▓░█▒"[side],2+floor((right-left)*3))
            g.put(center+left*width,y,"▏",7)
        }
    }
}

function bounce(g,t) {
    const size = min(5, g.radius/3)
    for (let i = 0; i < 7; ++i) {
        const x = g.w*(i+1)/8
        const phase = wrap(t*0.62+i/10,1)
        const y = g.h-size-2 - 4*phase*(1-phase)*(g.h-2*size-4)
        g.ellipse(x,g.h-2,size*1.6,0.5,"·",2)
        for (let v = -size; v <= size; ++v)
            for (let u = -size*aspect; u <= size*aspect; ++u) {
                const d = ((u/aspect)**2 + v*v)/(size*size)
                if (d < 1) g.shade(x+u,y+v,0.2+0.65*sqrt(1-d)-(u+v)*0.025,".:oO@█")
            }
    }
}

function interference(g,t) {
    const dx = g.cx*0.44*sin(t), dy = g.cy*0.55*cos(t)
    for (let y = 0; y < g.h; ++y)
        for (let x = 0; x < g.w; ++x) {
            const u = x-g.cx, v = y-g.cy
            const a = floor(Math.hypot(u+dx,aspect*(v+dy))/2.5)
            const b = floor(Math.hypot(u-dx,aspect*(v-dy))/2.5)
            if ((a+b)%2) g.put(x,y,"▒",2+wrap(a-b,5))
        }
}

function flag(g,t) {
    for (let x = 0; x < g.w*0.72; ++x) {
        const f = x/g.w
        const a = 15*f-t*3
        const y = g.h*0.23 + f*g.h*0.23*sin(a)
        for (let j = 0; j < g.h*0.5; ++j) {
            const band = floor(j*6/g.h)
            g.put(x+g.w*0.14, y+j, "░▓▒"[band], 2+round(2+2*cos(a)))
        }
    }
}

function fractal(g,t) {
    const cr = -0.72 + 0.06*sin(t), ci = 0.17 + 0.12*cos(t)
    const zoom = 0.8+0.28*sin(t*0.6)
    for (let y = 0; y < g.h; ++y)
        for (let x = 0; x < g.w; ++x) {
            let a = (x-g.cx)*zoom/(aspect*g.radius), b = (y-g.cy)*zoom/g.radius
            let i = 0
            while (a*a+b*b < 4 && i < 18) {
                const next = a*a-b*b+cr
                b = 2*a*b+ci
                a = next
                ++i
            }
            g.shade(x,y,i === 18 ? 0.12 : i/17," .:-°+*#%@")
        }
}

function vectorRoad(g,t) {
    const horizon = floor(g.h*0.42)
    g.stars(t,70)
    for (let y = horizon; y < g.h; ++y) {
        const r = (y-horizon+1)/(g.h-horizon)
        const center = g.cx + g.w*0.19*sin(1/r-t)*((1-r)**2)
        const width = g.cx*r*0.86
        g.rect(0,y,g.w,1," ",0)
        for (let i = -4; i <= 4; i++) {
            const edge = abs(i) === 2
            g.put(center + i*width/2, y, edge ? "█" : i ? "·" : "│",edge ? 6 : 3)
        }
        if (wrap(14/r+t*8, 5) < 1.1) g.rect(center-width,y,width*2,1,"─",3)
    }
}

const demo = [plasma, copper, metaballs, rotozoom, wormhole, hyperspace, twist,
              bounce, interference, flag, fractal, vectorRoad]
