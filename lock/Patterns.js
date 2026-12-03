// Coordinates are character cells. Project circular shapes at a 2:1 aspect ratio.
const tau = Math.PI * 2
const {sin, cos, floor, abs, min, max} = Math
function wrap(n, size) { return (n % size + size) % size }
function noise(n) { return wrap(sin(n * 127.1 + 31.7) * 43758.5, 1) }

function polar(g, angle, radius, ch) {
    g.put(g.cx + 2 * radius * cos(angle), g.cy + radius * sin(angle), ch)
}
function curve(g, fn) {
    for (let i = 0; i < 220; i++) fn(tau*i/220)
}
function rain(g) {
    for (let x = 0; x < g.w; x += 2) {
        const head = floor(noise(x)*g.h) + g.t*(1+x%3)
        for (let j=0; j<5; j++) g.put(x, wrap(head-j,g.h), "1|:.. "[j])
    }
}
function waves(g) {
    for (let x=0; x<g.w; x++)
        for (let y=-3; y<g.h+3; y+=6) g.put(x,y+3*sin(x/9+g.t/6),"~")
}
function rings(g) {
    for (let r=wrap(g.t/3,5); r<g.w/2+g.h/2; r+=5)
        curve(g,a=>polar(g,a,r,"."))
}
function spiral(g) {
    for (let i=0; i<340; i++) polar(g,i/16+g.t/12,i*g.h/850,"+")
}
function radar(g) {
    for (let r=0; r<g.cy; r+=0.45) {
        polar(g,g.t/12,r,"/")
        polar(g,(g.t-2)/12,r,".")
    }
    curve(g,a=>polar(g,a,g.cy*0.92,":"))
    for (let i=0; i<16; i++)
        if (wrap(g.t/12-i,tau)<1.8) polar(g,i,g.cy*noise(i),"*")
}
function snow(g) {
    for (let i=0; i<90; i++)
        g.put(wrap(noise(i)*g.w+3*sin(g.t/12+i),g.w),wrap(i*13+g.t*(0.3+noise(i)),g.h),i%5?"." : "*")
}
function warp(g) {
    for (let i=0; i<90; i++) {
        const depth = wrap(noise(i)+g.t/75,1)
        polar(g,i*2.4,depth*depth*g.h,depth>0.7?"*":".")
    }
}
function comets(g) {
    for (let i=0; i<16; i++)
        for (let j=0; j<7; j++)
            g.put(wrap(i*31+g.t*2-j,g.w),wrap(i*19+g.t-j/2,g.h),j===0?"*":".")
}
function helix(g) {
    for (let y=0; y<g.h; y++) {
        const dx = sin(y/4-g.t/7)*g.w/4
        g.put(g.cx-dx,y,"o")
        g.put(g.cx+dx,y,"+")
        if (y%4===0)
            for (let x=g.cx-abs(dx); x<g.cx+abs(dx); x+=2) g.put(x,y,"-")
    }
}
function scope(g) {
    for (let x=0; x<g.w; x++) {
        const u=wrap(x-g.t,30)
        const beat=max(0,1-abs(u-12)/3)-0.5*max(0,1-abs(u-16)/2)
        for (let y=6; y<g.h; y+=14) g.put(x,y-6*beat,u<10?"_":"*")
    }
}
function equalizer(g) {
    for (let x=1; x<g.w; x+=4) {
        const height=(1+sin(x/9+g.t/4)*cos(x/5-g.t/8))*g.h*0.4
        for (let i=0; i<height; i+=2) {
            g.put(x,g.h-1-i,"=")
            g.put(x+1,g.h-1-i,"=")
        }
    }
}
function tunnel(g) {
    for (let i=0; i<8; i++) {
        const size=Math.pow(wrap(i/8+g.t/95,1),2)
        const dx=size*g.cx, dy=size*g.cy
        for (let side of [-1,1]) {
            for (let x=-dx; x<=dx; x++) g.put(g.cx+x,g.cy+side*dy,"-")
            for (let y=-dy; y<=dy; y++) g.put(g.cx+side*dx,g.cy+y,"|")
        }
    }
}
function lissajous(g) {
    curve(g,a=>g.put(g.cx+g.cx*0.9*sin(3*a+g.t/14),g.cy+g.cy*0.9*sin(2*a),"*"))
}
function petals(g) {
    curve(g,a=>polar(g,a+g.t/35,g.cy*0.95*cos(5*a),"+"))
}
function galaxy(g) {
    for (let i=0; i<350; i++) {
        const r=noise(i)*g.cy
        polar(g,(i%3)*tau/3+r/6+noise(i+11)/2+g.t/35,r,".")
    }
}
function orbits(g) {
    for (let i=1; i<=5; i++) {
        const track=a=>[g.cx+g.cx*i/6*cos(a),g.cy+g.cy*i/7*sin(a)]
        for (let k=0; k<60; k++) g.put(...track(k*tau/60),".")
        g.put(...track(g.t/(3+i)+i),"@")
    }
}
function highway(g) {
    for (let y=1; y<=g.cy; y++) {
        for (let lane=-3; lane<=3; lane++) g.put(g.cx+lane*y,g.cy+y,lane<0?"/":lane>0?"\\":"|")
        if (floor(80/y+g.t/3)%5===0)
            for (let x=g.cx-3*y; x<g.cx+3*y; x+=2) g.put(x,g.cy+y,"-")
    }
}
function dunes(g) {
    for (let x=0; x<g.w; x++)
        for (let i=1; i<=4; i++)
            g.put(x,g.h*i/5+3*sin(x/(6+i)+g.t/(4+i))+2*cos(x/13+i),i%2?"_":"~")
}
function fireworks(g) {
    for (let i=0; i<5; i++) {
        const age=wrap(g.t+11*i,38)
        const cycle=floor((g.t+11*i)/38)
        const x=noise(cycle+71*i)*g.w, y=noise(cycle+23*i+1)*g.h/2
        for (let j=0; j<18; j++)
            g.put(x+cos(j*tau/18)*age/2,y+sin(j*tau/18)*age/4+age*age/180,age<20?"*":".")
    }
}
function swarm(g) {
    for (let i=0; i<100; i++) {
        const group=i%4
        g.put(g.cx+g.cx*0.7*sin(g.t/17+group)+5*cos(i+g.t/7),
              g.cy+g.cy*0.7*cos(g.t/23+group)+3*sin(2*i+g.t/6),"+")
    }
}
function checker(g) {
    for (let y=0; y<g.h; y++)
        for (let x=0; x<g.w; x+=2)
            if ((floor((x+g.t)/8)+floor((y+g.t/3)/4))%2===0) g.put(x,y,":")
}
function bubbles(g) {
    for (let i=0; i<18; i++) {
        const r=1+i%4, x=noise(i)*g.w+2*sin(i+g.t/8)
        const y=g.h+r-wrap(i*11+g.t*(0.3+r/6),g.h+2*r)
        for (let k=0; k<24; k++) g.put(x+2*r*cos(k*tau/24),y+r*sin(k*tau/24),"o")
    }
}
function pendulums(g) {
    for (let i=0; i<16; i++) {
        const x=i*g.w/15, angle=sin(g.t/(5+i/4))*0.8, len=g.h*(0.35+i/45)
        for (let r=0; r<len; r++) g.put(x+r*sin(angle),r*cos(angle),".")
        g.put(x+len*sin(angle),len*cos(angle),"O")
    }
}
function ticker(g) {
    const alphabet="0123456789ABCDEF"
    for (let y=1; y<g.h; y+=3)
        for (let x=0; x<g.w; x++) {
            const pos=x+g.t*(y%2?1:-1)
            if (wrap(pos,12)<6) g.put(x,y,alphabet[floor(noise(pos+79*y)*16)])
        }
}
function cube(g) {
    const vertices=[]
    for (let i=0; i<8; i++) {
        const x=(i&1)?1:-1, y=(i&2)?1:-1, z=(i&4)?1:-1
        const a=g.t/16, b=g.t/24, depth=x*sin(a)+z*cos(a)
        const scale=g.cy*1.7/(3+y*sin(b)+depth*cos(b))
        vertices.push([g.cx+2*scale*(x*cos(a)-z*sin(a)),g.cy+scale*(y*cos(b)-depth*sin(b))])
    }
    for (let i=0; i<8; i++)
        for (const bit of [1,2,4]) {
            if (i&bit) continue
            const [x,y]=vertices[i], [u,v]=vertices[i|bit]
            for (let j=0; j<=50; j++) g.put(x+(u-x)*j/50,y+(v-y)*j/50,"+")
        }
}
function stamp(g, x, y, lines) {
    for (let row = 0; row < lines.length; row++) {
        for (let col = 0; col < lines[row].length; col++) {
            const ch = lines[row][col]
            if (ch !== " ") g.put(x + col, y + row, ch)
        }
    }
}

