extends Control
## North is -Z. Board coordinates are independent of HUD scaling and safe insets.
const Regions=preload("res://maps/registry.gd")
const RELIEF = preload("res://flight/chart.res")
const FONT = preload("res://fonts/NotoSansDisplay.ttf")
const BOARD := Vector2(1128,664)
const MAP := Rect2(48,40,600,600)
const SCALE:=Regions.WIDTH/MAP.size.x
const SECTOR:=Regions.WIDTH/6.
const CLOSE := Rect2(1045,18,64,62)
const RESUME := Rect2(688,576,404,62)
const GOLD := Color("ffd093")
const WHITE := Color("f5f8fc")
const DIM := Color("bdcbd9")
const BLUE := Color("89dfed")
const EDGE := Color("98afb951")
const INK := Color("0d151f")
var game
var _atlas:Texture2D=RELIEF
var _region_title:="ДОЛИНА"
var _locations:Dictionary={}
var _strips:Array[Vector2]=[]
var _face := FontVariation.new()
var _heavy := FontVariation.new()
var _origin := Vector2.ZERO
var _factor := 1.
var _pressed := ""
var _id := -2
var _spot := Vector2.ZERO
var _home := true
# Terrain and waypoints are children of a single clipped sheet. Zoom only
# changes the chart projection. It never allocates a zoomed texture.
class ReliefSheet:
    extends Control
    var chart
    func _draw():
        if not is_instance_valid(chart.game.player):return
        var p:Vector3=chart.game.player.position
        chart._terrain(Vector2(p.x,p.z),chart.game.player.heading,self)

var _clip:=Control.new()
var _sheet:=ReliefSheet.new()
var _zoom:=1.
var _center:=Vector2.ZERO
var _touches:={}
var _pinching:=false
var _anchor:=Vector2.ZERO
var _start_span:=1.
var _start_zoom:=1.
var _before:=[]

const NAV_KEYS:={
    "undo":Rect2(688,520,159,48),
    "editor":Rect2(856,520,236,48),
    "clear":Rect2(945,89,147,46),
    "point":Rect2(688,184,199,50),
    "home":Rect2(894,184,198,50),
    "reverse":Rect2(688,242,199,50),
    "next":Rect2(894,242,198,50),
}
var _editing:=false
var _moving:=false
var _selected:=-1
var _note:=""
var _confirm:=false

func _select(index:int):
    _selected=index
    _spot=game.nav_points[index] if index>=0 else Vector2.ZERO
    _home=_spot==Vector2.ZERO

func _insert_idx()->int:
    if _selected>=0:return -1
    var best:=12.
    var result:=-1
    for i in range(1,game.nav_points.size()):
        var a:=_point(game.nav_points[i-1])
        var b:=_point(game.nav_points[i])
        var d:=Geometry2D.get_closest_point_to_segment(_point(_spot),a,b).distance_to(_point(_spot))
        if d<best:
            best=d
            result=i
    return result

func _press(key:String):
    var clear_confirmed:=_confirm
    _confirm=false
    _note=""
    var points:Array=game.nav_points
    var nav=game.nav
    match key:
        "undo":
            if nav.undo(game):_select(-1)
            else:_note="Пока нечего отменять"
        "editor":
            _editing=not _editing
            if _editing and not points.is_empty():
                _select(mini(nav.cursor,points.size()-1))
            else:_selected=-1
        "point","home":
            if key=="point" and _selected>=0:
                nav.remove(game,_selected)
                _selected=-1
            else:
                var at:=Vector2.ZERO if key=="home" else _spot
                var insert_at:=_insert_idx() if key=="point" else -1
                if insert_at>0:
                    if nav.insert(game,at,insert_at):_select(insert_at)
                    else:_note="Нужно по 1 км с двух сторон и место в плане"
                elif nav.put(game,at):
                    _select(points.size()-1)
                elif points.size()>=nav.MAX_POINTS:_note="Лимит 8 точек. Удали любую из них."
                else:_note="Нужен 1 км между точками и 600 м до края."
        "reverse":
            nav.reverse(game)
            if not points.is_empty():_select(0)
        "next":
            if not points.is_empty():
                nav.cursor=mini(points.size(),nav.cursor+1) if nav.active(game) else 0
                _select(mini(nav.cursor,points.size()-1))
        "clear":
            if points.is_empty():return
            if clear_confirmed:
                nav.clear(game)
                _select(-1)
            else:
                _confirm=true
                _note="Нажми «Да, стереть», чтобы удалить план."
    queue_redraw()

