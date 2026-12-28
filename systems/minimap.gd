extends RefCounted
## North-up or course-up moving map. The layer reuses the region's 2D chart; no second
## Camera3D, offscreen render, depth readback or per-frame relief sampling.
const Registry=preload("res://maps/registry.gd")
const ALPINE=preload("res://flight/chart.res")
const PERIOD_US:=83333
var _panel:Inset
var _next:=0
var _owner:=0
var _hold_start:=-1
var _scope:=Rect2()

func touch(g,down:bool,canceled:bool):
    if down:
        _hold_start=Time.get_ticks_msec()
        if is_instance_valid(_panel):_scope=_panel.scope
        return
    if _hold_start<0:return
    var duration:=Time.get_ticks_msec()-_hold_start
    _hold_start=-1
    if canceled:return
    if duration<440 or not _scope.has_area():g.action("mini")
    else:open(g)

func open(g):
    g.action("chart")
    if is_instance_valid(g.screen) and g.screen.has_method("_zoom_at"):
        g.screen._zoom_at(_scope.get_center(),g.screen.MAP.get_center(),Registry.WIDTH/_scope.size.x)

func paint(hud:Control,rect:Rect2):
    if not is_instance_valid(hud):return
    var g=hud.game
    if not g or g.map_scale<1 or not rect.has_area():
        if is_instance_valid(_panel):_panel.hide()
        return
    if not is_instance_valid(_panel) or _owner!=hud.get_instance_id():
        if is_instance_valid(_panel):_panel.queue_free()
        _owner=hud.get_instance_id()
        _panel=Inset.new()
        _panel.name="NavigationInset"
        _panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _panel.clip_contents=true
        _panel.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
        hud.add_child(_panel)
        hud.draw.connect(_panel.hud_painted,CONNECT_DEFERRED)
        # The first draw signal was already emitted before this connection.
        _panel.hud_painted.call_deferred()
        _next=0
    var now:=Time.get_ticks_usec()
    _panel.requested=true
    if now<_next and _panel.visible and _panel.zoom==g.map_scale and _panel.get_rect()==rect and _panel.area_id==g.region:return
    _next=now+PERIOD_US
    _panel.position=rect.position
    _panel.size=rect.size
    _panel.show()
    _panel.update_map(g)

