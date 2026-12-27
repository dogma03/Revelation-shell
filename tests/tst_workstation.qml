import QtQuick
import QtTest
import "../quickshell/WindowOps.js" as Ops
import "../quickshell/DevicePolicy.js" as Policy
import "../control/ResourceMap.js" as Treemap

TestCase {
    name: "Workstation"

    function test_map_proportions() {
        const rows = [45,33,13,6,2,1].map(bytes => ({bytes}))
        const tiles = Treemap.layout(rows,600,200)
        compare(tiles.length,rows.length)
        for (const tile of tiles) {
            fuzzyCompare(tile.w*tile.h,1200*rows[tile.index].bytes,0.01)
            verify(tile.x >= 0 && tile.y >= 0 && tile.x+tile.w <= 600.01 && tile.y+tile.h <= 200.01)
            for (const other of tiles) {
                if (tile === other) continue
                verify(tile.x+tile.w <= other.x+0.01 || other.x+other.w <= tile.x+0.01
                    || tile.y+tile.h <= other.y+0.01 || other.y+other.h <= tile.y+0.01)
            }
        }
        compare(Treemap.layout([],800,400).length,0)
    }

    function test_mapped_once() {
        const outputs = ["eDP-1", "DP-1"]
        const rules = [{app:"browser",tag:1,output:""}, {app:"chat",tag:3,output:"DP-1"}]
        const old = {id:12,app:"chat",output:"eDP-1",tags:[4]}
        const blank = {id:13,app:"",output:"eDP-1",tags:[4]}
        let state = Ops.route(null,[old,blank],rules,outputs)
        compare(state.commands.length,0)
        blank.app = "chat"
        const fresh = {id:14,app:"",output:"eDP-1",tags:[2]}
        state = Ops.route(state.seen,[old,blank,fresh],rules,outputs)
        compare(state.commands.length,0)
        fresh.app = "chat"
        state = Ops.route(state.seen,[old,blank,fresh],rules,outputs)
        compare(state.commands,[["mmsg","dispatch","tagcrossmon,3,DP-1","client,14"]])
        fresh.tags = [6]
        compare(Ops.route(state.seen,[fresh],rules,outputs).commands.length,0)
        compare(Ops.route(new Map(),[fresh],rules,["eDP-1"]).commands[0][2],"tagsilent,3")
        const missing = {id:19,app:"browser",output:"",tags:[2]}
        const pending = Ops.route(new Map(),[missing],rules,[""])
        compare(pending.commands.length,0)
        missing.output = "DP-1"
        compare(Ops.route(pending.seen,[missing],rules,[""]).commands[0][2],"tagsilent,1")
        fresh.scratch = true
        compare(Ops.route(new Map(),[fresh],rules,outputs).commands.length,0)
        compare(Ops.route(new Map(),[{id:18,app:"browser",output:"eDP-1",tags:[1]}],rules,outputs).commands.length,0)
    }

    function test_union_of_visible_windows() {
        const screen = {x:-1920,y:40,width:1920,height:1080,name:"DP-1"}
        const left = {id:14,x:-1912,y:78,width:945,height:1034,monitor:"DP-1",is_visible:true}
        const right = Object.assign({},left,{id:15,x:-953})
        const covers = list => Ops.covered(screen,Ops.clients(list),30,0)
        verify(covers([left,right]))
        verify(!covers([left,left,left]))
        verify(!covers([left,Object.assign({},right,{x:-749})]))
        verify(!covers([left,Object.assign({},right,{is_visible:false})]))
        verify(!covers([left,Object.assign({},right,{monitor:"DP-2"})]))
        verify(!covers([left,Object.assign({},right,{height:700})]))
        verify(!covers([{id:12,is_fullscreen:true,monitor:"DP-1"}]))
        verify(covers([{id:12,is_fullscreen:true,is_visible:true,monitor:"DP-1"}]))
        verify(!covers([]))
    }

    function test_charge_estimates() {
        compare(Policy.chargeTime("Charging",50,80,32,64,24),48)
        compare(Policy.chargeTime("Charging",50,100,32,64,24),80)
        compare(Policy.chargeTime("Charging",50,60,32,64,24),16)
        compare(Policy.chargeTime("Charging",80,80,51.2,64,20),-1)
        compare(Policy.chargeTime("Not_charging",50,80,32,64,20),-1)
        compare(Policy.chargeTime("Charging",50,80,32,64,0),-1)
        compare(Policy.chargeTime("Charging",50,80,-1,64,20),-1)
    }

    function test_forecast() {
        const at = new Date(2026,11,25,16,0,0).getTime()
        compare(Policy.forecast(at,"18:00",240,76),{tomorrow:false,left:120,percent:38})
        compare(Policy.forecast(at,"18:00",45,12),{tomorrow:false,left:-75,percent:0})
        compare(Policy.forecast(at,"01:20",500,98),{tomorrow:true,left:-60,percent:0})
        compare(Policy.forecast(at+20000,"16:00",31,12).percent,12)
        compare(Policy.forecast(at,"23:60",100,50),null)
        compare(Policy.forecast(at,"18:00",-1,88),null)
    }

    function test_output_lost() {
        const wired = {sink:"alsa_output.pci",port:"analog-output-headphones",selected:true}
        const speaker = {sink:wired.sink,port:"analog-output-speaker",selected:true}
        const bt = {sink:"bluez_output.01.1",port:"",selected:true}
        verify(Policy.lostHeadphones(wired,[speaker]))
        verify(Policy.lostHeadphones(bt,[]))
        verify(!Policy.lostHeadphones(null,[speaker]))
        verify(!Policy.lostHeadphones(speaker,[wired]))
        verify(!Policy.lostHeadphones(bt,[wired]))
        verify(!Policy.lostHeadphones(wired,[wired]))
        verify(!Policy.lostHeadphones(wired,[Object.assign({},wired,{selected:false})]))
        verify(!Policy.headphones({sink:bt.sink,port:"speaker-output"}))
        verify(!Policy.headphones({sink:bt.sink,port:"",label:"Bluetooth Speaker"}))
        verify(Policy.headphones({sink:"alsa_output.usb-USB_Headset",port:"analog-output"}))
        verify(Policy.headphones({sink:"alsa_output.usb",port:"",label:"Беспроводная гарнитура"}))
    }
}
