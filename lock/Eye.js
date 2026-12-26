.pragma library
.import "Cells.js" as Cells

// Both scenes share the same eye geometry. Poses and particles are evaluated
// at the requested time, so pausing, resizing and replaying need no history.
const {abs, min, max, floor, round, sin, cos, sqrt, exp, atan2} = Math
const {aspect, noise, tau} = Cells
const gazeDuration = 18
const ramp = " .',:;~!^ilI+?=/|tfjrcvxuonzXUO0*qp8WM#%&@"

// Preserve the accent hue. Lift muted colors enough to distinguish the
// thin strokes from the pupil, and keep grayscale accents neutral.
function gazePalette(bg, fg, accent, secondary, mix) {
    const dark = 0.30*bg.r + 0.59*bg.g + 0.11*bg.b < 0.5
    const s = accent.hsvSaturation
    const saturation = s + min(0.32,2.5*s)*(1-s)
    const value = dark ? max(0.92,accent.hsvValue) : min(0.55,accent.hsvValue)
    const fibers = Qt.hsva(max(0,accent.hsvHue),saturation,value,1)
    const main = mix(accent,fibers,0.56)
    const shine = mix(mix(fibers,secondary,0.32),fg,0.38)
    return palette(bg,fg,accent,secondary,mix,[mix(bg,main,0.54),main,fibers,shine])
}

function palette(bg, fg, accent, secondary, mix, iris) {
    // Four shades each for the lids, iris, reflected light and nebula.
    const skin = mix(fg, Qt.color("#e39a77"), 0.68)
    const glass = mix(secondary, Qt.color("#abcdfd"), 0.53)
    const white = mix(fg, Qt.color("#fffdf8"), 0.90)
    const rose = mix(accent, Qt.color("#ff296b"), 0.84)
    if (!iris) {
        const honey = mix(accent, Qt.color("#ffa635"), 0.82)
        iris = [mix(bg,honey,0.38), mix(bg,honey,0.68), honey, mix(honey,white,0.52)]
    }
    return [
        mix(bg, skin, 0.34), mix(bg, skin, 0.58), mix(bg, skin, 0.82), skin,
        ...iris,
        mix(bg, glass, 0.39), mix(bg, glass, 0.68), glass, white,
        mix(bg, rose, 0.47), rose, mix(rose, white, 0.32), mix(rose, white, 0.72)
    ].map(value => value.toString())
}

function ease(start, end, t) {
    const u = (t-start)/(end-start)
    return u<=0 ? 0 : u>=1 ? 1 : u*u*(3-2*u)
}

// A small, periodic value field. Keep surface texture attached to the eye as
// it grows. Independent samples per frame would look like TV static.
const grain = new Float32Array(4096)
for (let i=0; i<grain.length; ++i) grain[i] = 2*noise(i+47)-1

function field(x, y) {
    const a = floor(x), b = floor(y)
    const u = x-a, v = y-b
    const i = (b&63)*64, j = ((b+1)&63)*64
    const p = a&63, q = (a+1)&63
    return (grain[i+p]*(1-u)+grain[i+q]*u)*(1-v) + (grain[j+p]*(1-u)+grain[j+q]*u)*v
}

function shade(g, i, base, light) {
    const last = ramp.length-1
    // Stationary dithering breaks up long rows of identical characters.
    const level = light+grain[i&4095]*0.037
    g.chars[i] = ramp[level<=0 || light<=0 ? 0 : level>=1 ? last : (level*last+0.5)|0]
    g.inks[i] = base + (light>0.77 ? 3 : light>0.49 ? 2 : light>0.24 ? 1 : 0)
}