function cloudBank(g) {
    const cloud = ["    .--.", " .-(    )-.", "(___.______)"]
    for (let i = 0; i < 5; i++) {
        const x = wrap(i * 29 + g.t / (3 + i % 2), g.w + 14) - 13
        stamp(g, x, i % 3, cloud)
    }
}

function thunderstorm(g) {
    cloudBank(g)
    for (let i = 0; i < 85; i++) {
        const y = wrap(i * 17 + 2 * g.t, max(1, g.h - 5))
        g.put(wrap(noise(i) * g.w - y / 2, g.w), 5 + y, "/")
    }
    const phase = g.t % 52
    if (phase < 5) {
        const x = noise(floor(g.t / 52)) * g.w
        for (let y = 4; y < min(g.h - 2, 6 + 5 * phase); y++)
            g.put(x - y / 2 + y % 5, y, y % 5 ? "/" : "_")
    }
}

function tornado(g) {
    cloudBank(g)
    for (let y = 5; y < g.h; y++) {
        const width = 1 + 0.24 * g.w * (1 - y / g.h) ** 2
        const center = g.cx + 0.19 * g.w * sin(g.t / 18 + y / g.h)
        for (let i = 0; i < 6; i++) {
            const angle = y / 2 + g.t / 3 + i * tau / 6
            g.put(center + width * cos(angle), y, sin(angle) > 0 ? "=" : ".")
        }
    }
}

