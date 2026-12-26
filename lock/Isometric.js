.pragma library
.import "Cells.js" as Cells

const {sin, cos, abs, floor, round, max, min} = Math
const {wrap, noise, tau} = Cells

// Orthographic diamond tiles, painted from the back of the map to the front.
// A column has a bright roof and two separately shaded sides.
function prism(g, cx, base, r, height, roof, windows) {
    const top = round(base-height)
    const x = round(cx)
    for (let i = -r; i < r; ++i) {
        const slope = floor((r-abs(i+0.5))/3)
        const y = top+slope
        g.rect(x+i,y,1,height,i < 0 ? "▓" : "█",i < 0 ? 2 : 1)
        if (windows && i%2 && abs(i) < r-1) {
            for (let j = 2; j < height; j += 2) {
                const light = noise(x*11+j*23+i) + 0.13*sin(windows+j+i)
                if (light > 0.41) g.put(x+i,y+j,"▪",light > 0.83 ? 11 : 5)
            }
        }
        g.rect(x+i,top-slope,1,slope*2+1,"█",roof)
        if (i === 0) g.rect(x,y+1,1,height-1,"▏",3)
    }
}

function map(g, size, r, center, visit) {
    for (let row = 0; row < 2*size-1; ++row) {
        for (let i = max(0,row-size+1); i <= min(row,size-1); ++i) {
            const j = row-i
            visit(i,j,g.cx+(i-j)*r,center + (row-size+1)*r/3)
        }
    }
}

function city(g,t) {
    g.stars(t,80)
    const n = min(9,floor(g.w/12))
    map(g,n,6,g.cy+6,(i,j,x,y) => {
        if (i === 3 || j === 3) {
            g.text(x-3,y,"· ─ ·",3)
            if (wrap(i+j-t*2,n)<1) g.put(x,y,"━",7)
            return
        }
        const h = 3+floor(noise(i*19+j)*min(14,g.h/3))
        prism(g,x,y,5,h,3+((i+j)%3),t+1)
        if (h > 10) {
            g.line(x,y-h-3,x,y-h,"│",5)
            g.put(x,y-h-3,"•",floor(t*2)%2 ? 9 : 3)
        }
    })
    for (let i = 0; i < 180; ++i)
        g.put(wrap(noise(i)*g.w-t*8,g.w),wrap(noise(i+200)*g.h+t*19,g.h),"╱",2)
}

function tidalGrid(g,t) {
    map(g,11,4,g.cy+4,(i,j,x,y) => {
        const phase = Math.hypot(i-5,j-5)*1.3-t*2.6
        const h = 4+round(3*sin(phase))
        prism(g,x,y,4,h,3+floor((h-1)/2))
    })
}

function liftCore(g,t) {
    map(g,5,7,g.cy+7,(i,j,x,y) => {
        const d = max(abs(i-2),abs(j-2))
        const h = round(2+(3-d)*(2+2*cos(t*1.7-d)))
        prism(g,x,y,6,h,d === 0 ? 7 : 5-d)
        if (i === 2 && j === 2) g.text(x-2,y-h-2,"╱◇╲",7)
    })
}

function stairwell(g,t) {
    g.stars(t,50)
    const steps = []
    for (let i = 0; i < 28; ++i) {
        const a = i*tau/14+t*0.68
        steps.push({x:g.cx+g.w*0.24*cos(a), y:g.cy+g.h*(0.14*sin(a)+0.022*(i-14)), z:sin(a), i})
    }
    steps.sort((a,b) => a.z-b.z)
    for (const p of steps) prism(g,p.x,p.y,6,2,p.i%7 === 0 ? 7 : 4)
}

function islands(g,t) {
    g.stars(t,85)
    for (let i = 0; i < 8; ++i) {
        const x = g.cx + g.w*0.36*cos(i*2.27+t/6)
        const y = g.cy + g.h*0.29*sin(i*2.27+t/6)+2*sin(2*t+i)
        const size = 5 + i%4
        prism(g,x,y,size,3,10)
        g.text(x-1,y-6," ▲ ",4)
        g.text(x-1,y-5,"▟█▙",10)
        g.put(x,y-4,"│",6)
        for (let j = 0; j < 8; ++j)
            g.put(x-3,y+wrap(j*2+floor(t*6),16),"┊",14)
    }
}

function factory(g,t) {
    map(g,4,10,g.cy+5,(i,j,x,y) => {
        const stack = (i+j)%3 === 1
        prism(g,x,y,9,4,3,t+1)
        if (!stack) return
        prism(g,x,y-4,3,6,9)
        for (let k = 0; k < 9; ++k) {
            const age = wrap(k+t*3,9)
            g.put(x+age+2*sin(k+t),y-11-age,"░",3-floor(age/4))
        }
    })
}