func _begin_pick(p:Vector2):
    _note=""
    _confirm=false
    _selected=-1
    if _editing:
        var radius:=18.
        for i in game.nav_points.size():
            var d:=_point(game.nav_points[i]).distance_to(p)
            if d<radius:
                _selected=i
                radius=d
        if _selected>=0:
            _select(_selected)
            return
    _pick(p)

func _end_pick(canceled:bool):
    if not _moving:return
    _moving=false
    if canceled:_select(_selected)
    elif not game.nav.put(game,_spot,_selected):
        _note="Нужен 1 км между точками и 600 м до края."
        _select(_selected)


func _ready():
    if game!=null and is_instance_valid(game.get("region_world")):
        var world=game.region_world
        _atlas=world.thumbnail(game.region)
        if _atlas==null:_atlas=RELIEF
        _region_title=world.NAMES[game.region].to_upper()
        _strips=world.strips
        for key in world.features:
            var v:Vector3=world.features[key]
            _locations[Vector2(v.x,v.z)]=key
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _face.base_font=FONT
    _face.variation_opentype={0x77676874:510.}
    _heavy.base_font=FONT
    _heavy.variation_opentype={0x77676874:740.}
    mouse_filter=Control.MOUSE_FILTER_STOP
    texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    if is_instance_valid(game.trial):
        var target:Vector3 = game.trial.target
        _spot=Vector2(target.x,target.z)
        _home=false
    elif not game.nav_points.is_empty():
        _editing=true
        _select(mini(game.nav.cursor,game.nav_points.size()-1))
    _clip.clip_contents=true
    _clip.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _sheet.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _sheet.chart=self
    add_child(_clip)
    _clip.add_child(_sheet)
    _sheet.position=-MAP.position
    resized.connect(_layout)
    _layout()

func _layout():
    var area:=Rect2(Vector2.ZERO,size)
    if OS.has_feature("mobile"):
        var window:=Vector2(DisplayServer.window_get_size())
        var safe:=Rect2(DisplayServer.get_display_safe_area())
        if safe.has_area() and window.x>0. and window.y>0.:
            var ratio:=size/window
            var usable:=area.intersection(Rect2(safe.position*ratio,safe.size*ratio))
            if usable.has_area(): area=usable
    _factor=minf((area.size.x-32.)/BOARD.x,(area.size.y-32.)/BOARD.y)
    _origin=(area.get_center()-BOARD*_factor*.5).round()
    _clip.scale=Vector2.ONE*_factor
    _clip.position=_origin+MAP.position*_factor
    _clip.size=MAP.size
    queue_redraw()

func back():
    if not is_queued_for_deletion() and game.paused: game.resume()

func _area(p:Vector2) -> String:
    if CLOSE.grow(9).has_point(p): return "close"
    if RESUME.has_point(p): return "resume"
    if game.get("sector") and not _editing and _home:
        for i in 4:
            if game.sector.hp[i] and _site_button(i).has_point(p):return "site_"+str(i)
    if MAP.has_point(p):
        var mixed=game.get("sector")
        if mixed and not _editing:
            var best:=26.
            var result:="relief"
            for i in mixed.centers.size():
                if not mixed.hp[i]:continue
                var at:Vector3=mixed.centers[i]
                var distance:=p.distance_to(_point(Vector2(at.x,at.z)))
                if distance<best:
                    best=distance
                    result="site_"+str(i)
            return result
        return "relief"
    if not is_instance_valid(game.trial):
        for key in NAV_KEYS:
            if (_editing or key=="editor") and NAV_KEYS[key].has_point(p):return key
    return ""

func _pick(p:Vector2):
    if not MAP.has_point(p):return
    _home=p.distance_to(_point(Vector2.ZERO))<14.
    _spot=Vector2.ZERO if _home else _world_at(p)
    if not _home:
        var best:=14.
        for point:Vector2 in _locations:
            if not _layer("sights") and not _strips.has(point):continue
            var d:=p.distance_to(_point(point))
            if d<best:
                _spot=point
                best=d
    queue_redraw()

