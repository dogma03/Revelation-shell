.pragma library
.import "Cells.js" as Cells

const {sin, cos, floor, abs, max, min, round, sqrt} = Math
const {tau, wrap, noise} = Cells

// Separated teletext mosaics use two columns and three rows per character.
function tiles(g) {
    const w = g.w*2, h = g.h*3
    if (!g.tiles) g.tiles = new Uint8Array(w*h)
    g.tiles.fill(0)
    function put(x,y,ink) {
        x = round(x)
        y = round(y)
        if (x >= 0 && x < w && y >= 0 && y < h) g.tiles[y*w+x] = ink+1
    }
    function box(x,y,width,height,ink) {
        const left = max(0,round(x)), right = min(w,round(x+width))
        const top = max(0,round(y)), bottom = min(h,round(y+height))
        if (left >= right) return
        for (let j = top; j < bottom; ++j) g.tiles.fill(ink+1,j*w+left,j*w+right)
    }
    function disc(x,y,r,ink) {
        for (let j = -floor(r); j <= r; ++j) {
            const span = round(sqrt(r*r-j*j)*1.18)
            box(x-span,y+j,2*span+1,1,ink)
        }
    }
    function line(x,y,u,v,ink) {
        const steps = max(1,Math.ceil(max(abs(u-x),abs(v-y))))
        for (let i = 0; i <= steps; ++i) put(x+(u-x)*i/steps,y+(v-y)*i/steps,ink)
    }
    return {w,h,put,box,disc,line}
}

function paint(ctx,g,palette,layout,cache) {
    const {width, height, cw, ch} = layout
    const x0 = floor((width-g.w*cw)/2), y0 = floor((height-g.h*ch)/2)
    const dx = cw/2, dy = ch/3
    const gap = max(1, round(dx/10))
    // A palette, canvas or geometry change invalidates the previous tiles.
    const previous = cache?.layout === layout && cache?.previous?.length === g.tiles.length
        ? cache.previous : null
    if (!previous) ctx.clearRect(0,0,width,height)
    let last = 0
    for (let y = 0; y < g.h*3; ++y) {
        for (let x = 0; x < g.w*2; ++x) {
            const i = y*g.w*2+x, ink = g.tiles[i]
            if (previous) {
                if (previous[i] === ink) continue
                if (previous[i]) ctx.clearRect(x0+x*dx,y0+y*dy,dx-gap,dy-gap)
            }
            if (!ink) continue
            if (ink !== last) {
                ctx.fillStyle = palette[ink-1]
                last = ink
            }
            ctx.fillRect(x0 + x*dx, y0 + y*dy, dx-gap, dy-gap)
        }
    }
    if (cache) {
        cache.previous = previous || new Uint8Array(g.tiles.length)
        cache.previous.set(g.tiles)
        cache.layout = layout
    }
}

function weather(g,t) {
    const m = tiles(g)
    const x = m.w*0.43, y = m.h*0.38
    const r = min(m.h,m.w)*0.18
    for (let i = 0; i < 12; ++i) {
        const a = i*tau/12+t/2
        m.line(x+1.5*r*cos(a),y+r*1.28*sin(a),x+2*r*cos(a),y+1.8*r*sin(a),11)
    }
    m.disc(x,y,r,11)
    const cloud = m.w*0.57+sin(t*0.9)*m.w*0.09
    for (let i = -2; i <= 2; ++i) m.disc(cloud+i*r*0.77,y+r, r*(1.1-abs(i)*0.24),6)
    for (let i = 0; i < 14; ++i) {
        const v = wrap(12*t+i*7,m.h*0.25)
        const u = cloud + (i-6)*r*0.28 - v*0.28
        m.line(u, y+r*2.1+v, u-1, y+r*2.1+v+2,14)
    }
}

