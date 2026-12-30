.pragma library
.import "Cells.js" as Cells

const {sin, cos, abs, floor, round, sqrt} = Math
const {aspect, noise, wrap, tau} = Cells

function disc(g,x,y,r,ink) {
    for (let j = -floor(r); j <= r; ++j) {
        const width = round(aspect*sqrt(r*r-j*j))
        g.rect(x-width,y+j,2*width+1,1,"█",ink)
    }
}

function ridge(g, base, offset, height, ink) {
    for (let x = 0; x < g.w; ++x) {
        const u = x+offset
        const peaks = abs(sin(u*0.073)+0.44*sin(u*0.16)+0.19*cos(u*0.31))
        const y = base-height*peaks
        g.rect(x,y,1,g.h-y,"█",ink)
        g.put(x,y,"▄",ink+1)
    }
}

function sea(g,t,horizon) {
    for (let y = horizon; y < g.h; ++y) {
        for (let x = 0; x < g.w; ++x) {
            const shimmer = sin(x/4 + y*8 - t*2) + cos(x/7 + t*1.3 - y*3)
            if (shimmer > 0.6) g.put(x,y,shimmer > 1.65 ? "━" : "─",shimmer > 1.65 ? 5 : 1)
        }
    }
}

function sunset(g,t) {
    const base = round(g.h*0.65)
    const radius = g.radius*0.64
    const y = base - radius*0.6 + 2*cos(t/2)
    for (let j = -floor(radius); j <= radius; ++j) {
        if (j > 0 && (j+floor(t*1.8))%3 === 0) continue
        const width = round(aspect*sqrt(radius*radius-j*j))
        g.rect(g.cx-width,y+j,2*width,1,"█",j < 0 ? 11 : 9)
    }
    ridge(g,base+2,t*1.2,4,2)
    ridge(g,base+5,60+t*3,3,0)
    g.rect(0,base+4,g.w,g.h," ",0)
    sea(g,t,base+4)
    for (let j = base+4; j < g.h; ++j) {
        const size = 2 + 10*noise(j+floor(t*4))
        g.rect(g.cx-size+sin(t+j)*2,j,size*2,1,"─",11)
    }
}

function forest(g,t) {
    g.stars(t,85)
    disc(g,g.w*0.76,g.h*0.25,5,6)
    ridge(g,g.h*0.77,t*0.9,g.h*0.2,1)
    for (let i = 0; i < 36; ++i) {
        const x = wrap(i*13-t*(1+i%3),g.w+12)-6
        const h = floor(4+noise(i)*g.h*0.35)
        const y = g.h-h
        for (let j = 0; j < h; ++j) {
            const half = floor(j*0.42)
            g.rect(x-half,y+j,half*2+1,1,"█",i%2 ? 0 : 2)
            g.put(x+half,y+j,"▌",3)
        }
    }
    for (let i = 0; i < 4; ++i) {
        const phase = wrap(t*0.41+i/4,1)
        const x = g.w*(noise(i)-phase*0.45+0.25), y = g.h*phase*0.6
        g.line(x,y,x+9,y-4,"╱",5)
        g.put(x,y,"✦",7)
    }
}

function lighthouse(g,t) {
    const x = floor(0.28*g.w), y = floor(0.34*g.h), base = floor(0.72*g.h)
    g.stars(t,80)
    const beam = cos(t*1.45)
    for (let i = 0; i < g.w*0.82; ++i) {
        const u = x + i*beam
        const v = y + i*0.045*sin(t*1.45)
        const half = floor(0.087*i)
        g.rect(u,v-half,1,2*half+1,"░",11)
    }
    sea(g,t,base)
    for (let j = 0; j < base-y; ++j) {
        const w = 2+floor(j/5)
        g.rect(x-w,y+j,2*w+1,1,"█",j%6 < 3 ? 9 : 7)
    }
    g.text(x-4,y-2,"  ▄█▄  ",9)
    g.text(x-3,y-1,"[▓█▓]",11)
    g.rect(x-5,y,11,1,"▀",7)
    for (let j = 0; j < 4; ++j) g.rect(x-10-j*2,base+j,20+4*j,1,"▓",1)
}

