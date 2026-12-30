import QtQuick
import QtTest
import "../control/SettingsIndex.js" as Settings
import "../quickshell/CaptureModel.js" as Capture
import "../quickshell/TimerUtils.js" as Time
import "../lock/Transition.js" as Morph
import "../lock/Gallery.js" as Gallery

TestCase {
    name: "Revelation"

    function test_launcher() {
        for (const [q,key] of [["рамки","borders"],["настройки герц","refresh"],["фризы","stalls"],
                ["Settings keyboard","typing"],["износ","energy"],["processes","desktop"],
                ["настройки курсор","interaction"],["микрофон","privacy"],["session","workspace"],
                ["архив","archive"],["настройки прогноз","forecast"],["правила","rules"],
                ["оттенок обоев","openrgb"],["wallpaper hue","openrgb"],
                ["закрытии крышки","lid"],["пробуждения","wakeups"],["system lifetime","lifetime"],
                ["внешний монитор","ddc"],["contrast","ddc"],["длинный снимок","scrollshot"],
                ["субтитры","captions"],["распознавание речи","captions"],["live captions","captions"],
                ["scrolling screenshot","scrollshot"],["удалённые открытые","deleted"],["unlinked","deleted"],
                ["карта диска","disk"],["нагрузка","resources"],["терминал","terminal"],
                ["скриншот","screenshot"],["автозапуск","autostart"],["ssd","temperatures"],["сравнение","compare"],["горячие","shortcuts"],
                ["фоновые","background"],["boot","boot"],["колесо","mouse"],["откат","safety"],["наушники","headphones"]]) {
            const hits = Settings.search(q,false)
            verify(hits.some(row => row.actionKey === key),q)
        }
        compare(Settings.search("рамки",false)[0].actionKey,"borders")
        compare(Settings.search("рамки",true)[0].name,"Window borders")
        compare(Settings.search("settings",true).length,Settings.topics.length)
        compare(Settings.search("ф",false).length,0)
        for (const topic of Settings.topics) {
            compare(Settings.find(topic[0]),topic)
            verify(/^[a-z]+$/.test(topic[0]))
            verify(topic[1]>=0 && topic[1]<10)
        }
    }

    function test_timer() {
        for (const [q,duration,name] of [["ТАЙМЕР 15м чай",900,"чай"],["timer 1h 5m15s",3915,""],
                ["timer 2 h 5 s job",7205,"job"],["таймер 6",360,""],["таймер 8 с",8,""],
                ["timer 24h",86400,""],["таймер 1ч30м звонок",5400,"звонок"]]) {
            const item = Time.parse(q)
            verify(!!item,q)
            compare(item.ms,duration*1000)
            compare(item.label,name)
        }
        for (const q of ["таймер","timer 0m","timer -5","timer 24h 1s","timer 1s 2h","таймер 2м 60с","timer 15min"]) {
            compare(Time.parse(q),null,q)
        }
        compare(Time.duration(5),"00:01")
        compare(Time.duration(3599000),"59:59")
        compare(Time.duration(3600001),"1:00:01")
        compare(Time.duration(-100),"00:00")
        const list = Time.valid([{due:42,label:"A"},{due:23,label:"B"},null,{due:1},{due:86400010,label:"x"}],0)
        compare(list.length,2)
        compare(list[0].label,"B")
    }

    function test_capture_links() {
        const graph = new Map()
        function node(id,media,name,props) {
            return {id,type:"PipeWire:Interface:Node",info:{state:"running",props:Object.assign(
                {"media.class":media,"node.name":name},props||{})}}
        }
        function edge(id,output,input) {
            return {id,type:"PipeWire:Interface:Link",info:{"input-node-id":input,"output-node-id":output,state:"active"}}
        }
        Capture.merge(graph,[
            node(1,"Audio/Source","alsa"),node(2,"Stream/Input/Audio","record",{"client.id":"41"}),
            {id:41,type:"PipeWire:Interface:Client",info:{props:{"application.name":"Recorder"}}},
            node(3,"Audio/Sink","alsa-out"),node(4,"Stream/Input/Audio","monitor",{"stream.capture.sink":true}),
            node(5,"Video/Source","v4l2"),node(6,"Stream/Input/Video","meeting",{"application.name":"Browser"}),
            node(7,"Video/Source","xdpw-screen-cast"),node(8,"Stream/Input/Video","share"),
            node(9,"Video/Source","unknown"),edge(100,1,2),edge(101,1,2),edge(102,3,2),edge(103,1,4),
            edge(104,5,6),edge(105,7,8),edge(106,9,8)])
        const apps = Capture.list(graph,["Browser","Viewer"])
        compare(apps.map(x=>x.kind),["mic","camera","screen","video","camera"])
        compare(apps.map(x=>x.app),["Recorder","Browser","share","share","Viewer"])
        verify(!Capture.merge(graph, [
            {id:1, info:{params:{Props:[{volume:0.42}]}}},
            {id:5, info:{state:"running"}}, edge(101,1,2),
            {id:42, type:"PipeWire:Interface:Port", info:{props:{}}},
            {id:42, info:null}
        ]))
        compare(Capture.list(graph,["Browser","Viewer"],true), [])
        verify(Capture.merge(graph,[{id:101,info:{state:"paused"}}]))
        verify(Capture.merge(graph,[{id:101,info:{state:"active"}}]))
        Capture.merge(graph,[{id:100,info:null},{id:101,info:{state:"paused"}},{id:5,info:{state:"suspended"}},{id:8,info:null}])
        compare(Capture.list(graph,[]),[])
        Capture.merge(graph,[{id:101,info:{state:"active"}}])
        compare(Capture.list(graph,[])[0].app,"Recorder")
    }

    function test_sharing_requires_a_live_screen_and_a_sharing_client() {
        const graph = new Map()
        function camera(media, name) {
            return {id:1,type:"Node",info:{state:"running",props:{"media.class":media,"node.name":name}}}
        }
        function client(app) {
            return {id:9,type:"Client",info:{props:{"application.process.binary":app}}}
        }
        function target(id, name) {
            return {id,type:"Node",info:{state:"running",props:{"media.class":"Stream/Input/Video","client.id":9,"media.name":name}}}
        }
        function link(id, input, state) {
            return {id,type:"Link",info:{"input-node-id":input,"output-node-id":1,state}}
        }
        function sharing(...events) {
            Capture.merge(graph,events)
            const sharing = Capture.list(graph,[]).some(row => row.sharing)
            compare(Capture.list(graph,[],true).length, sharing ? 1 : 0)
            return sharing
        }
        verify(!sharing(camera("Video/Source","xdpw-screen-cast"),target(2,"Video"),client("Discord")))
        verify(!sharing(link(3,2,"paused")))
        verify(sharing(link(3,2,"active")))
        verify(!sharing(camera("Video/Source","screen webcam v4l2")))
        verify(!sharing(camera("Video/Source","unknown")))
        const role = camera("Video/Source","portal")
        role.info.props["media.role"] = "Screen"
        verify(sharing(role))
        role.info.props["device.api"] = "libcamera"
        verify(!sharing(role))
        verify(!sharing(camera("Video/Source","xdg-desktop-portal-wlr"),client("obs-studio")))
        verify(!sharing(client("kooha")))
        verify(!sharing(client("ffmpeg")))
        for (const app of ["Chromium","firefox","vesktop","Discord","webrtc-consumer","Google Chrome"])
            verify(sharing(client(app)),app)
        verify(!sharing({id:2,info:{state:"idle"}}))
        verify(sharing(target(2,"Video"),target(4,"Video"),link(5,4,"active")))
        verify(sharing({id:3,info:null}))
        verify(!sharing({id:5,info:null}))
        verify(!sharing(camera("Audio/Source","xdpw-screen-cast"),link(5,4,"active")))
        verify(!sharing(camera("Video/Source","xdpw-screen-cast"),{id:9,info:null}))
    }

    function test_transition_targets() {
        const palette=Array.from({length:16},(_,i)=>"#"+String(i+10).repeat(3))
        for (let k=0; k<Gallery.groups.length; k++) {
            const group=Gallery.groups[k], layout=Gallery.layout(940,560,1,group)
            const grid=Gallery.grid(layout.cols,layout.lines,false)
            Gallery.render(grid,{group:k,index:0},0.34,0)
            const cells=Morph.destinations(grid,layout,!!group.mosaic,palette)
            verify(cells.every(c=>c.glyph && c.ink && c.x>=0 && c.x<940 && c.y>=0 && c.y<560))
        }
        for (const [w,h] of [[1280,800],[3840,2160],[1080,1920]]) {
            const shape = Morph.geometry(w,h)
            const n=shape.cols*shape.rows
            verify(n<=1850 && n>0)
            const rgba=new Uint8Array(n*16)
            rgba[4]=255; rgba[7]=255
            const dest={x:80,y:90,glyph:"O",ink:"#ffa500"}
            const all=Morph.particles(rgba,shape,[dest])
            compare(all.length,n)
            compare(all.filter(p=>p.destination).length,1)
            compare(all[0].ink.toString(),"#ff0000")
            compare(Morph.ease(0.1,0.3,0),0)
            compare(Morph.ease(0.1,0.3,1),1)
        }
    }
}