function broadcast(g,t) {
    const m = tiles(g)
    const cx = m.w/2, cy = m.h*0.42
    for (let i = 0; i < 8; ++i)
        m.box(m.w*i/8,m.h*0.8,m.w/8,4,8+i)
    for (let i = 0; i < 4; ++i) {
        const r = wrap(t*5+i*7,28)
        for (let j = -38; j <= 38; ++j) {
            const a = j/42
            for (const side of [-1,1])
                m.put(cx+side*1.18*r*cos(a),cy+r*sin(a),12+i)
        }
    }
    m.line(cx-7,cy+15,cx,cy,6)
    m.line(cx+7,cy+15,cx,cy,6)
    m.disc(cx,cy,2.5,9)
}

function bird(g,t) {
    const m = tiles(g)
    const cx = m.w/2, cy = m.h/2 + 2*sin(t*3)
    for (let j = 0; j < 15; ++j)
        m.box(wrap(j*19-t*16,m.w), noise(j)*m.h,5+j%11,1,1)
    for (let i = -1; i <= 1; ++i) m.disc(cx+i*5,cy,6-abs(i),14)
    m.disc(cx+10,cy-4,4,14)
    m.put(cx+11,cy-5,0)
    m.box(cx+14,cy-4,5,2,11)
    for (let i = 0; i < 14; ++i) {
        const y = cy - i*sin(t*4)
        m.box(cx-6-i*0.84,y-1,15-i,3,12)
        m.put(cx-6-i*0.84,y-1,7)
        m.put(cx-8-i,cy+i*0.4,5)
    }
}

function windFarm(g,t) {
    const m = tiles(g)
    for (let x = 0; x < m.w; ++x) {
        const y = m.h*0.74 + 3*sin(x/15)
        m.box(x,y,1,m.h,10)
        m.box(x,y+4,1,m.h,2)
    }
    for (let i = 0; i < 3; ++i) {
        const x = m.w*(i+0.5)/3, y = m.h*(i === 1 ? 0.34 : 0.51)
        const r = m.h*(i === 1 ? 0.29 : 0.18)
        m.box(x-1,y,2,m.h*0.8-y,6)
        for (let j = 0; j < 3; ++j) {
            const a = j*tau/3 + t*(1+i*0.17)
            m.line(x,y,x+r*cos(a),y+r*sin(a),7)
            m.line(x+1,y,x+r*cos(a),y+r*sin(a),7)
        }
        m.disc(x,y,1.5,9)
    }
}

function harbor(g,t) {
    const m = tiles(g)
    const horizon = m.h*0.55
    m.disc(m.w*0.55, horizon-5+4*cos(t/2),m.h/5,11)
    m.box(0,horizon,m.w,m.h,1)
    for (let i = 0; i < 80; ++i) {
        const x = wrap(i*23+t*(3+i%6),m.w)
        m.box(x,horizon+noise(i)*0.44*m.h,3+i%6,1,abs(x-m.w*0.55)<12 ? 11 : 14)
    }
    for (let j = 0; j < 7; ++j) {
        const y = m.h-3-j*2
        const half = m.w*(0.21-j*0.018)
        m.box(m.w/2-half,y,2*half,2,2)
        m.box(m.w/2-half,y,2*half,1,3)
        if (j%3 === 0) for (const side of [-1,1]) m.box(m.w/2+side*half,y-6,2,9,0)
    }
}

function aquarium(g,t) {
    const m = tiles(g)
    for (let i = 0; i < 14; ++i) {
        for (let j = 0; j < 6+noise(i)*12; ++j) m.put(i*m.w/14+sin(t+j*0.34)*2,m.h-j-1,10)
        const v = wrap(i*13-t*6,m.h)
        m.put(i*m.w/14+sin(v),v,6)
    }
    for (let i = 0; i < 6; ++i) {
        const side = i%2 ? -1 : 1
        const x = wrap(i*31+side*t*(4+i),m.w+24)-12
        const y = m.h*(0.2+0.11*i)+2*sin(t*2+i)
        for (let j = -4; j <= 4; ++j) {
            const half = floor(sqrt(16-j*j)*1.75)
            m.box(x-half,y+j,2*half+1,1,9+i)
            m.box(x-side*10,y+j,1+4-abs(j),1,9+i)
        }
        m.put(x+side*4,y-1,0)
        m.box(x-2,y-3,2,7,7)
    }
}