class Inset:
    extends Control
    const FONT=preload("res://fonts/NotoSansDisplay.ttf")
    const GOLD:=Color("ffcc83")
    const BLUE:=Color("80e9fc")
    const WHITE:=Color("e9f4f6")
    const INK:=Color("0c1722")
    const GRID:=Color("cbe4ed36")
    const EXTENT:=Registry.WIDTH
    const SIZES:=[EXTENT,6000.,15000.,EXTENT]
    var extent:=float(EXTENT)
    var requested:=false
    var area_id:=-1
    var zoom:=0
    var pilot:=Vector2.ZERO
    var heading:=0.
    var scope:=Rect2()
    var chart:Texture2D
    var strips:=PackedVector2Array()
    var route:=PackedVector2Array()
    var nearby:=PackedVector2Array()
    var redraws:=0
    var turn:=false
    var preview:=Vector2.INF
    var sites:=PackedVector2Array()
    var marks:=PackedVector2Array()
    var roofs:=PackedVector2Array()
    var ground_traffic:=PackedVector2Array()
    var path:=PackedVector2Array()

    # Deferred until after the parent HUD's _draw, including frames in
    # which the HUD exits early for pause, photomode or a hidden control.
    func hud_painted():
        if is_inside_tree() and get_parent().game.paused:hide()
        if not requested:hide()
        requested=false

    static func flat(p:Vector3)->Vector2:
        return Vector2(p.x,p.z)

    func update_map(g):
        if not is_instance_valid(g.player):
            hide()
            return
        if area_id!=g.region:
            area_id=g.region
            chart=Registry.card(area_id)
            if chart==null:chart=ALPINE
            if g.get("sortie") and g.sortie.field:
                extent=g.sortie.field.HALF*2.
                chart=g.sortie.field.chart_texture()
            strips=PackedVector2Array([Vector2.ZERO])
            for point in (g.region_world.strips if is_instance_valid(g.region_world) else Registry.EXTRA):
                strips.append(point)
        zoom=clampi(g.map_scale,1,3)
        pilot=flat(g.player.position)
        heading=g.player.heading
        var span:Vector2=Vector2.ONE*(extent if zoom==3 else float(SIZES[zoom]))
        # Shift the camera centre at the perimeter instead of reading past
        # the chart and mirroring points from the other side of the region.
        var lo:=Vector2.ONE*(-extent*.5)
        scope=Rect2((pilot-span*.5).clamp(lo,-lo-span),span)
        route.clear()
        if is_instance_valid(g.director):
            if g.director.tracked:route.append(flat(g.director.target))
        elif is_instance_valid(g.trial):
            for i in range(g.trial.passed,g.trial.centers.size()):
                route.append(flat(g.trial.centers[i]))
        elif g.nav!=null:
            for i in range(g.nav.cursor,g.nav_points.size()):route.append(g.nav_points[i])
        turn=false
        var draw_planes:=true
        path.clear()
        if g.nav is Object and g.nav.get("prefs") is Dictionary:
            turn=g.nav.prefs.get("rotate",false)
            draw_planes=g.nav.prefs.get("vehicles",true)
            if g.nav.prefs.get("track",true):
                for pt in g.nav.trace:path.append(at(pt))
        sites.clear()
        marks.clear()
        preview=Vector2.INF
        var arena=g.get("arena")
        if is_instance_valid(arena):
            if arena.get("homeward")!=null:
                route.clear()
                if arena.homeward:route.append(Vector2.ZERO)
                elif arena.nearest>=0:route.append(flat(arena.centers[arena.nearest]))
            if arena.get("preview_point") is Vector3 and arena.preview_point.is_finite():preview=flat(arena.preview_point)
            for i in arena.centers.size():
                if arena._remaining[i]:sites.append(flat(arena.centers[i]))
        roofs.clear()
        ground_traffic.clear()
        if is_instance_valid(g.region_world) and g.nav is Object and g.nav.get("prefs") is Dictionary:
            if draw_planes:ground_traffic=g.region_world.map_traffic()
            if g.nav.prefs.get("buildings",true):
                for pt in g.region_world.roofs():
                    if scope.has_point(pt):roofs.append(at(pt))
        if is_instance_valid(g.region_world) and g.nav is Object and g.nav.prefs.get("sights",true):
            for point in g.region_world.features.values():
                if not strips.has(flat(point)):marks.append(flat(point))
        nearby.clear()
        if draw_planes and is_instance_valid(g.traffic):
            for plane in g.traffic.bots:
                if not is_instance_valid(plane) or not plane.visible or plane.get_meta("round_hp",3)<=0:continue
                var p:=flat(plane.position)
                if scope.has_point(p):nearby.append(p)
        queue_redraw()

    func at(p:Vector2)->Vector2:
        return (p-scope.position)/scope.size*size

    func _runway(p:Vector2):
        var a:=at(p)
        var r:=maxf(5.,1500.*size.y/scope.size.y)
        if a.x< -4. or a.x>size.x+4. or a.y< -r or a.y>size.y+r:return
        var span:=Vector2(0.,r)
        draw_line(a-span,a+span,INK,5.)
        draw_line(a-span,a+span,WHITE,2.)
        for point in [a-span,a+span]:
            draw_line(point-Vector2(2.6,0),point+Vector2(2.6,0),WHITE,1.5)

    func _label(s:String,xy:Vector2,color:Color):
        var width:=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
        var p:=Vector2(xy.x-width*.5,xy.y+4.).round()
        draw_rect(Rect2(p-Vector2(3,12),Vector2(width+6.,15.)),Color("0d1722d9"))
        draw_string(FONT,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)

    func _pointer(p:Vector2,dir:Vector2,c:Color,r:float):
        var arm:=dir.orthogonal()*.76
        var v:=PackedVector2Array([p+dir*r*1.22,p+(arm-dir*.86)*r,p-dir*.49*r,p-(arm+dir*.86)*r])
        draw_colored_polygon(v,c)
        v.append(v[0])
        draw_polyline(v,INK,1.4,true)

    func _plan(p:Vector2):
        if route.is_empty():return
        var prev:=p
        for i in route.size():
            var point:=at(route[i])
            var color:=GOLD if i==0 else BLUE
            draw_line(prev,point,INK,3.,true)
            draw_line(prev,point,color,1.5,true)
            if scope.has_point(route[i]):
                draw_circle(point,5. if i==0 else 3.2,INK)
                draw_circle(point,4. if i==0 else 2.4,color,false,1.6,true)
            elif i==0:
                # Project an out-of-range active point along its true bearing.
                var d:=(point-p).normalized()
                var boundary:=Rect2(Vector2.ZERO,size).grow(-8.)
                var tx:float=((boundary.end.x if d.x>0 else boundary.position.x)-p.x)/d.x if absf(d.x)>.0001 else INF
                var ty:float=((boundary.end.y if d.y>0 else boundary.position.y)-p.y)/d.y if absf(d.y)>.0001 else INF
                _pointer(p+d*minf(tx,ty),d,GOLD,5.)
            prev=point

    func _draw():
        if not chart or not scope.has_area():return
        redraws+=1
        var r:=Rect2(Vector2.ZERO,size)
        var px:=chart.get_size()/extent
        var src:=Rect2((scope.position+Vector2.ONE*(extent*.5))*px,scope.size*px)
        var p:=at(pilot).clamp(Vector2.ONE*10.,size-Vector2.ONE*10.)
        draw_rect(r,INK)
        if turn:
            draw_set_transform(p-p.rotated(-heading),-heading)
            var tile:=Rect2(at(Vector2.ONE*(-extent*.5)),size*extent/scope.size)
            draw_texture_rect(chart,tile,false,Color("d9e3e8"))
        else:draw_texture_rect_region(chart,r,src,Color("d9e3e8"))
        draw_rect(r,Color("0c182442"))
        for j in range(1,6):
            var c:=size*float(j)/6.
            draw_line(Vector2(c.x,0),Vector2(c.x,size.y),GRID)
            draw_line(Vector2(0,c.y),Vector2(size.x,c.y),GRID)
        for pos in roofs:draw_rect(Rect2(pos-Vector2.ONE,Vector2.ONE*2.),Color("233951a8"))
        for pos in ground_traffic:draw_rect(Rect2(at(pos)-Vector2.ONE*2.1,Vector2.ONE*4.2),BLUE)
        if path.size()>1:draw_polyline(path,Color("f7c68ca8"),1.4)
        for pos in marks:
            if scope.has_point(pos):draw_circle(at(pos),1.7,WHITE)
        for strip in strips:_runway(strip)
        for pos in sites:
            var badge:=Rect2(at(pos)-Vector2.ONE*3.5,Vector2.ONE*7)
            draw_rect(badge,INK)
            draw_rect(badge,GOLD,false,1.5)
        for plane in nearby:
            var marker:=at(plane)
            draw_circle(marker,2.4,INK)
            draw_circle(marker,1.6,BLUE)
        _plan(p)
        draw_set_transform(Vector2.ZERO)
        var north:=Vector2(11.,11.)
        if turn:north=(p+Vector2.UP.rotated(-heading)*size.x).clamp(Vector2.ONE*12.,size-Vector2.ONE*12.)
        _label("С",north,WHITE)
        _label("%03d°"%posmod(roundi(rad_to_deg(heading)),360),Vector2(size.x-19.,11.),GOLD)
        _label("%d км"%roundi(scope.size.x*.001),size-Vector2(21.,11.),WHITE)
        draw_rect(r.grow(-.8),Color("bccfddc1"),false,1.4)
        var dir:=Vector2.UP if turn else Vector2.UP.rotated(heading)
        draw_line(p,p+dir*22.,GOLD,1.5,true)
        _pointer(p,dir,GOLD,8.)
        if preview.is_finite() and scope.has_point(preview):
            var spot:=at(preview)
            if turn:spot=p+(spot-p).rotated(-heading)
            draw_circle(spot,3.8,INK)
            draw_circle(spot,2.2,WHITE)
