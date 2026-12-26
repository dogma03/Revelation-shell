.pragma library
.import "Cells.js" as Cells

const {sin, cos, floor, ceil, abs, round, min, max, exp} = Math
const {wrap, noise, clamp} = Cells

// One mask supports both individual glyph choreography and whole scanline effects.
const word = "REVELATION"
const glyphs = {
    R: [30, 17, 17, 30, 20, 18, 17],
    E: [31, 16, 16, 30, 16, 16, 31],
    V: [17, 17, 17, 17, 17, 10, 4],
    L: [16, 16, 16, 16, 16, 16, 31],
    A: [14, 17, 17, 31, 17, 17, 17],
    T: [31, 4, 4, 4, 4, 4, 4],
    I: [31, 4, 4, 4, 4, 4, 31],
    O: [14, 17, 17, 17, 17, 17, 14],
    N: [17, 25, 25, 21, 19, 19, 17]
}
const letters = word.split("").map(c => glyphs[c])
const wordWidth = letters.length*6 - 1
const wordCenter = (wordWidth-1)/2
const pixels = []
for (let letter = 0; letter < letters.length; ++letter) {
    for (let y = 0; y < 7; ++y) {
        for (let x = 0; x < 5; ++x) {
            if (letters[letter][y] & (16 >> x))
                pixels.push({x: letter*6 + x - wordCenter, y: y-3, letter, seed: noise(letter*35+y*5+x)})
        }
    }
}

function letterScale(g) {
    return min(3, max(1, floor((g.w-6)/wordWidth)))
}

function halfWidth(g) { return wordWidth*letterScale(g)/2 }
function letterRows(g) { return letterScale(g) > 1 ? 2 : 1 }

function each(g, plot, compact = false) {
    const scale = letterScale(g)
    const rows = compact ? 1 : letterRows(g)
    for (const p of pixels) {
        const x = round(g.cx + p.x*scale - (scale-1)/2)
        const y = round(g.cy + p.y*rows - (rows-1)/2)
        for (let row = 0; row < rows; ++row)
            for (let dx = 0; dx < scale; ++dx)
                plot(x + dx, y + row, p)
    }
}

function mask(g) {
    if (g.letterMask) return g.letterMask
    const result = new Uint8Array(g.w*g.h)
    each(g, (x,y) => result[y*g.w+x] = 1)
    g.letterMask = result
    return result
}

function slant(g, t) {
    const slope = 0.8*cos(t*1.3)
    const light = g.cx*(1+0.83*sin(t*1.1))
    each(g, (x,y,p) => {
        const shift = slope*(y-g.cy)
        const glint = abs(x+shift-y*0.65+g.cy*0.65-light)
        g.put(x+shift+1,y+1,".",glint < 8 ? 5 : 2)
        const stroke = p.y === -3 || p.y === 3 ? "_" : slope > 0 ? "\\" : "/"
        g.put(x+shift,y,glint < 2 ? "█" : stroke,glint < 9 ? 7 : 4)
    })
}

function marquee(g,t) {
    const half = min(floor(g.cx)-1,ceil(halfWidth(g))+5)
    for (const side of [-1,1]) {
        for (let i = -half; i <= half; i += 2)
            g.put(g.cx+i,g.cy+side*9,"●",wrap(i*side - floor(t*8),12) < 3 ? 7 : 2)
        for (let j = -8; j <= 8; ++j)
            g.put(g.cx+side*half,g.cy+j,"·",4)
    }
    each(g,(x,y,p) => {
        const on = sin(x/5+y/2-t*4) > 0
        g.put(x,y,on ? "●" : "○", on ? 7 : 4)
    })
}

function extrusion(g,t) {
    for (let z = 6; z >= 0; --z) {
        const dx = z*cos(t), dy = z*sin(t)*0.7
        each(g,(x,y) => g.put(x+dx,y+dy,z ? "░▒▓"[floor((6-z)/2)] : "█",7-z))
    }
}

function tide(g,t) {
    const surface = floor(g.cy)+1
    each(g,(x,y,p) => {
        const offset = 5 - p.y
        const ripple = sin(0.35*x+t*3+y)*1.4 + sin(t*1.4+y*2)
        g.put(x,surface-offset,"█",6)
        g.put(x+ripple,surface+offset,"░▒▓"[p.letter%3],2)
    },true)
    for (let i = 0; i < g.w; ++i) {
        if (sin(i/3+t*3) > -0.45) g.put(i,surface,"~",4)
    }
}