function clockwork(g,t) {
    const m = tiles(g)
    for (let x = 0; x < 7; ++x)
        for (let y = 0; y < 4; ++y) {
            const u = m.w*(x+0.5)/7, v = m.h*(y+0.5)/4
            const a = t*(1+x/5)+y*1.4
            const r = min(m.w/18,m.h/10)
            m.line(u,v,u+r*cos(a),v+r*sin(a),5)
            m.line(u,v,u+r*cos(a*0.37),v+r*sin(a*0.37),11)
            m.put(u,v,7)
        }
}

function pinwheel(g,t) {
    const m = tiles(g)
    for (let j = 0; j < 9; ++j)
        for (let i = 1; i < m.h*0.46; ++i) {
            const a = j*tau/9 + t + i*0.06
            m.disc(m.w/2+1.18*i*cos(a),m.h/2+i*sin(a),i/9,8+j%8)
        }
    m.disc(m.w/2,m.h/2,3,7)
}

function mosaicWave(g,t) {
    const m = tiles(g)
    for (let x = 0; x < m.w; x += 3)
        for (let y = 0; y < m.h; y += 3) {
            const r = Math.hypot((x-m.w/2)/1.18,y-m.h/2)
            const phase = r/4 - t*2
            const size = 1+round(1+cos(phase))
            m.box(x,y,size,size,8+wrap(floor(phase),8))
        }
}

function kite(g,t) {
    const m = tiles(g)
    const x = m.w*(0.5+0.25*sin(t*0.83)), y = m.h*(0.33+0.09*cos(t))
    for (let j = -9; j <= 12; ++j) {
        const w = round(j < 0 ? 9+j : 9-0.75*j)
        m.box(x-w,y+j,w+1,1,j < 0 ? 11 : 12)
        m.box(x+1,y+j,w,1,j < 0 ? 9 : 14)
    }
    for (let i = 0; i < m.h/2; ++i) {
        const u = x+0.3*i*sin(i/4-t*3)
        m.put(u,y+12+i,6)
        if (i%5 === 3) m.box(u-2,y+12+i,5,2,13)
    }
}

function testCard(g,t) {
    const m = tiles(g)
    const radius = min(m.w/2.6,m.h*0.44)
    for (let y = 0; y < m.h; ++y) {
        for (let x = 0; x < m.w; ++x) {
            const u = (x-m.w/2)/1.18, v = y-m.h/2
            const r = Math.hypot(u,v)
            if (r > radius) {
                if (x%7 === 0 || y%6 === 0) m.put(x,y,2)
            } else if (abs(v) < 0.45*radius) {
                m.put(x,y,8+wrap(floor(4*u/radius+t*1.5),8))
            } else m.put(x,y,abs(v) > radius*0.76 ? 5 : x%2 ? 7 : 1)
        }
    }
    m.box(0,wrap(t*9,m.h),m.w,1,6)
}

function mountainRail(g,t) {
    const m = tiles(g)
    for (let i = 0; i < 4; ++i) {
        const x = m.w*(i+0.5)/4
        const height = m.h*(0.43+noise(i)*0.43)
        for (let j = 0; j < height; ++j) m.box(x-j,m.h-height+j,2*j+1,1,j<5 ? 7 : 1+i)
    }
    const x = wrap(t*9,m.w+20)-10
    const y = 0.18*m.h + x/m.w*0.35*m.h
    m.line(0,m.h*0.18,m.w,m.h*0.53,7)
    m.line(x,y,x,y+5,7)
    m.box(x-7,y+5,15,9,9)
    m.box(x-5,y+6,11,4,6)
    m.box(x,y+6,1,4,9)
}

const scenes = [weather, broadcast, bird, windFarm, harbor, aquarium, clockwork,
                pinwheel, mosaicWave, kite, testCard, mountainRail]