function hail(g) {
    const ground = g.h - 3
    for (let x = 0; x < g.w; x++) g.put(x, ground + 1, "_")
    for (let i = 0; i < 38; i++) {
        const age = wrap(g.t + i * 17, 30)
        const height = age < 18 ? ground * (1 - (age / 18) ** 2)
            : ground * 0.24 * sin((age - 18) * Math.PI / 12)
        g.put(wrap(noise(i) * g.w + age / 3, g.w), ground - height, age < 18 ? "o" : ".")
    }
}

function aurora(g) {
    for (let x = 0; x < g.w; x++) {
        const top = g.h * (0.24 + 0.12 * sin(x / 13 + g.t / 19))
        const length = 2 + g.h * (0.19 + 0.18 * sin(x / 8 - g.t / 12))
        for (let y = 0; y < length; y += 2)
            g.put(x, top + y, y > length / 2 ? "." : ":")
        g.put(x, g.h * 0.86 - abs(10 - x % 20) / 2, "^")
    }
}

function autumn(g) {
    for (let i = 0; i < 30; i++) {
        const angle = g.t / 5 + i
        const x = wrap(noise(i) * g.w + g.t + 4 * sin(angle), g.w)
        const y = wrap(i * 13 + g.t / 2 + 2 * cos(angle), g.h)
        stamp(g, x, y, [sin(angle) > 0 ? "<)" : "(/"])
    }
}

function lighthouse(g) {
    const x = floor(g.w * 0.18), y = floor(g.h * 0.62)
    const sweep = sin(g.t / 13)
    for (let i = 0; i < g.w; i += 2) {
        g.put(x + i * sweep, y - i * 0.09, ".")
        g.put(x + i * sweep, y + i * 0.06, ".")
    }
    stamp(g, x - 2, y - 1, [" /^\\", "[ * ]", " | |", " | |", "_|_|_"])
    for (let col = 0; col < g.w; col++)
        g.put(col, g.h - 3 + sin(col / 5 - g.t / 3), "~")
}

function aquarium(g) {
    for (let i = 0; i < 10; i++) {
        const direction = i % 2 ? 1 : -1
        const x = wrap(i * 21 + direction * g.t * (1 + i % 3) / 2, g.w + 8) - 7
        stamp(g, x, noise(i + 1) * g.h + sin(g.t / 5 + i), [direction > 0 ? "><((o>" : "<o))><"])
    }
    for (let i = 0; i < 22; i++)
        g.put(i * 17 % g.w + sin(g.t / 4 + i), wrap(i * 13 - g.t, g.h), "o")
}

function railway(g) {
    cloudBank(g)
    const y = g.h - 8
    for (let x = 0; x < g.w; x++) g.put(x, y + 4, x % 3 ? "=" : "#")
    const body = ["                 __", ".-------.  .----|  |", "| [] [] |--| [] |__|>", "'-o---o-'  '-o--o-'"]
    const x = wrap(g.t * 2, g.w + 23) - 21
    stamp(g, x, y, body)
    for (let i = 1; i <= 7; i++)
        g.put(x + 18 - i * 2, y - i / 2 + sin(g.t / 3 + i), i < 4 ? "o" : ".")
}

function migration(g) {
    cloudBank(g)
    for (let flock = 0; flock < 3; flock++) {
        for (let i = -4; i <= 4; i++) {
            const x = wrap(g.t + flock * 37 - abs(i) * 4, g.w + 4) - 3
            const y = g.h * (0.30 + 0.22 * flock) + i + sin(g.t / 8 + flock)
            stamp(g, x, y, [(floor(g.t / 2) + i) % 2 ? "\\/" : "/\\"])
        }
    }
}

function volcano(g) {
    const peak = floor(g.h * 0.48)
    for (let y = peak; y < g.h; y++) {
        const slope = (y - peak) * 1.5 + 2
        g.put(g.cx - slope, y, "/")
        g.put(g.cx + slope, y, "\\")
        g.put(g.cx + (y - peak) * 0.4 + sin(y / 2 - g.t / 4), y, "~")
    }
    for (let i = 0; i < 45; i++) {
        const age = wrap(g.t + i * 7, 30) / 30
        g.put(g.cx + (noise(i) - 0.5) * age * g.w * 0.6,
              peak - 4 * age * (1 - age) * peak * (0.3 + noise(i + 1) * 0.7), "*")
    }
}

function balloons(g) {
    cloudBank(g)
    for (let i = 0; i < 5; i++) {
        const x = wrap(i * 27 + g.t / 4 + 2 * sin(g.t / 12 + i), g.w + 8) - 7
        const y = g.h - wrap(i * 13 + g.t / (4 + i), g.h + 6)
        stamp(g, x, y, [" .---.", "(  |  )", " '---'", "  \\ /", "  [_]"])
    }
}

function jellyfish(g) {
    for (let i = 0; i < 7; i++) {
        const phase = g.t / 5 + i
        const x = noise(i + 2) * g.w + 3 * sin(phase / 3)
        const y = wrap(g.h - g.t / (3 + i % 3) + i * 13, g.h + 12) - 6
        const r = 3 + (1 + sin(phase)) * 1.6
        for (let j = -5; j <= 5; j++) {
            const arch = cos(j * Math.PI / 10)
            g.put(x + j * r / 5, y - 2 * arch, "▰", 11 + j)
            if (j % 2 === 0) {
                for (let k = 1; k <= 5 + i % 3; k++)
                    g.put(x + j + sin(phase + k / 2) * k / 4, y + k, "⠇", 10 + k + j)
            }
        }
    }
}

