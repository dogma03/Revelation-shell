.pragma library
.import "Cells.js" as Cells
.import "TypeArt.js" as Type

const {sin, cos, abs, min, max, exp, sqrt, floor, atan2} = Math
const {tau, aspect, wrap, noise, clamp} = Cells
const vapor = " .·:~=+os%#@"
const water = " .:;≈≋▒▓█"

function field(g, ramp, sample) {
    for (let y = 0; y < g.h; ++y) {
        const v = y / (g.h-1)
        for (let x = 0; x < g.w; ++x) {
            const u = (x-g.cx)/(g.radius*aspect)
            g.shade(x,y,sample(u,v),ramp)
        }
    }
}

function smoke(g,t) {
    // A smooth flow splits at the wordmark, then rolls back into its wake.
    const width = min(3, max(1, floor((g.w-6)/41)))*20.5
    const height = g.w >= 129 ? 8 : 5
    for (let j = 0; j < 39; ++j) {
        const side = j%2 ? 1 : -1
        const initial = 0.15 + 0.16*(j%19)
        for (let x = 0; x < g.w; ++x) {
            const k = (x-g.cx)/width
            const upstream = sin(x/8 - t*2 + j/9)
            const split = clamp(2.6-abs(k)*2)
            const wake = max(0,k-0.84)*3*sin(k*12-3*t+j/7)
            const y = g.cy + side*(initial + (height + 1.4*upstream)*split) + wake + upstream
            if (sin(j*2+x/9-t*3) < -0.65) continue
            g.put(x,y,"·:~≈"[j%4],1+j%4)
        }
    }
    Type.each(g,(x,y) => g.put(x,y,"█",7))
}

function fire(g,t) {
    field(g," .:;rxiIYH#@",(x,y) => {
        const curl = sin(7*x+t+cos(y*8+t*3))
        const plume = sin(12*x+curl*2+2*cos(7*y+t*5)) + 0.6*sin(25*x+12*y+t*6)
        return y*1.6 - 0.64 + 0.19*plume + 0.12*curl
    })
    for (let i = 0; i < 48; ++i) {
        const age = wrap(noise(i)+t/3,1)
        g.put(g.w*noise(2*i)+sin(i+t*3)*age*9,g.h*(1-age),i%2 ? "'" : "·",6-floor(age*5))
    }
}

function waves(g,t) {
    for (let layer = 0; layer < 5; ++layer) {
        for (let x = 0; x < g.w; ++x) {
            const a = x/(6+layer*2) - t*(1+0.27*layer) + layer*2
            const crest = sin(a+0.48*cos(a)) + 0.25*cos(3*a)
            const y = g.h*(0.35+layer*0.108 + 0.11*crest)
            g.rect(x,y,1,g.h-y,"░",layer%3)
            g.put(x,y,crest < -0.9 ? "█" : "≈",7-layer)
            if (crest < -0.95) g.put(x-1,y-1,"°",6)
        }
    }
}

function falls(g,t) {
    const basin = g.h*0.74
    for (let i = 0; i < 85; ++i) {
        const x = g.cx + (noise(i)-0.5)*g.w*0.34
        const age = wrap(noise(i+20)+t*0.75,1)
        const y = age*age*basin
        const width = (x-g.cx)*(1-age*0.35)
        g.line(g.cx+width,y,g.cx+width,y-5*age,"│",i%5+1)
        const a = wrap(noise(i+100)+t,1)
        const dx = (i%2 ? -1 : 1)*a*15
        g.put(g.cx+width+dx,basin-a*(1-a)*15,"°",6)
    }
    for (let y = 0; y < g.h-basin; ++y)
        for (let x = 0; x < g.w; ++x) {
            const wave = cos(abs(x-g.cx)/3+y*2-t*5)
            if (wave > 0.1) g.put(x,basin+y,"~",1+floor(5*wave))
        }
}

function cyclone(g,t) {
    field(g,vapor,(x,y) => {
        const v = 2*y-1
        const r = Math.hypot(x,v)
        const a = atan2(v,x)
        const stream = 3*a+8*r-2.6*t+sin(6*a-2*t+r*4)
        return clamp((r-0.1)*8)*(0.5+0.34*cos(stream)+0.17*sin(4*stream))*clamp(1.3-r)
    })
}