function microchip(g,t) {
    for (const side of [-1,1]) {
        for (let j = -3; j <= 3; ++j) {
            const x = g.cx+side*13, y = g.cy+j*2
            const u = x+side*(16+abs(j)*4), v = y+j*2
            g.line(x,y,u,v,"·",3)
            g.line(u,v,u+side*12,v,"─",3)
            const f = wrap(t*0.7+j/7,1)
            g.put(x+(u-x)*f,y+(v-y)*f,"■",7)
        }
    }
    prism(g,g.cx,g.cy+3,21,4,3)
    prism(g,g.cx,g.cy-1,11,2,5)
    g.text(g.cx-3,g.cy-3,"▣ ▣ ▣",7)
}

function viaduct(g,t) {
    for (let j = 0; j < 80; ++j)
        g.put(wrap(j*13+t*7,g.w),g.h*0.75+5*sin(j),"~",2)
    for (let i = -5; i <= 5; ++i) {
        const x = g.cx+i*10, y = g.cy+i*2
        prism(g,x,y+9,3,10,3)
        prism(g,x,y,6,2,5)
    }
    for (let j = 0; j < 6; ++j) {
        const u = wrap(t*9-j*10,155)-77
        prism(g,g.cx+u,g.cy+u/5-2,5,4,9,t+1)
    }
}

function crane(g,t) {
    const x = g.cx-g.w*0.16, y = g.h*0.26
    map(g,4,9,g.cy+8,(i,j,u,v) => prism(g,u,v,8,1+(i+j)%3,2+i%3))
    const arm = min(35,g.w*0.36)
    const hook = x+arm*(0.51+0.44*sin(t))
    const load = y+7+4*cos(t*2)
    g.rect(x-1,y,3,g.cy+6-y,"╳",11)
    g.line(x-10,y,x+arm,y,"═",11)
    g.line(x-10,y,x,y-5,"",6)
    g.line(x,y-5,x+arm,y,"",6)
    g.line(hook,y,hook,load-1,"│",7)
    prism(g,hook,load+4,6,4,9)
}

function assembly(g,t) {
    map(g,7,6,g.cy+6,(i,j,x,y) => {
        const f = wrap(t*0.22+noise(i*8+j),1)
        const z = round(13*max(0,sin(f*tau))**2)
        if (z) prism(g,x,y,5,1,1)
        prism(g,x,y-z,5,4,z ? 6 : 4)
    })
}

function terrace(g,t) {
    // Drifting pollen, with the brightest flecks close to the water.
    for (let i = 0; i < 54; ++i) {
        const x = wrap(noise(i)*g.w + t*(2+i%5),g.w)
        const y = noise(i+83)*g.h + 1.6*sin(t*2+i)
        g.put(x,y,i%4 ? "·" : "✧",abs(g.cx-x)<g.w/4 ? 5 : 2)
    }
    map(g,7,6,g.cy+6,(i,j,x,y) => {
        const h = 12 - i-j
        const river = i === j || j === i+1
        prism(g,x,y,6,h,river ? 14 : 10)
        if (river) {
            const drift = wrap(t*5 - i,4)
            g.text(x-2,y-h,"≈≈≈≈",5)
            g.put(x-2+drift,y-h,"~",7)
            g.put(x,y-h+drift,"╎",6)
        } else if (noise(i*12+j) < 0.38) {
            g.text(x-2,y-h-2,"▟█▙",10)
            g.put(x-1,y-h-1,"│",3)
        }
    })
}

function pyramid(g,t) {
    const n = 9
    map(g,n,5,g.cy+3,(i,j,x,y) => {
        const d = max(abs(i-4),abs(j-4))
        const pulse = cos((d-t*1.5)*tau/5)
        const h = 2+2*(4-d)+round(pulse)
        prism(g,x,y,5,h,5+round(pulse*2))
    })
    const y = g.cy-10+sin(t*3)
    for (let i = 0; i < 3; ++i) {
        for (let k = 8; k >= 0; --k) {
            const a = 2.3*t+i*tau/3-k*0.09
            g.put(g.cx+12*cos(a),y+2*sin(a),k ? "·" : "◆",7-floor(k/2))
        }
    }
    g.put(g.cx,y,"✦",11)
}

const scenes = [city, tidalGrid, liftCore, stairwell, islands, factory, microchip, viaduct,
                crane, assembly, terrace, pyramid]