function eclipse(g) {
    const r = max(2, g.h * 0.31)
    const moon = 2.3 * sin(g.t / 43)
    for (let y = 0; y < g.h; y++) {
        for (let x = 0; x < g.w; x++) {
            const dx = (x - g.cx) / (2*r), dy = (y - g.cy) / r
            const d = Math.hypot(dx, dy)
            const flame = sin(13 * Math.atan2(dy, dx) + g.t / 6)
            if (Math.hypot(dx - moon, dy + 0.05) < 0.88) continue
            if (d < 0.96) g.put(x, y, d < 0.75 ? "▓" : "█", 3 + 7*d + 2*flame)
            else if (d < 1.18 + 0.14*flame) g.put(x, y, d < 1.08 ? "▒" : "⠂", 12 + 6*flame)
        }
    }
}

function lanterns(g) {
    for (let i = 0; i < 18; i++) {
        const x = noise(i + 9)*g.w + 2*sin(g.t/9+i)
        const y = g.h - wrap(g.t/(2+i%4) + 13*i, g.h+5)
        g.put(x, y-1, "╥", i*3)
        g.put(x-1, y, "❨", i*3+4)
        g.put(x, y, "▣", 12+2*sin(g.t+i))
        g.put(x+1, y, "❩", i*3+4)
        g.put(x, y+1, "╨", i*3)
        g.put(x+sin(g.t/3+i), y+2, "╵", i*3+2)
    }
}

function neonCanal(g) {
    const water = floor(g.h*0.67)
    for (let x = 0; x < g.w; x++) {
        const world = x + floor(g.t/3), tower = floor(world/7)
        const roof = water - 3 - floor(noise(tower+1)*water*0.8)
        const col = world%7
        g.put(x, roof, "━", tower*5)
        for (let y = roof+1; y < water; y++) {
            if (!col) g.put(x, y, "┃", tower*5)
            if ((col===2 || col===4) && y%3===0 && noise(tower+y)>0.25)
                g.put(x, y, "▪", tower*5+y)
        }
        for (let j=1; j<min(water-roof,g.h-water); j+=2)
            if (sin(x/2+j+g.t/3)>0) g.put(x+sin(j+g.t/4)*2,water+j,"≈",tower*5+j)
    }
}

function moths(g) {
    const lampX = g.cx + g.w*0.21*sin(g.t/30)
    const lampY = g.cy + g.cy*0.5*cos(g.t/23)
    g.put(lampX, lampY, "✹", 15)
    for (let i=0; i<22; i++) {
        const a = g.t/(6+i%5)+i, r = 2+noise(i)*g.cy
        const x = lampX + 2*r*cos(a), y = lampY + r*sin(a*1.2)
        const open = (floor(g.t/2)+i)%2
        g.put(x-1,y,open ? "◜":"⡜",i*3)
        g.put(x,y,"•",14)
        g.put(x+1,y,open ? "◝":"⢣",i*3+1)
    }
}

function loom(g) {
    for (let x=0; x<g.w; x++) {
        for (let i=0; i<7; i++) {
            const a=x/9+g.t/8+i*tau/7
            const y=g.cy+g.cy*0.76*sin(a)
            g.put(x,y,cos(a)>0 ? "╱":"╲",i*3+x/12)
            g.put(x,y+1,"⠒",i*3+x/12+2)
        }
    }
}

function saturn(g) {
    const r=max(2,g.h/4)
    function ring(front) {
        for (let lane=0; lane<4; lane++)
            for (let j=0; j<120; j++) {
                const a=j*tau/120+g.t/40
                if ((sin(a)>0)!==front || (j+lane)%9===0) continue
                const dx=(3+lane/5)*r*cos(a)
                g.put(g.cx+dx,g.cy+r*0.43*sin(a)-dx*0.19,"⠶",lane*4+j/11)
            }
    }
    ring(false)
    for (let y=-Math.floor(r); y<=r; y++) {
        const edge=2*Math.sqrt(r*r-y*y)
        for (let x=-floor(edge); x<=edge; x++)
            g.put(g.cx+x,g.cy+y,"▓",10+y+2*sin(x/8+g.t/9))
    }
    ring(true)
}

function waterfall(g) {
    const pool=floor(g.h*0.76)
    for (let x=0; x<g.w; x++) {
        const lip=3+floor(2*sin(x/11))
        g.put(x,lip,"▀",2+x/12)
        if (cos(x/7)<-0.35) continue
        for (let y=lip+1; y<pool; y++) {
            const depth=wrap(y-g.t*(1+x%3)+floor(noise(x)*11),11)
            if (depth<5) g.put(x,y,depth<2?"┃":"┆",7+depth*2+x/15)
        }
        const spray=sin(g.t/3+x/2)
        g.put(x,pool+spray*2,"⠿",15+4*spray)
        if (x%3===0) g.put(x,pool+3+2*cos(x/7-g.t/4),"∽",x/6)
    }
}