// Distances are measured in half eye widths. The lower lid moves less than
// the upper one. Both meet on a single curve during the blink.
function pose(t) {
    const blink = ease(4,4.10,t) - ease(4.15,4.39,t)
    const open = ease(0.76,3.02,t)*(1-blink)
    const dive = ease(5.4,33.4,t)
    const focus = 1-ease(5.2,7.2,t)
    const left = ease(2.35,2.51,t) - ease(3.33,3.50,t)
    const right = ease(3.33,3.50,t) - ease(4.88,5.09,t)
    const x = 0.127*right - 0.112*left + 0.008*focus*sin(t*2.1)
    const y = -0.02 - 0.023*left + 0.03*right - 0.045*blink + 0.006*focus*cos(t*1.75)
    const pupil = 0.096 + 0.026*ease(2.1,5.6,t) + 0.034*dive + 0.003*sin(t*2.7)*(1-dive)
    const zoom = exp(2.67*dive)*(1+0.045*ease(0,5.4,t))
    return {open, dive, x, y:y*focus, pupil, zoom, glint:1-ease(6,13,t), lift:0, stretch:1}
}

// [start, travel time, horizontal position, vertical position]. Small
// corrections between fixations keep the eye alive without moving the camera.
const targets = [
    [0.85,0.27, -0.27,-0.086], [2.03,0.18, -0.32,-0.035],
    [3.12,0.31,  0.23,-0.017], [4.44,0.19,  0.32, 0.026],
    [5.68,0.32,  0.10, 0.096], [6.95,0.25, -0.22, 0.071],
    [8.32,0.26, -0.03,-0.118], [9.86,0.21,  0.20,-0.102],
    [11.0,0.23,  0.32,-0.023], [12.4,0.31, -0.20, 0.012],
    [13.5,0.20, -0.30,-0.045], [14.7,0.34,  0.04, 0.081],
    [16.1,0.21,  0.00,-0.020]
]

function gazePose(t) {
    t %= gazeDuration
    let x = 0, y = -0.02
    for (const [start,travel,tx,ty] of targets) {
        if (t<start) break
        const k = ease(start,start+travel,t)
        x += (tx-x)*k
        y += (ty-y)*k
    }
    const phase = tau*t/gazeDuration
    x += 0.006*sin(7*phase)+0.002*sin(23*phase)
    y += 0.004*sin(5*phase)+0.002*sin(17*phase)
    let blink = 0
    for (const start of [3.06,7.73,12.36,15.90]) {
        const age = t-start
        if (age>=0 && age<0.34)
            blink = ease(0,0.10,age)-ease(0.14,0.34,age)
    }
    const open = (1-blink)*(0.984+0.012*cos(3*phase)-0.16*x*x)
    const pupil = 0.125+0.008*sin(4*phase)+0.004*sin(9*phase)
    // The lids track vertical gaze. The iris appears narrower at the sides.
    return {x, y:y-0.035*blink, open, pupil, zoom:1.04, glint:1,
            lift:0.37*(y+0.02), stretch:1/sqrt(1-1.45*x*x)}
}

function gaze(g,t) {
    const p = gazePose(t)
    eye(g,p,min(g.w*0.45,g.h*aspect*0.727)*p.zoom)
}

function lids(x, open, lift) {
    const width = max(0,1-x*x)
    const tilt = -0.055*x
    const arc = Math.pow(width,0.82)
    const closed = (0.105+lift)*arc + tilt
    const top = closed - open*arc*(0.461-0.055*x)
    const bottom = closed + open*arc*(0.153+0.04*x)
    return {top,bottom,arc}
}

function lashes(g, scale, open, lift) {
    for (let row=0; row<2; ++row) {
        const count = row ? 41 : 69
        for (let i=0; i<count; ++i) {
            const x = -0.95+1.9*(i+0.8*noise(i+94))/count
            const dx = x*scale
            if (abs(dx) > g.cx+scale*0.12) continue
            const lid = lids(x,open,lift)
            const y = row ? lid.bottom+0.016 : lid.top-0.008
            const length = (row ? 0.049 : 0.122)*(0.62+0.58*noise(i+183))*(0.58+0.42*lid.arc)
            const sway = 0.62*x+0.16*noise(i)-0.02
            const rise = row ? 1 : 0.86-1.86*open
            const steps = max(1,round(length*scale))
            for (let j=0; j<=steps; ++j) {
                const k = j/steps
                const px = dx + length*scale*k*(sway+0.26*k*x)
                const py = scale*(y+length*k*(rise+0.19*k))
                const ch = j===steps ? "'" : abs(sway)<0.22 ? "|" : sway*rise>0 ? "\\" : "/"
                g.put(g.cx+px,g.cy+py/aspect,ch, k>0.76 ? 1 : 0)
            }
        }
    }
}

