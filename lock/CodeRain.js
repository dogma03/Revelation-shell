.pragma library
.import "Cells.js" as Cells
.import "TypeArt.js" as Type

const {sin, cos, floor, min, max, exp} = Math
const {tau, aspect, noise, wrap} = Cells
// Cells centers each half-width katakana in the same box as a Latin digit.
const kana = "0123456789ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ"
const latin = "0123456789ABCDEF+*=-<>#%"

function code(g, seed) {
    const set = g.kana ? kana : latin
    return set[floor(noise(seed)*set.length)]
}

function stream(g, x, head, speed, length, time, offset) {
    for (let j = length-1; j >= 0; --j) {
        const y = wrap(head - speed*j,g.h+length)-length
        const ink = j === 0 ? 7 : 1 + floor(4*(1-j/length))
        g.put(x,y,code(g,x*61+j+floor(time*4)+offset),ink)
    }
}

function rain(g,t) {
    for (let x = 0; x < g.w; ++x) {
        const length = floor(6+noise(x+50)*g.h*0.53)
        stream(g,x,t*(3+noise(x+42)*12)+noise(x)*86,1,length,t,0)
    }
}

function counterflow(g,t) {
    for (let x = 0; x < g.w; x += 2) {
        const dir = x%4 ? 1 : -1
        stream(g,x,noise(x)*75+t*dir*12,dir,15,t,4)
    }
}

function vortex(g,t) {
    for (let i = 0; i < 48; ++i) {
        for (let j = 13; j >= 0; --j) {
            const age = wrap(t/5+i/48-j/150,1)
            const a = 2.4*i + age*6
            const r = g.radius*(0.07+1.6*age**2)
            g.put(g.cx+aspect*r*cos(a),g.cy+r*sin(a),code(g,i+j+floor(t*4)),j ? 1+floor((14-j)/3) : 7)
        }
    }
}

function fingerprint(g,t) {
    const sweep = wrap(t*12,g.w)
    for (let i = 1; i < 23; ++i) {
        const r = i*g.radius/23
        for (let j = 0; j < 50; ++j) {
            const a = tau*j/50
            const x = g.cx + aspect*r*cos(a) + 2*sin(a*3+t)
            const y = g.cy + r*sin(a) + 1.5*sin(x/6+a)
            const d = wrap(sweep-x,g.w)
            if (d < g.w*0.7) g.put(x,y,code(g,i*20+j),d < 1 ? 7 : d < 9 ? 5 : 2)
        }
    }
}

function puddles(g,t) {
    const water = g.h*0.69
    for (let i = 0; i < 35; ++i) {
        const x = noise(i)*g.w, phase = wrap(t*(0.25+noise(i+31)*0.3)+noise(i+20),1)
        const y = water + noise(i+70)*g.h*0.19
        if (phase < 0.66) {
            for (let j = 0; j < 7; ++j)
                g.put(x,phase*y/0.66-j,code(g,i+j+floor(t*3)),7-j)
        } else {
            const r = (phase-0.66)*36
            g.ellipse(x,y,r,r/4,"0",max(1,6-floor(r/2)))
        }
    }
}

function tunnel(g,t) {
    for (let i = 0; i < 87; ++i) {
        const a = tau*i/87
        for (let j = 0; j < 11; ++j) {
            const k = wrap(j/11 + t*0.2 + 0.11*noise(i),1)
            const r = g.radius*(0.18+1.62*k*k)
            const phase = a+0.48*sin(2*k+t)
            g.put(g.cx+r*aspect*cos(phase), g.cy+r*sin(phase), code(g,i*17+j),1+floor(k*7))
        }
    }
}

function globe(g,t) {
    for (let i = 0; i < 46; ++i) {
        const a = i*tau/46+t*0.85
        for (let j = 0; j < 21; ++j) {
            const b = Math.PI*(j+0.5)/21
            const z = sin(a)*sin(b)
            if (z < 0) continue
            const r = g.radius*0.88
            const x = r*cos(a)*sin(b), y = r*cos(b)
            g.put(g.cx+aspect*(0.92*x-0.38*y),g.cy+0.38*x+0.92*y,
                  code(g,i*59+j+floor(t)),1+floor(6*z))
        }
    }
}

function circuits(g,t) {
    for (let i = 0; i < 21; ++i) {
        const x = noise(i)*g.w, y = noise(i+33)*g.h
        const dir = i%2 ? -1 : 1
        for (let j = 30; j >= 0; --j) {
            const u = wrap(t*12+i*13-j,64)
            const dx = min(u,20) + max(0,min(20,u-32))
            const dy = max(0,min(12,u-20)) - max(0,u-52)
            g.put(wrap(x+dir*dx,g.w),wrap(y+dy,g.h),code(g,i*47+j+floor(t)),j === 0 ? 7 : 1+floor((30-j)/6))
        }
    }
}

function magnetic(g,t) {
    const cx = g.cx+g.w*0.24*sin(t)
    const cy = g.cy+g.h*0.18*cos(t*1.5)
    for (let x = 0; x < g.w; x += 2) {
        for (let j = 0; j < 18; ++j) {
            const y = wrap(t*8+j*g.h/18+noise(x)*14,g.h)
            const d = Math.hypot((x-cx)/aspect,y-cy)
            const lens = 1 + exp(-d*d/70)
            g.put(cx+(x-cx)*lens,cy+(y-cy)*lens,code(g,x*23+j),d < 8 ? 7 : j%6 === 0 ? 4 : 2)
        }
    }
}

function lotus(g,t) {
    for (let i = 0; i < 11; ++i) {
        for (let j = 0; j < 42; ++j) {
            const a = j*tau/42
            const r = g.radius*(0.13 + (1+cos(a))*(0.32+0.11*cos(t+i)))
            const angle = i*tau/11 + 0.32*sin(a) + t*0.21
            g.put(g.cx+aspect*r*cos(angle),g.cy+r*sin(angle),code(g,i+j+floor(t*5)),j%7+1)
        }
    }
}

function reveal(g,t) {
    const stencil = Type.mask(g)
    for (let x = 0; x < g.w; ++x) {
        const head = wrap(noise(x)*g.h+t*9,g.h)
        for (let y = 0; y < g.h; ++y) {
            const d = wrap(head-y,g.h)
            const inside = stencil[y*g.w+x]
            if (!inside && d > g.h*0.35) continue
            g.put(x,y,code(g,x*71+y+floor(t*3)),inside ? (d < 6 ? 5 : 7) : d < 1 ? 4 : 1)
        }
    }
}

function terminalWind(g,t) {
    for (let y = 0; y < g.h; ++y) {
        const dir = y%2 ? 1 : -1
        for (let j = 0; j < 34; ++j) {
            const x = wrap(noise(y)*g.w+dir*(t*(11+y%13)-j),g.w)
            const v = y + 2.6*sin(x/14+t*1.5)*cos(y/6)
            g.put(x,v,code(g,y*131+j), j ? 1+floor((34-j)/7) : 7)
        }
    }
}

const scenes = [rain, counterflow, vortex, fingerprint, puddles, tunnel, globe,
                circuits, magnetic, lotus, reveal, terminalWind]
