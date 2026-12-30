.pragma library
.import "Cells.js" as Cells

const {sin, cos, min, max, floor, abs, round} = Math
const {tau, wrap, noise} = Cells

function frame(g,x,y,w,h,ink) {
    g.rect(x,y,w,1,"─",ink)
    g.rect(x,y+h-1,w,1,"─",ink)
    g.rect(x,y,1,h,"│",ink)
    g.rect(x+w-1,y,1,h,"│",ink)
    g.put(x,y,"╭",ink)
    g.put(x+w-1,y,"╮",ink)
    g.put(x,y+h-1,"╰",ink)
    g.put(x+w-1,y+h-1,"╯",ink)
}

function ribbons(g,t) {
    for (let i = 0; i < 9; ++i) {
        const y = g.h*(i+1)/10
        for (let x = 0; x < g.w; ++x) {
            const phase = x/7 + t*(i%2 ? 2 : -2) + i
            const level = wrap(floor(phase*2),4)
            g.put(x,y+sin(phase)*1.7,"◢◣◤◥"[level],9+i%7)
        }
    }
}

function pinball(g,t) {
    const w = min(g.w-6,68), h = g.h-4
    const left = floor((g.w-w)/2)
    frame(g,left,2,w,h,4)
    const x = left+3+abs(wrap(t*22,2*(w-7))-(w-7))
    const y = 5+abs(wrap(t*13,2*(h-7))-(h-7))
    for (let i = 0; i < 12; ++i) {
        const u = left + (i%4+1)*w/5, v = 2+(floor(i/4)+1)*h/4
        const hit = Math.hypot(u-x,v-y)<5
        g.text(u-2,v-1,"╭─╮",hit ? 7 : 3)
        g.text(u-2,v,  "│◆│",hit ? 11 : 5)
        g.text(u-2,v+1,"╰─╯",hit ? 7 : 3)
    }
    g.line(g.cx-12,g.h-5,g.cx-3,g.h-5+2*sin(t*6),"━",6)
    g.line(g.cx+12,g.h-5,g.cx+3,g.h-5-2*sin(t*6),"━",6)
    g.put(x,y,"●",7)
}

function scrollingTrain(g,t) {
    const base = floor(g.h*0.71)
    for (let x = 0; x < g.w; ++x) {
        const trees = wrap(x+floor(t*4),14)
        if (trees < 6) g.put(x,base-10-trees,"╱",2)
        else if (trees < 12) g.put(x,base-21+trees,"╲",2)
        g.put(x,base+1,"═",5)
        if (x%4 === 0) g.put(x,base+2,"▀",2)
    }
    for (let i = 0; i < 5; ++i) {
        const x = wrap(t*12-17*i,g.w+28)-20
        frame(g,x,base-5,16,5,4)
        g.text(x+1,base-3,"▌ ▣ ▣ ▣ ▣ ▣ ▐",11)
        g.text(x+1,base,"(●)        (●)",6)
        if (i === 0) {
            g.text(x+10,base-6,"▐█▌",7)
            for (let j = 0; j < 10; ++j)
                g.put(x+11-j*2,base-7-j+sin(j+3*t),"○",4-floor(j/3))
        }
    }
}

function paddle(g,t) {
    const half = g.cx-8
    const height = g.cy-3
    const x = g.cx + abs(wrap(t*28,4*half)-2*half)-half
    const y = g.cy + abs(wrap(t*14,4*height)-2*height)-height
    for (let j = 1; j < g.h; j += 2) g.put(g.cx,j,"┊",2)
    for (const side of [-1,1]) {
        const follow = 1-abs(x-g.cx-side*half)/(2*half)
        const v = y*follow + (g.cy+5*sin(t*2+side))*(1-follow)
        g.rect(g.cx+side*(half+2),v-3,2,7,"█",side < 0 ? 14 : 13)
    }
    g.rect(x-1,y,3,1,"█",7)
}

function snake(g,t) {
    const w = 2*floor((g.w-8)/2), h = 2*floor((g.h-6)/2)
    const length = (w+h)*2
    for (let i = 0; i < 9; ++i) {
        const inset = i*1.4
        if (inset >= h/2-1) break
        for (let j = 0; j < length/3; ++j) {
            const pos = wrap(t*(14+i*1.5)+i*37-j,length)
            const u = min(w,max(0,pos < w+h ? pos : 2*w+h-pos))
            const v = min(h,max(0,pos < 2*w+h ? pos-w : length-pos))
            g.put(4+inset+u*(1-2*inset/w),3+inset+v*(1-2*inset/h),j ? "▪" : "◆",j ? 8+i%8 : 7)
        }
    }
}

function floppy(g,t) {
    const x = floor(g.cx)-16, y = floor(g.cy)-10
    frame(g,x,y,33,21,5)
    g.rect(x+7,y+1,20,7,"▒",4)
    g.rect(x+18,y+2,4,5,"█",1)
    g.rect(x+4,y+11,25,9,"█",6)
    for (let i = 0; i < 3; ++i) g.rect(x+6,y+13+2*i,21,1,"─",2)
    const head = floor(wrap(t*5,21))
    g.rect(x+6+head,y+12,1,7,"█",9)
    for (let i = 0; i < 35; ++i) {
        const u = wrap(i*11+t*17,g.w)
        if (u < x-2 || u > x+34) g.put(u,g.cy+sin(i)*7,i%2 ? "1" : "0",4)
    }
}