// Short, angularly correlated filaments fan out from an uneven collarette.
// Fade the finest strands until they span several cells.
function fibers(x,y,r,pupil,detail) {
    const u = (r-pupil)/(0.338-pupil)
    const angle = (atan2(y,x)/tau+0.5)*64
    const coarse = field(angle,1+u*1.65)
    // Two rings of irregular stripes, interpolated across the angle seam.
    const mid = angle*2+coarse*0.85+u*1.6+128
    const q = mid|0
    const ray = grain[q&127]*(1-(mid-q))+grain[(q+1)&127]*(mid-q)
    const fine = angle*8+1.65*coarse+1.4*ray+u*3+512
    const k = fine|0
    const strand = grain[k&511]*(1-(fine-k))+grain[(k+1)&511]*(fine-k)
    const edge = abs(u-0.23-0.09*coarse-0.035*ray)
    const ring = edge<0.1 ? (1-edge*10) : 0
    const light = 0.58+0.25*ring+0.17*coarse+0.245*ray+detail*strand+0.105*y/r-0.17*u
    if (u<0.053) return light*ease(0,0.053,u)
    if (u>0.84) return light*(1-0.87*ease(0.84,1,u))
    return light
}

function eye(g,p,scale) {
    const pitch = aspect/scale
    const glint = p.glint
    const detail = 0.26*ease(85,350,scale)
    const pupil2 = p.pupil*p.pupil
    for (let col=0; col<g.w; ++col) {
        const x = (col-g.cx)/scale
        const ax = abs(x)
        const lid = lids(x,p.open,p.lift)
        const dx = (x-p.x)*p.stretch
        const crease = lid.top-0.021-(0.065+0.15*(1-p.open))*lid.arc
        const brow = -0.543+0.172*(x-0.19)*(x-0.19)
        const archWidth = 1/(0.064-0.028*x)
        const browWeight = ease(-0.95,-0.66,x)*(1-ease(0.77,1.04,x))
        const creaseWeight = 0.26*lid.arc
        const rimWeight = min(1,5*lid.arc)
        const corner = ease(0.54,1,ax)
        const fringe = 1-0.83*ease(0.72,1.23,ax)
        for (let row=0,i=col; row<g.h; ++row,i+=g.w) {
            const y = (row-g.cy)*pitch
            const a = y-lid.top, b = lid.bottom-y
            if (a>0 && b>0) {
                const dy = y-p.y, r2 = dx*dx+dy*dy
                let light, base
                if (glint>0) {
                    // The small window reflected on the curved cornea moves
                    // only part of the way with each saccade.
                    const hx = dx+0.118+0.39*p.x, hy = dy+0.136+0.35*p.y
                    const q = hx*hx+hy*hy
                    const k = (hx+0.070)*(hx+0.070)+(hy-0.066)*(hy-0.066)
                    if (q<0.004 || k<0.00048) {
                        const l = max(1-ease(0.0015,0.004,q),1-ease(0.00018,0.00048,k))
                        if (glint*l>0.3) {
                            shade(g,i,8,0.56+0.44*glint*l)
                            continue
                        }
                    }
                }
                // Space is composited first. Only the opening in the iris
                // reveals it, so a star cannot escape onto the lids.
                if (r2 < pupil2) continue
                if (r2 < 0.338*0.338) {
                    base = 4
                    light = fibers(dx,dy,sqrt(r2),p.pupil,detail)
                } else {
                    base = 8
                    const sclera = 0.87-0.23*ax-0.22*corner+0.066*field(18*x,18*y)
                    const vein = abs(field(x*11,y*30)+0.15*field(x*28,y*50))
                    if (vein < corner*0.10 || x < -0.891) base = 0
                    light = sclera*(0.70+0.30*ease(0.338,0.40,sqrt(r2)))
                }
                if (a<0.105) light *= 0.24+0.76*ease(0,0.105,a)
                if (b<0.052) light *= 0.54+0.46*ease(0,0.052,b)
                shade(g,i,base,light)
            } else {
                const rim = a<0 ? -a : -b
                const d = y<0 ? -y : y
                let hairs = 0
                if (y<-0.29 && browWeight>0) {
                    const arch = abs(y-brow+0.012*field(7*x,14*y))
                    if (arch*archWidth < 1) hairs = (1-arch*archWidth)*browWeight
                }
                const texture = 0.09*field(x*10,y*10)+0.073*field(x*53,y*58)
                let light = 0.52 + texture - 0.095*x - 0.195*d
                if (rim<0.114) light += 0.155*(1-abs(rim-0.052)*16)
                if (a<0 && rim<0.22) light -= (1-ease(0,0.045,abs(y-crease)))*creaseWeight
                if (b<0 && rim<0.09) light -= (1-ease(0,0.026,abs(-b-0.062*lid.arc)))*0.17*lid.arc
                if (rim<0.04) light -= (1-ease(0.01,0.04,rim))*(a<0 ? 0.38 : 0.20)*rimWeight
                light *= fringe*(d<0.46 ? 1 : 1-0.92*ease(0.46,0.82,d))
                if (hairs>0.21 && noise(col+row*5)>0.78-hairs) {
                    g.chars[i] = x<0.24 ? "/" : "\\"
                    g.inks[i] = 0
                } else shade(g,i,0,light*(1-0.8*hairs))
            }
        }
    }
    if (p.zoom<2.65) lashes(g,scale,p.open,p.lift)
}