func _world_at(p:Vector2)->Vector2:
    return _center+(p-MAP.get_center())*(SCALE/_zoom)

func _zoom_at(anchor:Vector2,p:Vector2,z:float):
    _zoom=clampf(z,1.,10.)
    var limit:=Vector2.ONE*Regions.HALF*(1.-1./_zoom)
    _center=(anchor-(p-MAP.get_center())*(SCALE/_zoom)).clamp(-limit,limit)
    queue_redraw()

func _gesture(e,p:Vector2)->bool:
    if e is InputEventMouseButton:
        if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and MAP.has_point(p):
            if e.pressed:_zoom_at(_world_at(p),p,_zoom*(1.25 if e.button_index==MOUSE_BUTTON_WHEEL_UP else .8))
            return true
        return _pinching
    if e is InputEventMouseMotion:return _pinching
    var id:int=e.index
    if e is InputEventScreenTouch:
        if e.pressed:
            if not MAP.has_point(p):return _pinching
            if _touches.is_empty() and _id==-2:
                _before=[_spot,_home,_selected,_confirm,_note]
                _touches[id]=p
                if e.double_tap and _zoom>1.:
                    _pinching=true
                    _zoom_at(Vector2.ZERO,p,1.)
            elif _touches.size()==1:
                _touches[id]=p
                _pinching=true
                # A first finger may have picked or dragged a numbered fix.
                # Roll it back before panning, with no route edits committed.
                _moving=false
                _spot=_before[0]
                _home=_before[1]
                _selected=_before[2]
                _confirm=_before[3]
                _note=_before[4]
                _id=-2
                _pressed=""
                var pair:=_touches.values()
                _anchor=_world_at((pair[0]+pair[1])*.5)
                _start_span=maxf(12.,pair[0].distance_to(pair[1]))
                _start_zoom=_zoom
                queue_redraw()
        else:
            _touches.erase(id)
            var capture:=_pinching
            if _touches.is_empty():_pinching=false
            return capture
    elif _touches.has(id):
        _touches[id]=p
        if _pinching and _touches.size()==2:
            var pair:=_touches.values()
            _zoom_at(_anchor,(pair[0]+pair[1])*.5,_start_zoom*pair[0].distance_to(pair[1])/_start_span)
    return _pinching

func _input(e):
    if not game.paused or is_queued_for_deletion():return
    if e is InputEventKey:
        if e.keycode in [KEY_ESCAPE,KEY_M]:
            get_viewport().set_input_as_handled()
            if e.pressed and not e.echo:back()
        return
    var mouse:=e is InputEventMouseButton or e is InputEventMouseMotion
    if not mouse and not (e is InputEventScreenTouch or e is InputEventScreenDrag):return
    var finger:int=-1 if mouse else e.index
    var local:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    var pos:Vector2=(local-_origin)/_factor
    if _gesture(e,pos):
        get_viewport().set_input_as_handled()
        return
    if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:return
    var drag:=e is InputEventScreenDrag or e is InputEventMouseMotion
    if drag and finger!=_id:return
    get_viewport().set_input_as_handled()
    if drag:
        if _pressed=="relief":
            if _selected>=0:
                if not _moving and pos.distance_to(_point(_spot))<5:return
                _moving=true
            _pick(pos)
    elif e.pressed and _id==-2:
        _id=finger
        _pressed=_area(pos)
        if _pressed=="relief":_begin_pick(pos)
        queue_redraw()
    elif not e.pressed and finger==_id:
        var canceled:bool=e is InputEventScreenTouch and e.canceled
        var key:=_pressed if _pressed==_area(pos) and not canceled else ""
        _end_pick(key!="relief")
        _pressed=""
        _id=-2
        queue_redraw()
        if key in ["close","resume"]:back()
        elif key.begins_with("site_") and game.get("sector"):
            game.sector.choose(int(key.right(1)))
            back()
        elif key in NAV_KEYS:_press(key)

func _notification(what:int):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        _touches.clear()
        _pinching=false
        _end_pick(true)
        _pressed=""
        _id=-2
        queue_redraw()