function typewriter(g,t) {
    const progress = wrap(1+t*1.55,12)
    const carriage = word.length*min(1, progress < 9 ? progress/7 : (12-progress)/3)
    const typed = floor(carriage)
    const scale = letterScale(g)
    each(g,(x,y,p) => {
        if (p.letter < typed) g.put(x,y,word[p.letter], p.letter === typed-1 ? 7 : 4)
    })
    const h = letterRows(g) === 2 ? 7 : 4
    if (typed === 0 || floor(5*t)%2)
        g.rect(min(g.w-1, g.cx + (typed*6-wordCenter)*scale-1),g.cy-h,1,2*h+1,"█",7)
    for (let i = 0; i <= wordWidth+1; ++i)
        g.put(g.cx+(i-wordCenter-1)*scale,g.cy+h+2,i%6 ? "·" : "┬",i < 6*carriage ? 4 : 1)
    g.put(g.cx + (6*carriage-wordCenter-1)*scale,g.cy+h+2,"▲",7)
    g.text(g.cx-(word.length-1)/2,g.cy+h+4,word.slice(0,typed),5)
}

function cascade(g,t) {
    g.stars(t, 74)
    each(g,(x,y,p) => {
        const a = wrap(t*1.5 - p.letter*0.38, 9)
        const bounce = a < 2.5 ? abs(cos(a*4))*exp(-a*1.45) : 0
        const lift = a > 7.4 ? ((a-7.4)/1.6)**2 : 0
        g.put(x,y - g.h*(bounce+lift),"█",4+p.letter%4)
        g.put(x,g.cy+9,"_",1)
    })
}

function fold(g,t) {
    each(g,(x,y,p) => {
        const a = t*1.5 + p.letter*0.52
        const stretch = cos(a)
        const v = g.cy + (y-g.cy)*stretch
        g.put(x,v,stretch > 0 ? "#" : "▒",3 + floor(abs(stretch)*4))
        g.put(x,g.cy+8,stretch > 0 ? "▄" : "▀",2)
    })
}

function woven(g,t) {
    each(g,(x,y,p) => {
        const f = wrap(x + y*3 - t*12,20)
        g.put(x,y,f < 5 ? "╬" : f < 12 ? "═" : "║", f < 5 ? 7 : 4)
        if (f < 1.5) {
            g.line(x,0,x,y-1,"·",1)
            g.line(x,y+1,x,g.h-1,"·",1)
        }
    })
}

function wave(g,t) {
    for (let trail = 3; trail >= 0; --trail) {
        each(g,(x,y) => {
            const a = x/10 - t*2 + trail*0.28
            g.put(x,y+sin(a)*g.radius*0.32,"█▓▒░"[trail],7-trail*2)
        })
    }
}

function outline(g,t) {
    const stencil = mask(g)
    for (let y = 1; y < g.h-1; ++y) {
        for (let x = 1; x < g.w-1; ++x) {
            const pos = y*g.w+x
            const edge = stencil[pos-1] || stencil[pos+1] || stencil[pos-g.w] || stencil[pos+g.w]
            if (stencil[pos]) g.put(x,y,"·",1)
            else if (edge) {
                const highlight = wrap(x-t*18,g.w) < 15
                g.put(x,y,highlight ? "█" : "•",highlight ? 7 : 4)
            }
        }
    }
}

function fallingInk(g,t) {
    each(g,(x,y,p) => {
        const phase = wrap(t/3+p.seed,1)
        const drip = floor(phase*phase*g.h*0.5)
        if (p.y >= 1 && p.seed < 0.37) {
            g.line(x,y,x,y+drip,"│",1)
            g.put(x,y+drip,"◆",5)
        }
        g.put(x,y,p.y > 1 ? "▓" : "█",6)
    })
}

function lens(g,t) {
    const center = g.cx*(1+sin(1.14*t))
    each(g,(x,y) => {
        const magnification = exp(-((x-center)**2)/92)
        g.put(x+(x-center)*magnification,y+(y-g.cy)*magnification*1.3,
              magnification > 0.3 ? "@" : ".",3 + round(4*magnification))
    })
    g.ellipse(center,g.cy,15,9,"·",4)
}

// Interference is local to a few rows or letters. Avoid full-screen flashes.
function tearing(g,t) {
    const scan = wrap(t*7,g.h)
    each(g,(x,y) => {
        const strength = exp(-((y-scan)**2)/9)
        const offset = strength * sin(2*y+floor(t*7))*9
        g.put(x-offset,y,"░",2)
        g.put(x+offset,y,"█",6)
    })
    g.line(0,scan,g.w-1,scan,"─",3)
}

function misregister(g,t) {
    const phase = sin(t*1.57)**6
    for (const side of [-1,1,0]) {
        each(g,(x,y,p) => {
            const k = side * phase * (1 + p.letter%3)
            g.put(x+k*2,y+k,side ? "▓" : "█",side < 0 ? 4 : side > 0 ? 5 : 7)
        })
    }
}