function geodes(g) {
    for (let i=0; i<12; i++) {
        const base=noise(i+3)*g.w
        const length=(0.32+0.68*(1+sin(g.t/24+i))/2)*g.h*0.74
        const lean=(noise(i+8)-0.5)*0.8
        for (let j=0; j<length; j++) {
            const x=base+lean*j, y=g.h-1-j
            const edge=min(j/3+1,(length-j)/2,3.5)
            g.put(x-edge,y,"╱",i*3)
            g.put(x,y,"│",i*3+4)
            g.put(x+edge,y,"╲",i*3+8)
        }
        g.put(base+lean*length,g.h-1-length,"✧",15)
    }
}

function tidePools(g) {
    for (let i=0; i<12; i++) {
        const age=wrap(g.t+17*i,42)
        const cycle=floor((g.t+17*i)/42)
        const x=noise(i+cycle*31)*g.w, y=noise(20+i+cycle*37)*g.h
        if (age<8) {
            g.put(x,y-8+age,"♦",12+i)
            continue
        }
        for (let k=0; k<54; k++) {
            const a=k*tau/54, radius=(age-8)/2
            g.put(x+radius*cos(a),y+0.36*radius*sin(a),age<16?"✧":"⠒",age/2+i)
        }
    }
}

function solarSails(g) {
    for (let i=0; i<9; i++) {
        const x=wrap(g.t*(1+i%3)/2+i*31,g.w+16)-8
        const y=noise(i+2)*g.h+2*sin(g.t/9+i)
        for (let j=0; j<5; j++) {
            g.put(x-j,y-j,j%2?"╲":"◢",3*i+j)
            g.put(x-j,y+j,j%2?"╱":"◥",3*i+j+4)
            g.put(x-5-j,y+sin(g.t/3+i+j),"⠂",3*i+j+8)
        }
        g.put(x+1,y,"◆",3*i+12)
    }
}

function dandelions(g) {
    for (let i=0; i<7; i++) {
        const x=noise(i+1)*g.w, stem=g.h*(0.22+noise(i)*0.42)
        const bend=3*sin(g.t/13+i)
        for (let j=0; j<stem; j++) g.put(x+bend*(j/stem)**2,g.h-1-j,"│",i+2)
        for (let j=0; j<16; j++) {
            const a=tau*j/16, age=wrap(g.t+5*j+9*i,70)
            const drift=max(0,age-41)
            g.put(wrap(x+bend+4*cos(a)+drift,g.w),g.h-stem+2*sin(a)-drift/3,
                  drift>0?"⚬":"✳",9+j/2+drift/4)
        }
    }
}

// Parametric traces. The tip writes the curve and the trail fades behind it.
function trace(path, duration, nib) {
    return g => {
        const time = g.t / 17
        for (let i = 0; i <= 300; i++) {
            const u = time + duration * (i / 300 - 1)
            const [x, y] = path(u, time)
            g.put(g.cx + x * g.cx * 0.85, g.cy + y * g.cy * 0.85,
                  i === 300 ? "◆" : nib[Math.floor(i / 101)], i / 13 + time)
        }
    }
}
const butterflyTrace = trace((u,t) => {
    const radius = (1 + 0.48*cos(4*u) + 0.25*sin(7*u+t/3)) / 1.7
    return [radius*sin(u), radius*cos(u)]
}, tau, "⠁⠒✧")
const rollingCoin = trace((u,t) => [0.7*cos(u)+0.3*cos(5*u+t), 0.7*sin(u)-0.3*sin(5*u+t)], tau, "·∘○")
const trefoilKnot = trace((u,t) => [(sin(u)+2*sin(2*u))/3, ((cos(u)-2*cos(2*u))*cos(t/4)+sin(3*u)*sin(t/4))/3], tau, "⠂∷╳")
const mobiusEdge = trace((u,t) => [cos(u)*(0.68+0.3*cos(u/2+t)), 0.42*sin(u)+0.48*sin(u/2+t)], 2*tau, "·┈≋")
const windingSpring = trace((u,t) => [0.82*sin(u/5)+0.15*cos(5*u), 0.4*cos(u/5)+0.5*sin(5*u+t)], 9, "⠂∘◌")
const astroid = trace((u,t) => [cos(u)**3*cos(t/4)-sin(u)**3*sin(t/4), cos(u)**3*sin(t/4)+sin(u)**3*cos(t/4)], tau, "·◇◆")
const rollingEight = trace((u,t) => [sin(u)/(1+cos(u)**2), 1.8*sin(u)*cos(u)/(1+cos(u)**2)+0.12*sin(t+3*u)], tau, "·∶∞")
const coilCone = trace((u,t) => [cos(7*u+t)*(0.5+0.45*sin(u)), 0.9*sin(u)+0.08*sin(7*u+t)], tau, "·┄⌁")
const heartPulse = trace((u,t) => [sin(u)**3*(0.87+0.12*cos(3*t)), -(13*cos(u)-5*cos(2*u)-2*cos(3*u)-cos(4*u))/18], tau, "·⠶♥")
const scallop = trace((u,t) => [cos(u)*(0.65+0.32*cos(9*u+t)), sin(u)*(0.65+0.32*cos(9*u+t))], tau, "·∘✿")
const foldedRibbon = trace((u,t) => [0.9*Math.asin(sin(u))/1.57, 0.68*Math.asin(sin(3*u+t))/1.57+0.2*cos(u)], tau, "·╱╲")
const harmonograph = trace((u,t) => [0.55*sin(2*u)+0.42*cos(3.1*u+t/4), 0.58*cos(2.05*u)+0.39*sin(4*u)], 10, "·∷⊹")