function platform(g,t) {
    const period = 22
    const base = g.h*0.7
    for (let x = 0; x < g.w; ++x) {
        const p = wrap(x-g.cx+t*12,period)
        if (p < 16) {
            g.put(x,base,"▀",10)
            g.rect(x,base+1,1,3,"▒",2)
        }
        if (p < 1) g.text(x,base-10,"◇",11)
        if (wrap(x+t*3,33)<1) g.text(x,4,"▄████▄",6)
    }
    const progress = wrap(t*12+9,period)/period
    const y = base-1-max(0,sin(progress*tau-0.38))*8
    g.text(g.cx-2,y-2," ▄█▄ ",14)
    g.text(g.cx-2,y-1,"▐█●█▌",7)
    g.text(g.cx-2,y,floor(t*6)%2 ? "▄▀ ▀▄" : " ▀▄▀ ",14)
}

function lifts(g,t) {
    for (let i = 0; i < 7; ++i) {
        const x = round(g.w*(i+0.5)/7)
        const y = 3 + round((g.h-11)*(1+sin(t*(0.5+noise(i))+i))/2)
        g.line(x,0,x,y,"║",3)
        frame(g,x-4,y,9,6,5)
        g.text(x-2,y+2,"▌▐▌▐",11)
        for (let j = 1; j < g.h; j += 5) g.put(x+5,j,"─",2)
        g.put(x,y-1,"╨",7)
    }
}

function asteroidBelt(g,t) {
    g.stars(t,95)
    for (let i = 0; i < 17; ++i) {
        const x = wrap(noise(i)*g.w-t*(5+i%7),g.w+16)-8
        const y = g.h*noise(i+42)
        const r = 1.3 + noise(i+20)*2
        for (let j = 0; j < 22; ++j) {
            const a = j*tau/22+t*(i%2 ? -1 : 1)
            const k = r*(1+0.21*sin(j*3+i))
            g.put(x+1.8*k*cos(a),y+k*sin(a),"▣",2+i%4)
        }
    }
    const y = g.cy+sin(t*1.45)*g.cy*0.52
    g.text(8,y-1,"  ▄▄",5)
    g.text(8,y,  "▷█████▶",7)
    g.text(8,y+1,"  ▀▀",5)
    g.text(3,y,"░▒▓",11)
}

function terminal(g,t) {
    const w = min(g.w-12,74), h = min(g.h-6,23)
    const left = floor((g.w-w)/2), top = floor((g.h-h)/2)
    frame(g,left,top,w,h,12)
    g.text(left+3,top," R E V E L A T I O N ",6)
    const cursor = floor(t*20)
    for (let j = 0; j < h-4; ++j) {
        const line = floor(cursor/14)+j
        const available = j === h-5 ? cursor%14 : 14
        g.text(left+2,top+2+j, (4096+line*16).toString(16).toUpperCase(),4)
        for (let k = 0; k < min(available,floor((w-10)/4)); ++k) {
            const value = floor(noise(line*14+k)*256)
            g.text(left+9+k*4,top+2+j,value.toString(16).toUpperCase().padStart(2,"0"),3+value%4)
        }
    }
    if (floor(t*4)%2) g.put(left+8+min(cursor%14,floor((w-10)/4))*4,top+h-3,"█",7)
}

function pipes(g,t) {
    for (let j = 0; j < 6; ++j) {
        const y = round(g.h*(j+0.5)/6)
        const bend = floor(g.cx+g.cx*0.57*sin(j+t*0.8))
        g.line(0,y,bend,y,"═",2+j%4)
        g.text(bend,y,"╗",6)
        g.text(bend,y+1,"║",6)
        g.text(bend,y+2,"╚",6)
        g.line(bend+1,y+2,g.w-1,y+2,"═",2+j%4)
        for (let i = 0; i < 6; ++i) {
            const x = wrap(i*21+t*(6+j),g.w)
            g.put(x,x < bend ? y : y+2,"■",7)
        }
    }
}

function garden(g,t) {
    const icons = ["♠","♣","♥","♦"]
    for (let i = 0; i < 22; ++i) {
        const x = (i+0.5)*g.w/22
        const length = g.h*(0.2+noise(i)*0.57)
        let shift = 0
        for (let y = 0; y < length; ++y) {
            shift = y/length*3*sin(t*1.5+i/5+y/10)
            g.put(x+shift,g.h-1-y,"│",10)
            if (y%5 === 2) g.text(x+shift-1,g.h-1-y,"◥│◤",3)
        }
        g.put(x+shift,g.h-1-length,icons[i%4],9+i%6)
    }
}

const scenes = [ribbons, pinball, scrollingTrain, paddle, snake, floppy, platform,
                lifts, asteroidBelt, terminal, pipes, garden]