func _text(x:float,y:float,s:String,px:=21,color:=WHITE,bold:=false,align:=0.,canvas:Control=self):
    var font:=_heavy if bold else _face
    var width:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
    canvas.draw_string(font,Vector2(x-width*align,y).round(),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _panel(r:Rect2,bg:Color,rim:Color,cut:=12.):
    var a:=r.position
    var b:=r.end
    var path:=PackedVector2Array([a+Vector2(cut,0),Vector2(b.x,a.y),b-Vector2(0,cut),
        b-Vector2(cut,0),Vector2(a.x,b.y),a+Vector2(0,cut)])
    draw_colored_polygon(path,bg)
    path.append(path[0])
    draw_polyline(path,rim,1.35,true)

func _point(pos:Vector2)->Vector2:
    return MAP.get_center()+(pos.clamp(Vector2.ONE*-Regions.HALF,Vector2.ONE*Regions.HALF)-_center)*(_zoom/SCALE)

func _sector(p:Vector2)->String:
    var column:=clampi(floori((p.x+Regions.HALF)/SECTOR),0,5)
    var row:=clampi(floori((p.y+Regions.HALF)/SECTOR),0,5)
    return "ABCDEF"[column]+str(row+1)

func _pilot(pos:Vector2,heading:float,canvas:Control=self):
    var dir:=Vector2.UP.rotated(heading)
    var side:=dir.orthogonal()
    var v:=PackedVector2Array([pos+dir*15.,pos-dir*10.+side*10.,pos-dir*5.,pos-dir*10.-side*10.])
    canvas.draw_colored_polygon(v,GOLD)
    v.append(v[0])
    canvas.draw_polyline(v,INK,2.4,true)

func _runway(pos:Vector2,length:float,canvas:Control=self):
    canvas.draw_rect(Rect2(pos-Vector2(5.,length*.5),Vector2(10,length)),INK)
    for dx in [-4,4]:
        canvas.draw_line(pos+Vector2(dx,-length*.5),pos+Vector2(dx,length*.5),WHITE,2.)
    canvas.draw_dashed_line(pos+Vector2(0,-length*.5),pos+Vector2(0,length*.5),WHITE,1.5,4.)

func _bot(p:Vector2,canvas:Control=self):
    canvas.draw_circle(p,6.6,INK,true,-1,true)
    canvas.draw_circle(p,4.2,WHITE,true,-1,true)

func _route(canvas:Control=self):
    var points:=PackedVector2Array()
    for gate:Vector3 in game.trial.centers:
        points.append(_point(Vector2(gate.x,gate.z)))
    canvas.draw_polyline(points,INK,4.,true)
    var next:int=game.trial.passed
    for i in range(1,points.size()):
        var color:=BLUE if i>next else (GOLD if i==next else DIM)
        canvas.draw_line(points[i-1],points[i],color,2.,true)
    for i in points.size():
        var pos:=points[i]
        var active:=i==next
        var radius:=10. if active else 6.
        canvas.draw_circle(pos,radius+1,INK,true,-1,true)
        canvas.draw_circle(pos,radius-1.,GOLD if active else (BLUE if i>next else DIM),false,2.6,true)
        if active:canvas.draw_circle(pos,3.,GOLD,true,-1,true)

func _track(marker:Vector2,canvas:Control=self):
    var points:=PackedVector2Array()
    for v:Vector2 in game.nav.full_trace:points.append(_point(v))
    points.append(marker)
    if points.size()>1:
        canvas.draw_polyline(points,Color("1417239a"),4.,true)
        canvas.draw_polyline(points,Color("ffe0a6de"),1.8,true)

func _plan(marker:Vector2,canvas:Control=self):
    var prev:=marker
    var nodes:=PackedVector2Array()
    var cursor:int=game.nav.cursor
    for i in game.nav_points.size():
        var m:=_point(_spot if _moving and i==_selected else game.nav_points[i])
        if i==cursor:prev=marker
        if i>=cursor:
            canvas.draw_line(prev,m,INK,4.,true)
            canvas.draw_line(prev,m,BLUE,2.,true)
        nodes.append(m)
        prev=m
    for i in nodes.size():
        var pt:=nodes[i]
        var col:=GOLD if i==cursor else (BLUE if i>cursor else DIM)
        canvas.draw_circle(pt,12.,INK,true,-1,true)
        canvas.draw_circle(pt,11.,col,false,1.8,true)
        if _selected==i:canvas.draw_circle(pt,16.,BLUE,false,2.,true)
        _text(pt.x,pt.y+5,str(i+1),15,col,true,.5,canvas)

func _layer(key:String)->bool:
    return game.get("nav")==null or game.nav.prefs.get(key,true)

func _terrain(position2:Vector2,heading:float,canvas:Control=self):
    var px:=_atlas.get_size()/Regions.WIDTH
    var src:=Rect2((_world_at(MAP.position)+Vector2.ONE*Regions.HALF)*px,_atlas.get_size()/_zoom)
    canvas.draw_texture_rect_region(_atlas,MAP,src)
    canvas.draw_rect(MAP,Color(.02,.07,.10,.10))
    for j in 7:
        var cross:=_point(Vector2.ONE*(j-3)*SECTOR)
        canvas.draw_line(Vector2(cross.x,MAP.position.y),Vector2(cross.x,MAP.end.y),Color(1,1,1,.29),1.25)
        canvas.draw_line(Vector2(MAP.position.x,cross.y),Vector2(MAP.end.x,cross.y),Color(1,1,1,.29),1.25)
    canvas.draw_rect(MAP,Color("cbe4ed98"),false,1.4)
    for corner in [MAP.position,MAP.end,Vector2(MAP.end.x,MAP.position.y),Vector2(MAP.position.x,MAP.end.y)]:
        var inside:Vector2=(MAP.get_center()-corner).sign()
        canvas.draw_line(corner,corner+Vector2(inside.x*17.,0),GOLD,3.)
        canvas.draw_line(corner,corner+Vector2(0,inside.y*17.),GOLD,3.)
    var marker:=_point(position2)
    var focus:=_point(_spot)
    if _layer("track"):_track(marker,canvas)
    if _layer("buildings") and is_instance_valid(game.get("region_world")):
        for center in game.region_world.roofs():
            canvas.draw_rect(Rect2(_point(center)-Vector2.ONE*1.6*_zoom,Vector2.ONE*3.2*_zoom),Color("273c59aa"))
    var arena=game.get("arena")
    if game.get("sector"):arena=game.sector
    if is_instance_valid(arena):
        for i in arena.centers.size():
            var center:Vector3=arena.centers[i]
            var pt:=_point(Vector2(center.x,center.z))
            var left:bool=arena._remaining[i]
            canvas.draw_rect(Rect2(pt-Vector2(12,12),Vector2(24,24)),INK)
            canvas.draw_rect(Rect2(pt-Vector2(12,12),Vector2(24,24)),GOLD if left else DIM,false,2.)
            _text(pt.x,pt.y+6,str(i+1) if left else "×",17,GOLD if left else DIM,true,.5,canvas)
            var key:String=arena.TITLES[i]
            if game.get("sector"):
                if i==arena.selected and arena.ground_mode:
                    canvas.draw_arc(pt,18.,0.,TAU,32,WHITE,2.,true)
                    if pt.distance_to(marker)>40.:canvas.draw_dashed_line(marker,pt,GOLD,1.8,7.)
                continue
            _text(pt.x+1,pt.y-15,key,14,INK,true,.5,canvas)
            _text(pt.x,pt.y-16,key,14,GOLD if left else DIM,true,.5,canvas)
    if focus.distance_to(marker)>16. and (not _editing or _selected!=game.nav.cursor):
        canvas.draw_dashed_line(marker,focus,Color(.02,.07,.11,.73),4.,8.,true,true)
        canvas.draw_dashed_line(marker,focus,BLUE,2.,8.,true,true)
    _runway(_point(Vector2.ZERO),3000./SCALE*_zoom,canvas)
    for point:Vector2 in _locations:
        if _strips.has(point):
            _runway(_point(point),3000./SCALE*_zoom,canvas)
        elif _layer("sights"):
            canvas.draw_circle(_point(point),5.,INK,true,-1,true)
            canvas.draw_circle(_point(point),3.,WHITE,true,-1,true)
    if game.get("sortie") and game.sortie.live and game.sortie.live.rescue:
        var pair=game.sortie.live.rescue
        var leader:=_point(Vector2(pair.mate.position.x,pair.mate.position.z))
        if pair.destination>=0:
            var approach:=_point(Vector2(pair.gate.x,pair.gate.z))
            var site:=_point(Vector2(pair.location.x,pair.location.z))
            if pair.stage==pair.Stage.ESCORT:
                canvas.draw_dashed_line(marker,approach,GOLD,1.8,7.)
                canvas.draw_circle(approach,7.,GOLD,false,1.7,true)
            canvas.draw_line(approach,site,GOLD,1.9,true)
            canvas.draw_circle(site,15.,GOLD,false,2.,true)
        canvas.draw_circle(leader,5.,pair.TRACK,true,-1,true)
        _text(leader.x+1,leader.y-17,"Борт 27",16,INK,true,.5,canvas)
        _text(leader.x,leader.y-18,"Борт 27",16,pair.TRACK,true,.5,canvas)
    if is_instance_valid(game.get("director")) and game.director.tracked:
        var task:=_point(Vector2(game.director.target.x,game.director.target.z))
        if game.nav_points.is_empty() and not _editing and task.distance_to(marker)>24.:
            canvas.draw_dashed_line(marker,task,GOLD,2.,9.,true,true)
        canvas.draw_circle(task,13.,INK,false,4.,true)
        canvas.draw_circle(task,13.,GOLD,false,2.,true)
    if is_instance_valid(game.trial):_route(canvas)
    if _layer("vehicles") and is_instance_valid(game.get("region_world")):
        for pos in game.region_world.map_traffic():
            var dot:=_point(pos)
            canvas.draw_rect(Rect2(dot-Vector2.ONE*4.,Vector2.ONE*8.),INK)
            canvas.draw_rect(Rect2(dot-Vector2.ONE*2.7,Vector2.ONE*5.4),BLUE)
    if _layer("vehicles") and is_instance_valid(game.traffic):
        for plane in game.traffic.bots:
            if not plane.visible or plane.get_meta("round_hp",3)<=0:continue
            var loc:Vector3=plane.position
            if game.get("sortie") and game.sortie.live:
                var sensors=game.sortie.live.sensors
                var fix=sensors.read(plane)
                if sensors.sampled or game.sortie.active.realism>0:
                    if not fix:continue
                    loc=fix.at
                    if fix.stale:
                        canvas.draw_arc(_point(Vector2(loc.x,loc.z)),5.,0.,TAU,12,DIM,1.5)
                        continue
            _bot(_point(Vector2(loc.x,loc.z)),canvas)
    if not is_instance_valid(game.trial):_plan(marker,canvas)
    if not _home and not _at_gate() and _selected<0:
        canvas.draw_circle(focus,9.,INK,true,-1,true)
        canvas.draw_circle(focus,6.,BLUE,false,2.6,true)
    canvas.draw_circle(marker,19.,Color(.025,.055,.09,.63),true,-1,true)
    canvas.draw_circle(marker,19.,GOLD,false,1.6,true)
    _pilot(marker,heading,canvas)

func _height(p:Vector2)->float:
    return maxf(-12.,game.ground_map.ground_height(p.x,p.y))

func _at_gate()->bool:
    if not is_instance_valid(game.trial):return false
    var pos:Vector3=game.trial.target
    return _spot.distance_squared_to(Vector2(pos.x,pos.z))<1.

func _profile(start:Vector2):
    # Side elevation on the selected segment, shown at a fixed vertical scale.
    var distance:=start.distance_to(_spot)
    var label:="ВПП  36 / 18" if _home else "ТОЧКА  "+_sector(_spot)
    if _locations.has(_spot):label=String(_locations[_spot]).to_upper()
    if _at_gate():label="ВОРОТА  %02d"%(game.trial.passed+1)
    _text(688,348,label,15 if label.length()>13 else 18,BLUE,true)
    if distance>2.:
        var bearing:=roundi(fposmod(rad_to_deg((_spot-start).angle())+90.,360.))%360
        _text(894,348,"Курс %03d°"%bearing,18,DIM,false,.5)
    _text(1092,348,("%.1f км"%(distance/1000.)).replace(".",","),25,WHITE,true,1.)
    var land:=PackedVector2Array()
    var peak:=-INF
    var crests:=PackedVector2Array()
    var mapped:=is_instance_valid(game.get("region_world"))
    for i in 102:
        var p:=start.lerp(_spot,float(i)/101.)
        var ground:=_height(p)
        if mapped:
            var roof:float=game.region_world.roof_height(p)
            if roof>ground+18.:
                crests.append(Vector2(688.+4.*i,459.-clampf(roof/4000.,0.,1.)*83.))
                peak=maxf(peak,roof)
        peak=maxf(peak,ground)
        land.append(Vector2(688.+4.*i,459.-clampf(ground/4000.,0.,1.)*83.))
    var plot:=Rect2(688,373,404,93)
    draw_rect(plot,Color("0a141e"))
    for j in 3:
        var level:=459.-j*41.5
        draw_dashed_line(Vector2(688,level),Vector2(1092,level),EDGE,1.,5.)
    var shape:=land.duplicate()
    shape.append(plot.end)
    shape.append(Vector2(688,466))
    draw_colored_polygon(shape,Color("264354"))
    draw_polyline(land,BLUE,2.,true)
    for crest in crests:
        draw_line(crest,land[roundi((crest.x-688.)*.25)],GOLD,3.,true)
    draw_circle(land[0],4.,GOLD,true,-1,true)
    draw_circle(land[-1],4.,BLUE,true,-1,true)
    if not _note.is_empty():_text(688,495,_note,16,GOLD)
    elif _editing and _selected>=0:
        var detail:String=game.nav.notes[_selected] if _selected<game.nav.notes.size() else ""
        _text(688,495,"№%d · %s"%[_selected+1,game.nav.eta(game,game.nav.leg(game,_selected))],17,GOLD)
        _text(1092,495,detail.left(22) if not detail.is_empty() else "Пик   %d м"%roundi(peak),16,WHITE,false,1.)
    else:
        _text(688,495,"В точке   %d м"%roundi(_height(_spot)),18,DIM)
        _text(1092,495,"Пик   %d м"%roundi(peak),18,GOLD if game.player.position.y<peak else WHITE,false,1.)
    if is_instance_valid(game.trial):
        _text(688,546,"Коснись карты, чтобы изучить рельеф",19,DIM)
    else:
        if _editing:_nav_button("undo","ОТМЕНИТЬ")
        else:_text(688,550,"Выбери точку",17,DIM)
        _nav_button("editor","К ОБЗОРУ" if _editing else "МАРШРУТ  ›",true)

func _nav_button(key:String,label:String,hot:=false):
    var r:Rect2=NAV_KEYS[key]
    var edge:=GOLD if hot else EDGE
    _panel(r,Color("584637") if _pressed==key else Color("1f2c3c"),edge)
    _text(r.get_center().x,r.get_center().y+6,label,17,GOLD if hot else WHITE,true,.5)

func _site_button(i:int)->Rect2:
    return Rect2(688.,158.+83.*i,404.,75.)

func _sites():
    var s=game.sector
    _text(688.,130.,"НАЗЕМНЫЕ ЦЕЛИ",18,BLUE,true)
    _text(1092.,130.,"%d / 4"%s.cleared,18,GOLD,true,1.)
    for i in 4:
        var r:=_site_button(i)
        var hot:bool=s.selected==i and s.ground_mode
        var live:bool=s.hp[i]>0
        var state:Color=GOLD if hot else WHITE if live else DIM
        _panel(r,Color("412f25") if hot or _pressed=="site_"+str(i) else Color("1b2939"),GOLD if hot else EDGE)
        var t:float=r.position.y
        _text(709,t+30.,str(i+1)+"    "+s.title(i),21,state,true)
        var d:float=game.player.position.distance_to(s.centers[i])
        _text(1074,t+30.,"%.1f км"%(d*.001),19,state,false,1.)
        var line:="Разрушена"
        if live:line="ПВО активна" if s._health[i*4+2] else "ПВО подавлена"
        _text(748,t+56.,line,17,DIM)
        for k in 4:draw_rect(Rect2(984.+23.*k,t+46.,19.,5.),GOLD if s.hp[i]>k else EDGE)
    _text(688.,550.,"Выбери цель",17,DIM)
    _nav_button("editor","МАРШРУТ  ›",true)

func _planner():
    var remaining:float=game.nav.remaining(game)
    _text(688,121,"МАРШРУТ    %d / 8"%game.nav_points.size(),20,BLUE,true)
    _nav_button("clear","ДА, СТЕРЕТЬ" if _confirm else "ОЧИСТИТЬ",_confirm)
    _text(688,161,("Осталось   %.1f км"%(remaining*.001)).replace(".",","),19)
    _text(1092,161,"Время   ≈ "+game.nav.eta(game,remaining),19,DIM,false,1.)
    _nav_button("point","УДАЛИТЬ №%d"%(_selected+1) if _selected>=0 else ("ВСТАВИТЬ" if _insert_idx()>0 else "+ ТОЧКА"),true)
    _nav_button("home","+ ВПП")
    _nav_button("reverse","РАЗВЕРНУТЬ")
    _nav_button("next","ПРОПУСТИТЬ" if game.nav.active(game) else "С НАЧАЛА")

func _draw():
    if not is_instance_valid(game.player):return
    var p:=Vector2(game.player.position.x,game.player.position.z)
    var heading:float=game.player.heading
    draw_rect(Rect2(Vector2.ZERO,size),Color(.01,.025,.05,.80))
    draw_set_transform(_origin,0,Vector2.ONE*_factor)
    _panel(Rect2(Vector2.ZERO,BOARD),Color("111b28"),Color("687a8e"),22.)
    _sheet.queue_redraw()
    for j in 6:
        var cell:=_point(Vector2.ONE*(j-2.5)*SECTOR)
        if cell.x>=MAP.position.x and cell.x<=MAP.end.x:_text(cell.x,29.,"ABCDEF"[j],19,DIM,false,.5)
        if cell.y>=MAP.position.y and cell.y<=MAP.end.y:_text(25.,cell.y+7.,str(j+1),19,DIM,false,.5)
    var title:="КАРТА ПОЛЁТА    /    60 × 60 КМ" if _zoom<=1. else "МАСШТАБ   ×%.1f    /    %.1f КМ"%[_zoom,60./_zoom]
    _text(688,44,title,18,GOLD,true)
    _text(346.,659.,"Два пальца — масштаб и сдвиг" if _zoom<=1. else "Двойное касание — вся карта",15,DIM,false,.5)
    _text(687,86,_region_title,40,WHITE,true)
    _panel(CLOSE,Color("584637") if _pressed=="close" else Color("1f2c3c"),EDGE)
    var mid:=CLOSE.get_center()
    for sign_x in [-1,1]:
        var v:=Vector2(sign_x*11.,11.)
        draw_line(mid-v,mid+v,WHITE,2.9,true)
    if _editing:_planner()
    elif game.get("sector") and _home:_sites()
    else:
        for y in [110.,307.,515.]:
            draw_line(Vector2(688,y),Vector2(1092,y),EDGE,1.)
        _text(688,147,"Север ↑",21)
        _text(1092,147,"Клетка   10 × 10 км",20,DIM,false,1.)
        _pilot(Vector2(704,188),.35)
        _text(732,195,"Вы   /   "+_sector(p),22,GOLD)
        _text(1092,195,"Курс   %03d°"%(posmod(roundi(rad_to_deg(heading)),360)),21,GOLD,false,1.)
        _runway(Vector2(704,232),24.)
        _text(732,239,"Взлётная полоса",21)
        if is_instance_valid(game.trial):
            draw_circle(Vector2(704,273),8.,GOLD,false,2.6,true)
            _text(732,280,"Пройдено ворот",21)
            _text(1092,280,"%d / %d"%[game.trial.passed,game.trial.total],21,GOLD,false,1.)
        else:
            _bot(Vector2(704,273))
            _text(732,280,"Другие пилоты",21)
            _text(1092,280,str(game.traffic.bots.size() if is_instance_valid(game.traffic) else 0),21,WHITE,false,1.)
    if _editing or not game.get("sector") or not _home:_profile(p)
    _panel(RESUME,Color("674833") if _pressed=="resume" else Color("392f29"),GOLD)
    _text(RESUME.get_center().x,615,"ПРОДОЛЖИТЬ ПОЛЁТ",23,GOLD,true,.5)
    draw_set_transform(Vector2.ZERO)