// Sample moving level curves on a square-cell lattice.
function contours(field, ink) {
    return g => {
        const scale = max(2,g.h/6)
        const t = g.t/13
        for (let y=0; y<g.h; y++)
            for (let x=0; x<g.w; x+=2) {
                const v = field((x-g.cx)/(2*scale),(y-g.cy)/scale,t)
                const edge = abs(v-Math.round(v))
                if (edge < 0.19) g.put(x,y,ink[min(2,floor(edge*16))],7*v+t)
            }
    }
}
const topography = contours((x,y,t) => 2*sin(x+t/4)+cos(2*y-t/5)+sin(x+y),"━⠶·")
const oilFilm = contours((x,y,t) => sin(x*x+y+t/3)+2*cos(y+sin(x-t/2)),"▓▒░")
const magneticDipole = contours((x,y,t) => 4/(0.4+Math.hypot(x-sin(t),y-1))-4/(0.4+Math.hypot(x+sin(t),y+1)),"⊕∷·")
const crosshatch = contours((x,y,t) => abs(sin(2*x+t/3))+abs(sin(2*y-t/2)),"╬┼·")
const caustics = contours((x,y,t) => 2*abs(sin(x+cos(y+t))+sin(y+cos(x-t/2))),"✦⠶·")
const fissures = contours((x,y,t) => 2*x+abs(sin(y*3+t/2))+0.5*abs(sin(y*5+t)),"┃╎·")
const sonicBoom = contours((x,y,t) => Math.hypot(x-sin(t)*2,y)+0.85*x-t/2,"❯›·")
const wovenTiles = contours((x,y,t) => 2*cos(x+t/5)*cos(y-t/4)+sin(2*x)*sin(2*y),"▦▪·")
const hourglassField = contours((x,y,t) => x*x-0.65*y*y+sin(t)/2,"⋮∷·")
const marbleVeins = contours((x,y,t) => y+0.8*sin(2*x+t/3+sin(2*y-t/6))+0.2*sin(5*x),"≋≈·")
const hexField = contours((x,y,t) => max(abs(x+sin(t)),abs((x+sin(t))/2)+abs(y*0.86))-t/3,"⬡∘·")
const polarShutters = contours((x,y,t) => 2*Math.atan2(y,x)+sin(Math.hypot(x,y)*2-t),"╱┄·")

// Each moving silhouette has its own route and alternates between two poses.
function procession(poses, route, count) {
    return g => {
        for (let i=0; i<count; i++) {
            const t=g.t/9+i*3.7
            const [u,v]=route(t,i)
            const sprite=poses[(floor(t*2)+i)%2]
            const x=wrap(u,1)*(g.w+sprite[0].length)-sprite[0].length
            const y=wrap(v,1)*(max(1,g.h-sprite.length))
            for (let j=0; j<sprite.length; j++)
                for (let k=0; k<sprite[j].length; k++)
                    if (sprite[j][k]!==" ") g.put(x+k,y+j,sprite[j][k],i*5+j*3+k/2)
        }
    }
}
const bats = procession([["╲ ∧ ╱"," ╲▴╱ "],["╭─∧─╮","  ▴  "]],(t,i)=>[t/8,noise(i)+0.13*sin(t*2)],12)
const seedPods = procession([[" ╱┬╲","  ╵ "],[" ─┬─","  ╵ "]],(t,i)=>[noise(i)+0.13*sin(t),t/9],15)
const skaters = procession([[" ○╮","╱╰━"],["╭○ ","━╯╲"]],(t,i)=>[0.5+0.44*sin(t/2+i),0.5+0.42*sin(t+i)],7)
const submarines = procession([["  ╷   ","◁(▣▣)▷"],["  ╻   ","⋖(▣▣)▷"]],(t,i)=>[t/14,noise(i+1)+0.06*sin(t)],5)
const rovers = procession([["  ┌╱ ","▐▤▤▸ "," ◉◉◉ "],["  ┌─ ","▐▤▤▸ "," ◎◎◎ "]],(t,i)=>[t/15,0.25+0.13*i+0.025*sin(4*t)],5)
const spinningKeys = procession([["◈━━┯┓"],["◇──┷┛"]],(t,i)=>[0.5+0.42*cos(t/2+i),0.5+0.4*sin(t/3+i)],10)
const willowWisps = procession([[" ⡠✧"],["⠔·✦"]],(t,i)=>[noise(i)+0.18*cos(t)+0.09*sin(t*2),noise(i+4)+0.12*sin(t*1.7)],20)
const stingrays = procession([["◟◆◞"," ╰⌁"],["◝◆◜"," ⌁╯"]],(t,i)=>[noise(i)+0.11*sin(t),-t/12],9)
const clockworkBees = procession([["◌◌ ","╾▧▷"],["⌄⌄ ","╾▧▷"]],(t,i)=>[0.5+0.34*sin(t/2)+0.09*cos(3*t),noise(i)+0.12*cos(t)],12)
const pinwheels = procession([["▗▘","▝▖"," ╵"],["▝▖","▗▘"," ╵"]],(t,i)=>[i/11+t/35,0.3+0.52*noise(i)],11)
const liftBaskets = procession([["╲╱","▣▣"],["╲╱","▤▤"]],(t,i)=>[t/14,0.7-0.45*wrap(t/14,1)+0.025*sin(t)],8)
const paperPlanes = procession([["◥━━▷"," ╲╱ "],["◢━━▷"," ╱  "]],(t,i)=>[t/9,noise(i)+0.24*sin(t/2)],7)