function koi(g,t) {
    for (let i = 0; i < 17; ++i) {
        const x = g.w*noise(i), y = g.h*noise(i+30)
        g.ellipse(x,y,5+sin(t+i),2,"~",1)
        g.put(x,y,"✿",i%3 ? 10 : 13)
    }
    for (let i = 0; i < 5; ++i) {
        const a = i*tau/5+t*0.54
        const r = (0.56+0.13*cos(t+i))*g.radius
        for (let j = 18; j >= 0; --j) {
            const k = a-j*0.043
            const d = r+sin(j*0.47-t*5)*j/12
            const x = g.cx+aspect*1.38*d*cos(k), y = g.cy+d*sin(k)
            const ink = j < 2 || (j+i*2)%8 < 4 ? 9 : 7
            const w = j > 14 ? (j-14)*0.55 : 1.8*sin((j+1)*0.19)
            g.line(x-w*aspect*cos(k),y-w*sin(k),x+w*aspect*cos(k),y+w*sin(k),"█",ink)
        }
    }
}

function skyline(g,t) {
    g.stars(t,65)
    for (let x = 0; x < g.w; x += 7) {
        const height = floor(g.h*(0.2+noise(x)*0.59))
        const y = g.h-height
        g.rect(x,y,6,height,"█",1)
        g.line(x+1,y-2,x+1,y,"│",4)
        for (let j = y+1; j < g.h; j += 2) {
            for (let k = 1; k < 6; k += 2) {
                if (noise(j*13+x+k+floor(t*0.7)) > 0.48) g.put(x+k,j,"▪",11)
            }
        }
    }
    const age = wrap(t,3.7)
    if (age < 0.62) {
        let x = g.w*(0.23+0.54*noise(floor(t/3.7)))
        for (let y = 0; y < g.h*0.66; ++y) {
            const u = x+floor(noise(y*2+floor(t*6))*7)-3
            g.line(x,y,u,y+1,"",age < 0.32 ? 7 : 3)
            x = u
        }
    }
    for (let i = 0; i < 150; ++i)
        g.put(wrap(noise(i)*g.w-t*7,g.w),wrap(noise(i+11)*g.h+t*20,g.h),"╱",2)
}

function balloons(g,t) {
    ridge(g,g.h-1,t*1.4,5,1)
    for (let i = 0; i < 6; ++i) {
        const x = wrap(i*37+t*(2+i/2),g.w+18)-9
        const y = 6+noise(i)*g.h*0.42+2*sin(t+i)
        const r = 3+i%2
        disc(g,x,y,r,9+i)
        for (let j = -r; j <= r; ++j) {
            const w = round(sqrt(r*r-j*j)*0.7)
            g.rect(x-w,y+j,w*2+1,1,"▓",7)
        }
        g.text(x-2,y+r+1,"╲   ╱",5)
        g.text(x-1,y+r+2,"▀█▀",11)
    }
}

function liftoff(g,t) {
    g.stars(t,130)
    const y = g.h*(0.63-0.34*sin(t*0.55))
    const x = g.cx+g.w*0.08*cos(t*0.94)
    for (let i = 0; i < g.h; ++i) {
        const w = 1+i/5
        const shade = wrap(i-t*19,9)
        g.rect(x-w,y+4+i,2*w,1,shade < 4 ? "▓" : "░", i < 5 ? 11 : 9)
    }
    const ship = ["    ▲    ","   ▟█▙   ","   ███   ","  ▐█●█▌  ","  ▐███▌  "," ▟█████▙ ","▟█▀███▀█▙"]
    ship.forEach((line,i)=>g.text(x-4,y+i-3,line,i === 3 ? 14 : 7))
    for (let j = 0; j < 34; ++j)
        g.put(noise(j)*g.w,wrap(noise(j+4)*g.h+t*11,g.h),"│",2)
}

function desert(g,t) {
    const base = floor(g.h*0.66)
    disc(g,g.w*0.62,0.28*g.h+2*sin(t/2),4,11)
    for (let i = 0; i < 3; ++i) {
        const x = g.w*(0.28+i*0.22), h = floor(g.h*(i === 1 ? 0.44 : 0.28))
        for (let j = 0; j < h; ++j) {
            g.rect(x-1.3*j,base-h+j,j*1.55+1,1,"▓",11)
            g.rect(x+j*0.25,base-h+j,j*1.05,1,"▒",9)
        }
    }
    for (let y = base; y < g.h; ++y) {
        for (let x = 0; x < g.w; ++x) {
            const a = sin(x/8 + t + y/3)+cos(x/10 - y*1.8)
            if (a > 0.55) g.put(x,y,"~", a > 1.45 ? 11 : 2)
        }
    }
    for (let i = 0; i < 60; ++i)
        g.put(wrap(noise(i)*g.w+t*13,g.w),base + 4*sin(i+t), "·",6)
}

