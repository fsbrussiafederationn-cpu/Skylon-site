extends SceneTree
# Real touch dispatch on the terrain chart and flight progress with an
# in-memory ConfigFile, independent of user://pilot.cfg.
const Nav=preload("res://flight/navigation.gd")
const Chart=preload("res://flight/chart.gd")
class Pilot extends Node3D:
    var airborne:=true
    var heading:=0.
    var velocity:=Vector3(0,0,-100)

class Session extends Node:
    var nav_points:Array=[]
    var nav=Nav.new()
    var player=Pilot.new()
    var trial
    var traffic
    var paused:=true
    var ground_map
    var saved:=ConfigFile.new()
    var message:=""
    func save_state():saved.set_value("pilot","nav_points",nav_points)
    func resume():paused=false
    func _say(s):message=s
    func ground_height(_x,_y):return 100.

var g:=Session.new()
var chart
var checks:=0
var bad:=0

func _initialize():call_deferred("_start")
func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(label)

func drag(p:Vector2,q:Vector2,cancel:=false):
    for i in 3:
        var e:InputEvent=InputEventScreenDrag.new() if i==1 else InputEventScreenTouch.new()
        e.position=chart._origin+(p if i==0 else q)*chart._factor
        e.index=1
        if i!=1:
            e.pressed=i==0
            e.canceled=i==2 and cancel
        root.push_input(e,true)

func key(k:String):
    var p:Vector2=Chart.NAV_KEYS[k].get_center()
    drag(p,p)

func _start():
    g.ground_map=g
    root.add_child(g)
    g.add_child(g.player)
    g.nav.begin(g)
    chart=Chart.new()
    chart.game=g
    g.add_child(chart)
    await process_frame
    expect(not g.nav.active(g),"initially no guidance")
    expect(not chart._editing,"starts in terrain mode")
    var a:=Vector2(560,500)
    var b:=Vector2(245,150)
    var c:=Vector2(155,215)
    drag(a,a)
    expect(chart._spot.distance_to(Vector2(21200,16000))<.2,"original terrain pick")
    key("editor")
    expect(chart._editing,"starts editing")
    key("point")
    expect(g.nav_points.size()==1,"added first waypoint")
    await process_frame
    drag(b,b)
    key("point")
    expect(g.nav_points.size()==2,"appended second waypoint")
    var initial:Vector2=g.nav_points[1]
    drag(b,c,true)
    expect(initial==g.nav_points[1],"canceled touch ignored")
    drag(b,Vector2(5,5))
    expect(initial==g.nav_points[1],"drag off chart discarded")
    drag(b,a)
    expect(initial==g.nav_points[1],"overlapping move rejected")
    drag(b,c)
    expect(chart._point(g.nav_points[1]).distance_to(c)<.1,"moved point")
    key("home")
    expect(g.nav_points.size()==3 and g.nav_points.back()==Vector2.ZERO,"added runway")
    key("home")
    expect(g.nav_points.size()==3,"duplicate runway prevented")
    key("reverse")
    expect(g.nav_points.front()==Vector2.ZERO,"itinerary reversed")
    key("next")
    expect(g.nav.cursor==1,"skipped active point")
    drag(c,c)
    expect(chart._selected==1,"hit saved point")
    key("point")
    expect(g.nav_points.size()==2 and g.nav.cursor==1,"deleted active point")
    var saved:=ConfigFile.new()
    expect(saved.parse(g.saved.encode_to_text())==OK,"plan serialization")
    var positions:Array=saved.get_value("pilot","nav_points")
    expect(positions.size()==2 and positions[0]==Vector2.ZERO and positions[1].distance_to(g.nav_points[1])<.2,"saved coordinates")
    key("next")
    expect(not g.nav.active(g),"no more legs")
    key("next")
    expect(g.nav.active(g) and g.nav.cursor==0,"restart")
    key("clear")
    expect(chart._confirm and not g.nav_points.is_empty(),"clear confirmation")
    key("clear")
    expect(g.nav_points.is_empty() and not g.nav.active(g),"clear confirmed")
    key("editor")
    expect(not chart._editing,"return to terrain mode")
    await process_frame
    drag(Chart.RESUME.get_center(),Chart.RESUME.get_center())
    expect(not g.paused,"resume from map")
    chart.free()
    var n=g.nav
    g.nav_points=[null,Vector2(INF,0),3,Vector2(-30000,0),Vector2.ZERO,Vector2(1,0)]
    n.begin(g)
    expect(g.nav_points==[Vector2.ZERO],"sanitize old plan")
    n.clear(g)
    for i in 8:expect(n.put(g,Vector2(0,-1000.*(i+1))),"eight legs")
    expect(not n.put(g,Vector2.ZERO),"limit")
    expect(n.remaining(g)==8000.,"total distance")
    expect(n.eta(g,n.remaining(g))=="01:20","estimated travel time")
    g.player.velocity=Vector3(0,300,0)
    expect(n.eta(g,1000.)=="—","no ground speed")
    g.player.position.z=-700
    g.player.airborne=false
    n.tick(g,.1)
    expect(n.cursor==0,"grounded")
    g.player.airborne=true
    g.paused=true
    n.tick(g,.1)
    expect(n.cursor==0,"paused")
    g.paused=false
    n.tick(g,.1)
    expect(n.cursor==1,"inside 450 m radius")
    n.remove(g,0)
    expect(n.cursor==0,"removed passed point")
    g.player.position.z=-2520
    n.tick(g,.1)
    expect(n.cursor==1,"full segment checked")
    g.trial=Node3D.new()
    g.add_child(g.trial)
    g.player.position.z=-3000
    n.tick(g,.1)
    expect(not n.active(g) and n.cursor==1,"slalom suppresses free guidance")
    g.trial.free()
    g.trial=null
    for i in range(3,9):
        g.player.position.z=-i*1000
        n.tick(g,.1)
    expect(not n.active(g) and g.message=="Маршрут пройден","route finished")
    for i in 250:n.tick(g,.75)
    expect(n.trace.size()==240 and n.trace[-1]==Vector2(0,-8000),"3 minute trail capped")
    n.begin(g)
    expect(n.trace.size()==1 and n.cursor==0 and g.nav_points.size()==7,"plan retained, per-flight trace reset")
    g.free()
    print("[Navigation] %d checks, %d failures"%[checks,bad])
    quit(int(bad>0))