function packets(g,t) {
    each(g,(x,y,p) => {
        const step = wrap(p.seed + t/4,1)
        const shift = clamp((step-0.73)/0.27)
        const dx = 24*shift*(2*noise(p.x)-1)
        const dy = 13*shift*(2*noise(p.y+5)-1)
        g.put(x+dx,y+dy,shift ? "01"[p.letter%2] : "▓",shift ? 3 : 7)
    })
}

function verticalHold(g,t) {
    const slip = round(g.h*wrap(t*0.32,1))
    each(g,(x,y) => {
        const v = wrap(y+slip,g.h)
        const amount = 9*exp(-((v-g.cy)**2)/6)
        g.put(x+amount*sin(t*9+y),v,"█",7)
        g.put(x,wrap(v+g.h/2,g.h),"░",2)
    })
    g.line(0,g.cy,g.w-1,g.cy,"┄",4)
}

function shutters(g,t) {
    each(g,(x,y,p) => {
        const phase = wrap(t*1.6 + p.letter*0.41, 7)
        const offset = phase < 3 ? (x%2 ? 1 : -1)*sin(phase*Math.PI/3)**2 : 0
        g.put(x,y+offset*g.cy*0.8,offset ? "╎" : "█",offset ? 5 : 7)
    })
}

function barcode(g,t) {
    const cursor = g.cx*(1+sin(t))
    each(g,(x,y,p) => {
        if (p.y === -3 || p.y === 3) {
            const distance = abs(x-cursor)
            const height = 1 + 5*noise(x) + 6*exp(-distance/10)
            g.line(x,y,x,y+Math.sign(p.y)*height,"│",distance < 6 ? 6 : 2)
        }
        g.put(x,y,x%3 ? "┃" : "│", abs(x-cursor) < 5 ? 7 : 4)
    })
}

function decode(g,t) {
    const symbols = "01#%+=?[]{}"
    each(g,(x,y,p) => {
        const locked = sin(t*0.91+p.x/14) + p.seed*0.5 > -0.4
        const value = symbols[floor(noise(x+g.w*y+floor(t*10))*symbols.length)]
        g.put(x,y,locked ? "█" : value,locked ? 6 : 3)
    })
}

function corruptedTiles(g,t) {
    for (let y = 0; y < g.h; y += 3) {
        for (let x = 0; x < g.w; x += 7) {
            if (noise(x+y*77+floor(t*4)) > 0.94)
                g.rect(x,y,6,2,"░",2)
        }
    }
    each(g,(x,y) => {
        const k = floor(x/7)+floor(y/3)*23
        const fault = sin(k+t*2.5) > 0.8
        g.put(x+(fault ? 4 : 0),y,fault ? "▒" : "█",fault ? 5 : 7)
    })
}

function sparkGap(g,t) {
    const cut = g.cx + 0.5*g.cx*cos(t*1.4)
    for (let y = 0; y < g.h; ++y) {
        const fracture = cut+2*sin(y*3+t*6)
        g.put(fracture, y, y%2 ? "/" : "\\", 6)
    }
    each(g,(x,y,p) => {
        const side = x < cut ? -1 : 1
        const slip = exp(-abs(x-cut)/8)
        g.put(x+side*slip*5,y+side*slip*8,p.seed > slip ? "█" : "*",6)
    })
}

function echo(g,t) {
    for (let i = 4; i >= 0; --i) {
        const direction = i%2 ? 1 : -1
        each(g,(x,y) => {
            const xShift = i*direction*(1.8+sin(t*2+y))
            g.put(x+xShift,y+i*cos(2*t+i),i ? "░" : "█",i ? 5-i : 7)
        })
    }
}

function pixelSort(g,t) {
    const stencil = mask(g)
    for (let x = 0; x < g.w; ++x) {
        let count = 0
        const phase = clamp(0.3+sin(t*1.75+x/9))
        for (let y = g.h-1; y >= 0; --y) {
            if (!stencil[y*g.w+x]) continue
            const target = g.h-2-count++
            const v = y + (target-y)*phase
            g.put(x,v,"▓",4+count%4)
            if (phase > 0 && phase < 1) g.put(x,v-1,"░",2)
        }
    }
}

function signalLoss(g,t) {
    const pulse = (1+sin(t*1.9))/2
    for (let i = 0; i < 350; ++i) {
        const x = noise(i+floor(t*8))*g.w
        const y = noise(i*3+17)*g.h
        g.put(x,y,".:-"[i%3],i%3)
    }
    each(g,(x,y,p) => {
        const v = g.cy+(y-g.cy)*(1-0.96*pulse**4)
        g.put(x+sin(y+t*5)*pulse*2,v,p.seed < pulse*0.4 ? "▒" : "█",7)
    })
}

const figlet = [slant, marquee, extrusion, tide, typewriter, cascade, fold, woven,
                wave, outline, fallingInk, lens]
const glitch = [tearing, misregister, packets, verticalHold, shutters, barcode,
                decode, corruptedTiles, sparkGap, echo, pixelSort, signalLoss]
