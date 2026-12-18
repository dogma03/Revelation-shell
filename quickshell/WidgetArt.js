function rate(n, language) {
    if (!Number.isFinite(n)) return "—"
    if (n < 1024) return Math.round(n) + (language === "en" ? " B/s" : " Б/с")
    if (n < 1048576) return (n/1024).toFixed(1) + (language === "en" ? " KiB/s" : " КиБ/с")
    return (n/1048576).toFixed(1) + (language === "en" ? " MiB/s" : " МиБ/с")
}
function strip(values) {
    return values.map(n=>"▁▂▃▄▅▆▇█"[Math.min(7,Math.floor(Math.log2(1+n/1024)/1.9))]).join("")
}
function radar(history) {
    // Encode two activity arcs directly into the 2×4 dots of each Braille cell.
    const cells = Array(11*5).fill(0)
    const masks = [[1,8],[2,16],[4,32],[64,128]]
    for (let ring=0; ring<2; ring++) {
        let activity=0
        history.forEach((sample,i)=>activity=Math.max(activity,sample[ring]*Math.pow(0.42,history.length-i-1)))
        const length=Math.min(1,Math.log2(1+activity/1024)/15)
        for(let step=0;step<100;step++) {
            if(step>length*99 && step%12!==0) continue
            const angle=step*Math.PI/50-Math.PI/2
            const radius=ring===0 ? 9 : 5
            const x=Math.round(10+radius*Math.cos(angle)), y=Math.round(9+radius*Math.sin(angle))
            cells[Math.floor(y/4)*11+Math.floor(x/2)] |= masks[y%4][x%2]
        }
    }
    return Array.from({length:5},(_,y)=>String.fromCharCode(...cells.slice(y*11,y*11+11).map(n=>0x2800+n))).join("\n")
}
function moon(date, language) {
    const cycle=29.530588853
    const days=(date.getTime()-Date.UTC(2000,0,6,18,14))/86400000
    const phase=((days%cycle)+cycle)%cycle/cycle, angle=2*Math.PI*phase
    const rows=[]
    for(let y=-4;y<=4;y++){
        let line=""
        for(let x=-9;x<=9;x++){
            const u=x/9.3,v=y/4.5,z=1-u*u-v*v
            if(z<0){line+=" ";continue}
            const light=u*Math.sin(angle)-Math.sqrt(z)*Math.cos(angle)
            line+=light<=0?"·":light<0.3?"░":light<0.65?"▒":"▓"
        }
        rows.push(line)
    }
    const names=language === "en" ? ["New moon","Waxing crescent","First quarter","Waxing gibbous","Full moon","Waning gibbous","Last quarter","Waning crescent"] : ["Новолуние","Растущий серп","Первая четверть","Растущая Луна","Полнолуние","Убывающая Луна","Последняя четверть","Убывающий серп"]
    return {art:rows.join("\n"),name:names[Math.round(phase*8)%8],percent:Math.round((1-Math.cos(angle))*50)}
}