function nebula(g,t) {
    field(g,vapor,(x,y) => {
        const u = 3*x + 1.8*sin(7*y+t/2)
        const v = 10*y + cos(x*4+t/3)
        const density = sin(u+cos(v+t*0.5)) + 0.42*sin(u*3-v+t)
        return (0.44 + density*0.26)*exp(-5*(y-0.5-0.18*sin(2*x+t/3))**2)
    })
    g.stars(t,120)
}

function candle(g,t) {
    const tip = floor(g.h*0.7)
    for (let y = 0; y < tip; ++y) {
        const k = y/tip
        const r = g.radius*0.31*sin(k*Math.PI)**0.68 * (0.3+k)
        const shift = (1-k)**2*g.radius*(0.28*sin(t*3+5*k)+0.21*sin(t*6+k))
        for (let x = -floor(2*r); x <= 2*r; ++x) {
            const d = abs(x)/max(0.1,r)
            g.shade(g.cx+x+shift,y,1.16-d*0.51-k*0.25," .·:=+*%█")
        }
    }
    g.line(g.cx,tip-3,g.cx,tip+1,"│",4)
    g.rect(g.cx-6,tip+1,13,g.h,"▒",2)
    g.rect(g.cx-6,tip+1,13,1,"▀",6)
}

function lavaLamp(g,t) {
    const blobs = []
    for (let i = 0; i < 9; ++i) {
        const a = t*(0.42+0.12*noise(i))+i*3.37
        blobs.push([0.26*cos(a+i),0.5+0.43*sin(a),0.004+0.013*noise(i+30)])
    }
    field(g,water,(x,y) => {
        if (abs(x) > 0.31 + 0.28*sin(Math.PI*y) || y < 0.07 || y > 0.93) return 0
        let pressure = 0
        for (const b of blobs) pressure += b[2]/(0.002+(b[0]-x)**2 + 4*(b[1]-y)**2)
        return 0.12 + clamp((pressure-0.6)*1.8)*0.7
    })
}

function geysers(g,t) {
    for (let i = 0; i < 6; ++i) {
        const x = (i+0.5)*g.w/6
        for (let j = 0; j < 100; ++j) {
            const a = wrap(t*0.9+noise(j+i*110),1)
            const force = 0.5+0.36*sin(i*2+2*t-2*a)
            const height = 4*a*(1-a)*force
            const u = x + a*(noise(j)-0.5)*17
            g.put(u,g.h-1-g.h*height, a > 0.48 ? "·" : "│", 1+floor(6*height))
        }
    }
}

function curtains(g,t) {
    g.stars(t, 75)
    for (let x = 0; x < g.w; ++x) {
        const k = x/g.w
        const center = 0.53 + 0.16*sin(k*8+t) + 0.08*sin(k*15-2*t)
        const strength = 0.53+0.26*cos(29*k+t*2)+0.21*sin(61*k-t)
        for (let y = 0; y < g.h; ++y) {
            const d = center - y/g.h
            const power = strength*exp(-abs(d)*(d < 0 ? 35 : 5))
            if (power > 0.07) g.shade(x,y,power," .╎┊┆│┃▓█")
        }
    }
}

function inkDrop(g,t) {
    for (let i = 0; i < 400; ++i) {
        const offset = noise(i)*2-1
        const age = wrap(noise(i+400)+t/6,1)
        const twist = max(0, age-0.36)
        const angle = twist*12 + offset*0.9
        const curl = sin(angle)*twist
        const x = offset*age*0.64 + Math.sign(offset)*curl*0.67
        const y = age*0.86 + 0.22*twist*cos(angle)
        g.put(g.cx + x*g.radius*aspect, y*g.h, age < 0.4 ? "│" : "o",6-floor(5*age))
    }
}

function vortex(g,t) {
    for (let layer = 0; layer < 16; ++layer) {
        const k = wrap(layer/16-t*0.13,1)
        const r = sqrt(k)*g.radius*1.55
        for (let j = 0; j < 95; ++j) {
            const a = tau*j/95+t*1.8-2*k
            const y = g.cy + r*0.51*sin(a) + (1-k)**6*g.radius*0.72
            if (sin(j*7+k*4)<-0.55) continue
            g.put(g.cx+aspect*r*cos(a),y,"~",1+floor(6*abs(cos(a+k*2))))
        }
    }
}

const scenes = [smoke, fire, waves, falls, cyclone, nebula, candle, lavaLamp, geysers,
                curtains, inkDrop, vortex]
