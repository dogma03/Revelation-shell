import QtQuick
import QtTest
import "../quickshell/WindowOps.js" as Ops
import "../quickshell/WidgetArt.js" as Art

TestCase {
    name: "DesktopTools"

    function test_client_visibility_and_stacking() {
        const base = {monitor: "eDP-1", tags: [2], x: -200, y: 20, width: 400, height: 300,
                      is_visible: true, pid: 78, appid: "editor"}
        const clients = Ops.clients({clients:[
            Object.assign({},base,{id:71,is_focused:true}),
            Object.assign({},base,{id:72,x:0,is_floating:true}),
            Object.assign({},base,{id:73,is_fullscreen:true,is_visible:false}),
            Object.assign({},base,{id:74,is_fullscreen:true,is_minimized:true}),
            Object.assign({},base,{id:75,is_fullscreen:true,monitor:"HDMI-A-1"})
        ]})
        compare(Ops.under(clients,"eDP-1",-200,20).pid,78)
        compare(Ops.under(clients,"eDP-1",-50,100).id,71)
        compare(Ops.under(clients,"eDP-1",18,100).id,72)
        compare(Ops.under(clients,"HDMI-A-1",18,100).id,75)
        compare(Ops.under(clients,"eDP-1",18,320),null)
        compare(Ops.under(clients,"eDP-1",-201,100),null)
    }

    function test_targeted_dispatch() {
        const editor = {id:42,output:"eDP-1"}
        compare(Ops.command(editor,"eDP-1",3),["mmsg","dispatch","tagsilent,3","client,42"])
        compare(Ops.command(editor,"HDMI-A-1",6),["mmsg","dispatch","tagcrossmon,6,HDMI-A-1","client,42"])
        compare(Ops.command(editor,"",0),["mmsg","dispatch","focusid","client,42"])
        compare(Ops.command(null,"eDP-1",9),["mmsg","dispatch","viewcrossmon,9,eDP-1"])
        compare(Ops.command(editor,"eDP-1",0),[])
        compare(Ops.command(editor,"HDMI-A-1,2",5),[])
        compare(Ops.command({id:-2},"eDP-1",1),[])
    }

    function test_wave_tracks_audio() {
        compare(Art.wave([],60),[])
        const rows = Art.wave([0,8,0],101)
        compare(rows.length,4)
        for (const row of rows) {
            compare(row.length,101)
            compare(row[50],"█")
            compare(row[0],row[100])
        }
        verify(rows[3][0] === "·")
    }
}
