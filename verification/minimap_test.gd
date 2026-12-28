extends SceneTree
const Map=preload("res://systems/minimap.gd")
class Pilot:
    extends Node3D
    var heading:=0.
class Mission:
    extends RefCounted
    var target:=Vector3(7400.,0.,-3560.)
    var tracked:=true
class Trial:
    extends RefCounted
    var centers:=[Vector3.ZERO,Vector3(436.,560.,1351.),Vector3(1170.,600.,1390.)]
    var passed:=1
class Traffic:
    extends Node3D
    var bots:=[]
class Surface:
    extends Control
    var game
    var active:=true
    func _draw():
        if active:game.minimap.paint(self,Rect2(320,130,176,176))

var minimap=Map.new()
var region_world
var region:=0
var map_scale:=1
var traffic=Traffic.new()
var player=Pilot.new()
var nav={"cursor":1}
var nav_points:=[Vector2(6400,3410),Vector2(-1275,-2150),Vector2(1670,-2080)]
var director
var trial
var failed:=0
var passed:=0

func _initialize():call_deferred("_start")
func check(result:bool,label:String):
    if result:passed+=1
    else:
        failed+=1
        push_error("Map "+label)

func _start():
    var hud=Surface.new()
    hud.game=self
    root.add_child(hud)
    root.add_child(traffic)
    root.add_child(player)
    for point in [Vector3(-2100,1820,2090),Vector3(-8700,820,1700)]:
        var bot:=Node3D.new()
        bot.position=point
        traffic.add_child(bot)
        traffic.bots.append(bot)
    player.heading=.789
    await process_frame
    await process_frame
    var panel=minimap._panel
    check(is_instance_valid(panel) and panel.visible,"panel visible on first draw")
    if panel:
        check(panel.redraws==1,"one draw")
        check(panel.at(Vector2.ZERO)==Vector2(88.,88.),"chart centered")
        check(panel.nearby.size()==1,"regional filtering")
        check(panel.route.size()==2 and panel.route[0]==nav_points[1],"remaining waypoints")
        check(panel.strips.size()==3,"all runways")
        check(panel.heading==player.heading,"heading")
        if "screenshots" in OS.get_cmdline_user_args():
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("/dev/shm/p5/minimap.png")
        minimap._next=Time.get_ticks_usec()+999999
        hud.queue_redraw()
        await process_frame
        await process_frame
        check(panel.redraws==1,"throttle redundant HUD draws")
        for i in 5:
            region=i
            panel.update_map(self)
            check(panel.chart!=null and panel.area_id==i,"chart %d"%i)
        director=Mission.new()
        panel.update_map(self)
        check(panel.route==PackedVector2Array([Vector2(7400,-3560)]),"mission waypoint")
        director.tracked=false
        panel.update_map(self)
        check(panel.route.is_empty(),"secret waypoint hidden")
        director=null
        trial=Trial.new()
        panel.update_map(self)
        check(panel.route.size()==2 and panel.route[0]==Vector2(436.,1351.),"trial gate sequence")
        trial=null
        for k in range(1,4):
            map_scale=k
            for point in [Vector3.ZERO,Vector3(14820.,640.,-14900.),Vector3(-14999.,700.,14000.),Vector3(29880.,700.,29980.),Vector3(-29920.,700.,-29950.)]:
                player.position=point
                panel.update_map(self)
                check(panel.scope.has_point(Vector2(point.x,point.z)),"player visible")
                check(Rect2(-30000.,-30000.,60000.,60000.).encloses(panel.scope),"legal viewport")
        map_scale=3
        panel.update_map(self)
        check(panel.scope.size==Vector2(60000.,60000.) and panel.nearby.size()==2,"full scope")
        hud.active=false
        hud.queue_redraw()
        await process_frame
        await process_frame
        check(not panel.visible,"no stale overlay on hidden HUD")
        hud.active=true
        map_scale=1
        hud.queue_redraw()
        await process_frame
        await process_frame
        check(panel.visible,"return to flight")
        map_scale=0
        hud.queue_redraw()
        await process_frame
        await process_frame
        check(not panel.visible,"disabled")
    hud.queue_free()
    traffic.queue_free()
    player.queue_free()
    await process_frame
    print("[Minimap] ",passed," passed, ",failed," failed")
    quit(int(failed>0))