// Mechanical sketches drawn with a shared line rasterizer.
function segment(g,x,y,u,v,ch,tone) {
    const steps=max(1,Math.ceil(max(abs(u-x),abs(v-y))))
    for (let j=0;j<=steps;j++) g.put(x+(u-x)*j/steps,y+(v-y)*j/steps,ch,tone)
}
function clockHands(g) {
    for (let i=0;i<12;i++) polar(g,i*tau/12,g.cy*0.8,"◆")
    for (let i=1;i<=3;i++) {
        const a=g.t/(i*i*2)
        segment(g,g.cx,g.cy,g.cx+g.cx*cos(a)/(1+i/3),g.cy+g.cy*sin(a)/(1+i/3),"╋",i*7)
    }
}
function pistonBank(g) {
    for (let x=3;x<g.w;x+=8) {
        const y=g.cy+sin(x+g.t/5)*g.cy*0.6
        segment(g,x,y,x,g.h-1,"║",x)
        segment(g,x-2,y,x+2,y,"▰",x+7)
    }
}
function binaryTree(g) {
    function grow(x,y,length,a,depth) {
        const u=x+2*length*sin(a), v=y-length*cos(a)
        segment(g,x,y,u,v,depth?"┊":"✧",depth*4)
        if (depth>0) {
            const bend=0.47+0.13*sin(g.t/9+depth)
            grow(u,v,length*0.69,a-bend,depth-1)
            grow(u,v,length*0.69,a+bend,depth-1)
        }
    }
    grow(g.cx,g.h-1,g.h*0.32,0,5)
}
function fanBlades(g) {
    for(let i=0;i<7;i++)
        for(let r=1;r<g.cy;r+=0.45) polar(g,i*tau/7+g.t/12+r/24,r,"▰")
}
function foldingSteps(g) {
    let x=g.w*0.05,y=g.h*0.8
    for(let i=0;i<12;i++){
        const u=x+g.w/14,v=y-1.2+2.5*sin(i/2+g.t/9)
        segment(g,x,y,u,y,"━",i*2)
        segment(g,u,y,u,v,"┃",i*2+1)
        x=u;y=v
    }
}
function oscilloscopeXY(g) {
    for(let i=0;i<9;i++){
        const u=g.cx*(1+0.86*sin(i+g.t/8)),v=g.cy*(1+0.8*cos(i*1.3+g.t/11))
        segment(g,u,0,u,v,"┊",i)
        segment(g,0,v,u,v,"┄",i+8)
        g.put(u,v,"⊙",i+14)
    }
}
function slidingDoors(g) {
    for(let y=1;y<g.h;y+=3){
        const gap=g.cx*(0.12+0.77*(1+sin(y/6+g.t/9))/2)
        segment(g,0,y,g.cx-gap,y,"▸",y)
        segment(g,g.cx+gap,y,g.w-1,y,"◂",y+8)
    }
}
function stepSequencer(g) {
    for(let i=0;i<16;i++)
        for(let j=0;j<6;j++){
            const active=(floor(g.t/2)+j)%16===i
            g.put((i+0.5)*g.w/16,(j+0.5)*g.h/6,active?"▣":noise(i*11+j)>0.5?"▪":"·",active?15:i+j)
        }
}
function mooringLines(g) {
    for(let i=0;i<10;i++){
        const x=i*g.w/10,u=x+8*sin(i+g.t/10),v=g.cy+4*cos(i/2+g.t/6)
        segment(g,x,g.h-1,u,v,"╎",i*2)
        g.put(u,v,"◉",i*2+5)
    }
}
function fountainJets(g) {
    for(let i=-3;i<=3;i++)
        for(let j=0;j<40;j++){
            const u=wrap(j+g.t,40)/40
            if ((j+i)%4===0) continue
            g.put(g.cx+i*g.w*u/7,g.h-1-4*u*(1-u)*g.h*(0.88-abs(i)*0.12),"⠆",j/3+i)
        }
}
function conveyor(g) {
    for(let lane=0;lane<4;lane++){
        const y=(lane+0.7)*g.h/4
        segment(g,0,y,g.w-1,y,"═",lane)
        for(let i=0;i<6;i++){
            const x=wrap(17*i+g.t*(lane%2?1:-1),g.w)
            g.put(x,y-1,"▣",i*3+lane)
            g.put(x,y+1,"⊙",lane+10)
        }
    }
}
function diffractionSlit(g) {
    const wall=floor(g.w/3)
    for(let y=0;y<g.h;y++) if(abs(y-g.cy)>1) g.put(wall,y,"█",4)
    for(let x=0;x<g.w;x+=2)
        for(let y=0;y<g.h;y++){
            const phase=x<wall?x/2:Math.hypot((x-wall)/2,y-g.cy)+wall/2
            if(wrap(phase-g.t/2,5)<0.6) g.put(x,y,"┆",phase)
        }
}