function nebula(g,t,p,size) {
    // Stretch a round cloud into two lobes and a tapered point in its own
    // coordinates. The wisps and luminous ridges travel with that surface.
    const morph = ease(10,34.5,t)
    const bloom = ease(9,16.5,t)
    const radius = size*(0.019+0.217*p.dive*p.dive*(1.65-0.65*p.dive))*(1+0.033*morph*sin(2.63*t))
    const cx = g.cx+radius*0.065*sin(t*0.34)
    const cy = g.cy+radius/aspect*(0.04*sin(t*0.51)-0.09*morph)
    const x0 = max(0,floor(cx-1.55*radius)), x1 = min(g.w,cx+1.55*radius)
    const y0 = max(0,floor(cy-1.55*radius/aspect)), y1 = min(g.h,cy+1.55*radius/aspect)
    for (let col=x0; col<x1; ++col) {
        const x = (col-cx)/radius
        const shape = morph*(1.22*Math.pow(abs(x),2/3)-0.51)
        for (let row=y0; row<y1; ++row) {
            const y = (row-cy)*aspect/radius
            const v = y*(1+0.30*morph)+shape
            const d = sqrt(x*x+v*v)
            if (d>1.52) continue
            const swirl = field(2.2*x+t*0.045,2.6*y)
            const fog = field(5.6*x+swirl,5.6*y-t*0.07)
            const dust = field(15*x+1.4*fog,15*y+swirl+t*0.12)
            const gas = 0.52*swirl+0.29*fog+0.19*dust
            const s = d+0.135*gas
            const haze = max(0,1-abs(s-0.89)*1.96)
            const rim = max(0,1-abs(s-0.97-0.048*dust)*9)
            const thread = max(0,1-abs(fog+0.39*dust)*5)
            const core = max(0,1-d*1.9)
            const body = (1-ease(0.72,1.16,s))*(0.41+0.51*gas+0.19*thread+0.28*core)
            const light = body+haze*(0.22+0.23*thread+0.16*dust)+rim*(0.27+0.25*fog)
            shade(g,row*g.w+col,12,light*bloom)
        }
    }
}