function cabin(g,t) {
    const x = floor(g.cx), y = floor(g.h*0.61)
    ridge(g,g.h*0.73,t*0.32,5,1)
    g.rect(0,y+6,g.w,g.h,"░",6)
    for (let i = 0; i < 24; ++i) {
        const u = x+7+sin(t*2-i*0.4)*2+i*0.4
        g.put(u,y-8-i/2,"░▒"[floor(wrap(i-t*6,2))],3)
    }
    g.rect(x+5,y-9,3,7,"█",9)
    for (let j = 0; j < 7; ++j) {
        g.rect(x-2*j,y-6+j,j*4+1,1,"█",9)
        g.text(x-2*j,y-6+j,"▀▀",7)
        g.text(x+2*j-1,y-6+j,"▀▀",7)
    }
    g.rect(x-9,y+1,19,5,"▓",2)
    g.rect(x-6,y+2,4,2,"█",11)
    g.rect(x+2,y+2,4,4,"█",1)
    for (let i = 0; i < 130; ++i)
        g.put(wrap(noise(i)*g.w+3*sin(i+t),g.w),wrap(noise(i+54)*g.h+t*(2+i%3),g.h),"·",7)
}

function sail(g,t) {
    const horizon = floor(g.h*0.56)
    sea(g,t,horizon)
    const x = g.cx + g.w*0.26*sin(t*0.5)
    const y = horizon+4+sin(t*2.3)
    const h = floor(g.radius*0.76)
    for (let j = 0; j < h; ++j) {
        g.rect(x-j*0.93,y-h+j-2,j*0.91,1,"█",7)
        g.rect(x+2,y-h+j-2,j*0.65,1,"▓",14)
    }
    g.line(x,y-h-3,x,y-1,"│",5)
    g.rect(x-h,y-1,2*h,1,"█",9)
    g.rect(x-h+3,y,2*h-6,1,"▀",9)
    for (let i = 0; i < 8; ++i) {
        const u = wrap(19*i+t*5,g.w)
        g.text(u,3+noise(i)*g.h*0.23, sin(t*4+i)>0 ? "╲╱" : "⌒",6)
    }
}

function station(g,t) {
    g.stars(t,140)
    for (let x = 0; x < g.w; ++x) {
        const y = floor(g.h*0.79+(x-g.cx)**2/(g.w*3))
        g.rect(x,y,1,g.h,"▓",12)
        g.put(x,y,"▀",14)
        g.put(x,y+2+sin(x/7+t),"~",7)
    }
    const a = 0.35*sin(t*0.8)
    const cx = g.cx+g.cx*0.3*cos(t/3), cy = g.cy*0.81
    for (let x = -29; x <= 29; ++x) {
        const y = cy+sin(a)*x/aspect
        g.put(cx+x,y,"━",7)
        if (abs(x) < 9 || abs(x) === 19) continue
        for (let j = -4; j <= 4; ++j)
            g.put(cx+x, y+j, j%3 && x%4 ? "▓" : "╬", j%3 && x%4 ? 12 : 14)
    }
    g.rect(cx-4,cy-2,9,5,"█",6)
    g.rect(cx-2,cy-1,5,3,"▓",1)
    g.put(cx,cy,"●",wrap(t,1)<0.55 ? 9 : 11)
}

function nightDrive(g,t) {
    const road = floor(g.h*0.7)
    for (let i = 0; i < 22; ++i) {
        const x = wrap(10*i-t*5,g.w+14)-10
        const height = floor(g.h*(0.12+0.42*noise(i)))
        g.rect(x,road-height,9,height,"█",1)
        for (let j = 2; j < height; j += 3) g.rect(x+1,road-j,7,1,"▪",8+i%8)
    }
    for (let i = 0; i < 12; ++i)
        g.rect(wrap(i*17-t*29,g.w+12)-10,road+6,10,1,"━",3)
    const x = g.cx + g.w*0.15*cos(t/2)
    g.text(x-11,road-1,"     ▄████████▄",11)
    g.text(x-11,road,  "   ▄█▀───█────▀█▄",11)
    g.text(x-11,road+1,"▄███████████████████▄",11)
    g.text(x-11,road+2,"█▓█████████████████▓█",9)
    g.text(x-11,road+3,"  (●)           (●)",6)
    g.text(x+10,road+2," ░░░░░░░░",11)
}

const scenes = [sunset, forest, lighthouse, koi, skyline, balloons, liftoff, desert,
                cabin, sail, station, nightDrive]