const effects = [rain, waves, rings, spiral, radar, snow, warp, comets, helix, scope,
                 equalizer, tunnel, lissajous, petals, galaxy, orbits, highway, dunes,
                 fireworks, swarm, checker, bubbles, pendulums, ticker, cube,
                 thunderstorm, tornado, hail, aurora, autumn, lighthouse, aquarium,
                 railway, migration, volcano, balloons, jellyfish, eclipse, lanterns, neonCanal, moths,
                 loom, saturn, waterfall, geodes, tidePools, solarSails, dandelions,
                 butterflyTrace, rollingCoin, trefoilKnot, mobiusEdge, windingSpring, astroid,
                 rollingEight, coilCone, heartPulse, scallop, foldedRibbon, harmonograph,
                 topography, oilFilm, magneticDipole, crosshatch, caustics, fissures,
                 sonicBoom, wovenTiles, hourglassField, marbleVeins, hexField, polarShutters,
                 bats, seedPods, skaters, submarines, rovers, spinningKeys, willowWisps,
                 stingrays, clockworkBees, pinwheels, liftBaskets, paperPlanes,
                 clockHands, pistonBank, binaryTree, fanBlades, foldingSteps, oscilloscopeXY,
                 slidingDoors, stepSequencer, mooringLines, fountainJets, conveyor, diffractionSlit]
const ocean = ["#405966", "#567584", "#819395", "#54796e", "#36585a"]
const ember = ["#704435", "#9f573a", "#bb7844", "#d39853", "#8c653e"]
const twilight = ["#4b5060", "#677181", "#849092", "#756e69", "#555361"]
const forest = ["#405b46", "#637649", "#92925a", "#80734c", "#50685c"]
const prism = ["#486574", "#799293", "#ac8746", "#986244", "#536c55"]
const solar = ["#783f32", "#a54e30", "#c27834", "#e0ac50", "#986437"]
const abyss = ["#395365", "#4a7081", "#618786", "#99a69a", "#526a72"]
const mineral = ["#505d55", "#647e61", "#95a26a", "#b19a65", "#796957"]

function gradient(stops) {
    const colors = []
    for (let i = 0; i < stops.length; i++) {
        const a = parseInt(stops[i].slice(1),16)
        const b = parseInt(stops[(i+1)%stops.length].slice(1),16)
        for (let step=0; step<5; step++) {
            let rgb = 0
            for (const shift of [16,8,0]) {
                const lo = (a >> shift) & 255, hi = (b >> shift) & 255
                rgb = rgb*256 + Math.round(lo + (hi-lo)*step/5)
            }
            colors.push("#"+rgb.toString(16).padStart(6,"0"))
        }
    }
    return colors
}
const palettes = [ocean, ember, twilight, forest, prism, solar, abyss, mineral,
    ["#4e3b37","#884b38","#b08250","#55837e","#9ca78d"], // oxidized copper
    ["#423947","#775565","#9b7066","#bf9e76","#5f6470"], // iron and garnet
    ["#344c5a","#637f92","#a3aea8","#838166","#515d65"], // glacier
    ["#443b35","#73604c","#a98c65","#c8b98a","#696350"], // sandstone
    ["#374c3d","#526e60","#839c78","#b1a567","#766646"], // lichen
    ["#4c454e","#686174","#89819a","#b6a591","#7a7374"], // graphite and mica
    ["#67433b","#9c4f36","#c0864e","#b6a271","#70786e"], // fired clay
    ["#364954","#4a7272","#759a8d","#b49f6f","#716958"]  // verdigris
].map(gradient)
function paletteFor(pattern) {
    const scene = effects[pattern]
    if (scene === autumn) return palettes[1]
    if ([volcano, fireworks, dunes, eclipse, lanterns].includes(scene)) return palettes[5]
    if ([aquarium, lighthouse, rain, waves, hail, thunderstorm, jellyfish, waterfall, tidePools].includes(scene)) return palettes[6]
    if ([aurora, migration, railway, balloons, geodes, dandelions].includes(scene)) return palettes[7]
    if ([neonCanal, moths, loom, saturn, solarSails].includes(scene)) return palettes[4]
    return palettes[pattern % palettes.length]
}

function randomPattern(previous) {
    if (previous === undefined) return floor(Math.random()*effects.length)
    return (previous + 1 + floor(Math.random()*(effects.length-1))) % effects.length
}

function paint(ctx, pattern, t, w, h) {
    const palette = paletteFor(pattern)
    ctx.clearRect(0,0,w*10,h*18)
    ctx.font = "16px monospace"
    ctx.textBaseline = "middle"
    ctx.textAlign = "center"
    const cells = new Array(w*h)
    effects[pattern]({
        w, h, t, cx:(w-1)/2, cy:(h-1)/2,
        put(x,y,ch,tone) {
            x=Math.round(x)
            y=Math.round(y)
            if (x<0 || x>=w || y<0 || y>=h) return
            if (tone === undefined) tone = ch.charCodeAt(0) + x/9 + y/4 + t/10
            cells[y*w+x] = [ch,wrap(floor(tone),palette.length)]
        }
    })
    for (let i=0; i<cells.length; i++) {
        const cell=cells[i]
        if (!cell || cell[0]===" ") continue
        ctx.fillStyle=palette[cell[1]]
        ctx.fillText(cell[0], (i%w+0.5)*10, (floor(i/w)+0.5)*18)
    }
}