function flare(g,x,y,size) {
    for (let j=1; j<=size; ++j) {
        for (const sign of [-1,1]) {
            g.put(x+sign*j,y,j===size ? "." : "-",j===1 ? 10 : 8)
            if (j*aspect<=size+0.5) g.put(x,y+sign*j,"|",j===1 ? 10 : 8)
        }
    }
    g.put(x,y,"@",11)
}

function sky(g,t,p) {
    const light = ease(6.5,11,t)
    const count = min(3200,round(g.w*g.h*0.235))
    const elapsed = t-6.5
    const distance = 0.012*elapsed + 0.73*p.dive + 0.04*max(0,t-30)
    // Perspective projection. Each star starts behind the far plane and
    // fades in there again once it has passed the viewer.
    for (let i=0; i<count; ++i) {
        const z = 1-((0.5+grain[i]*0.5+distance*(0.91+0.3*grain[i+93]))%1)
        const x = grain[i+377]/(2*z)
        if (x < -0.5 || x > 0.5) continue
        const y = grain[(i+1001)&4095]/(2*z)
        if (y < -0.5 || y > 0.5) continue
        const col = round(g.cx+x*g.w), row = round(g.cy+y*g.h)
        if (col<0 || row<0 || col>=g.w || row>=g.h) continue
        const index = row*g.w+col
        const power = 0.5+0.5*grain[(i+2783)&4095]
        const shimmer = 0.78+0.22*sin(t*(1.3+2.1*power)+i)
        const value = light*min(1,(1-z)*8)*(0.195+1.14*power**4)*shimmer
        if (value<0.065 || (g.chars[index]!==" " && value<0.65)) continue
        if (value>1.095) flare(g,col,row,2+i%3)
        else {
            g.chars[index] = value>0.8 ? "*" : value>0.51 ? "+" : value>0.29 ? ":" : "."
            g.inks[index] = value>0.8 ? 11 : value>0.48 ? (i%3 ? 10 : 7) : value>0.25 ? 9 : 8
        }
    }
}

function streak(g,age,x,y,vx,vy,tail) {
    if (age<0 || age>1) return
    const headX = (x+vx*age)*g.w, headY = (y+vy*age)*g.h
    const dx = g.w*tail*(vx>0 ? 1 : -1), dy = g.h*tail*vy/abs(vx)
    const length = max(3,round(max(abs(dx),abs(dy))))
    for (let j=length; j>0; --j) {
        const u = j/length
        const ch = u>0.62 ? "." : u>0.26 ? ":" : "+"
        g.put(headX-dx*u,headY-dy*u,ch,u>0.62 ? 8 : u>0.26 ? 9 : 10)
    }
    g.put(headX,headY,"*",11)
}

function draw(g,t) {
    const p = pose(t)
    const size = min(g.w,g.h*aspect)
    const diagonal = Math.hypot(g.cx,g.cy*aspect)
    const span = min(g.w*0.45,g.h*aspect*0.727)
    // Also clear the farthest corner on portrait and ultra-wide outputs.
    const scale = (span+max(0,diagonal*0.45-span)*p.dive)*p.zoom
    if (t>9) nebula(g,t,p,size)
    if (t>6.5) {
        sky(g,t,p)
        streak(g,(t-30)/1.45,1.04,0.04,-1.35,0.73,0.14)
        streak(g,(t-34)/1.08,-0.05,0.25,1.32,0.58,0.12)
        streak(g,(t-35.5)/6.2,1.05,0.10,-1.4,0.22,0.22)
        streak(g,(t-39.0)/1.31,0.79,-0.04,-1.02,1.07,0.17)
    }
    if (scale*p.pupil < diagonal+scale*abs(p.y))
        eye(g,p,scale)
}

const variants = [
    { name:"Wandering gaze", ru:"Взгляд", draw:gaze, palette:gazePalette, duration:gazeDuration, still:0, incremental:true },
    { name:"Eye → Space", ru:"Глаз → Космос", draw, palette, duration:42, still:5.2 }
]
