extends Node3D
## Alpine time trial. All waypoints and player positions are in valley metres.
## A gate is a disk, crossed in either direction. A miss can be retried in place.
signal cleared(index: int)

const RADIUS := 235.0
const LEAD := Vector3(4150,1930,-9200)
const ROUTE := [
    Vector3(4100,1930,-7700), Vector3(3530,1580,-5950),
    Vector3(2400,1290,-4250), Vector3(700,980,-3100),
    Vector3(-950,665,-2320), Vector3(-2020,440,-1030),
    Vector3(-2230,385,780), Vector3(-1640,515,2530),
    Vector3(-1480,710,4330), Vector3(-1960,710,6160),
    Vector3(-2010,630,7950), Vector3(-1450,555,9920)
]
# Starts are unscored. Each precision and training circuit has its own
# line, not merely a different time limit on the standard route.
const COURSES := ["Горный слалом","Школа пилота","Озёрный спринт","Северный гребень","Обратный слалом","Игла"]
const DETAILS := ["12 ворот · 20,8 км","6 ворот · 9,1 км","8 ворот · 6,5 км","13 ворот · 23,8 км","12 ворот · 20,8 км","11 ворот · 14,7 км"]
const SCHOOL := [
    Vector3(9500,1250,12100),Vector3(9500,1250,10300),
    Vector3(9500,1250,8500),Vector3(9800,1230,6700),
    Vector3(10200,1200,4900),Vector3(10300,1200,3100)
]
const SPRINT := [
    Vector3(-1850,350,-3430),Vector3(-2010,295,-2530),
    Vector3(-2170,270,-1630),Vector3(-2260,265,-730),
    Vector3(-2120,260,170),Vector3(-1830,260,1070),
    Vector3(-1500,270,1970),Vector3(-1100,300,2870)
]
const CREST := [
    Vector3(-11700,3940,-9400),Vector3(-9800,3980,-9620),
    Vector3(-7900,4030,-10320),Vector3(-6000,4110,-10950),
    Vector3(-4100,4110,-11020),Vector3(-2200,3950,-10400),
    Vector3(-300,3690,-9790),Vector3(1600,3500,-9520),
    Vector3(3500,3500,-10000),Vector3(5400,3650,-10800),
    Vector3(7300,3700,-11000),Vector3(9200,3650,-10500),
    Vector3(11100,3440,-9730)
]
const NEEDLE := [
    Vector3(11850,2990,-7200),Vector3(11300,2800,-5800),
    Vector3(10900,2640,-4400),Vector3(10800,2500,-3000),
    Vector3(10400,2310,-1600),Vector3(10100,2050,-200),
    Vector3(10000,1800,1200),Vector3(10300,1550,2600),
    Vector3(10400,1310,4000),Vector3(10000,1060,5400),
    Vector3(9300,880,6800)
]
const LEADS := [LEAD,Vector3(9500,1250,13600),Vector3(-1730,350,-4250),Vector3(-13200,3940,-9220),Vector3(-1040,555,11360),Vector3(12400,2990,-8600)]
const RADII := [RADIUS,340.,125.,220.,RADIUS,105.]
# Gold targets in seconds, calibrated by flying every handling
# profile at half and full power. One row per circuit, columns match NAMES.
const GOLD_SECONDS := [
    [75.,76.,360.], [35.,36.,160.], [26.,27.,115.],
    [84.,85.,415.], [75.,77.,400.], [52.,53.,240.]
]
const GATE_SHADER := preload("res://flight/trial.gdshader")

var start_pos := LEAD
var bearing := 0.0
var passed := 0
var total := ROUTE.size()
var elapsed := 0.0
var done := false
var target := Vector3.ZERO
var centers := PackedVector3Array()
var normals := PackedVector3Array()
var _prev := Vector3.ZERO
var _gates: Array[MeshInstance3D] = []

var course_id := 0
var radius := RADIUS
var splits:Array = []
var precise := 0
var misses := 0
var _gold := 0.
var _pace:Array = []
var _line:MeshInstance3D
var _sector := 0
var _missed := false
var _guide := ""
var _show_for := 0.

func setup(terrain: Node, course:int=0) -> void:
    course_id = course if course>=0 and course<COURSES.size() else 0
    var path:Array = [ROUTE,SCHOOL,SPRINT,CREST,ROUTE,NEEDLE][course_id]
    var lead:Vector3 = LEADS[course_id]
    total = path.size()
    radius = RADII[course_id]
    passed = 0
    elapsed = 0.0
    done = false
    precise = 0
    misses = 0
    _sector = 0
    _missed = false
    _guide = ""
    _show_for = 0.
    _pace = []
    splits = []
    if _line: _line.hide()
    centers.clear()
    normals.clear()
    for i in total:
        var p:Vector3 = path[total-1-i if course_id==4 else i]
        var floor_y := maxf(-12.0, terrain.ground_height(p.x,p.z))
        centers.append(Vector3(p.x,maxf(p.y,floor_y+radius+125.0),p.z))
    start_pos = Vector3(lead.x,centers[0].y,lead.z)
    _prev = start_pos
    var axis := centers[0]-start_pos
    bearing = atan2(axis.x,-axis.z)
    for i in total:
        var before := start_pos if i==0 else centers[i-1]
        var after := centers[i] if i==total-1 else centers[i+1]
        var tangent := after-before
        tangent.y=0.0
        normals.append(tangent.normalized())
    set_pace(0,0.,[])
    if _gates.is_empty():
        var ring := _build_ring()
        # Two meshes share one GPU surface. Passes only update transforms.
        for n in 2:
            var marker := MeshInstance3D.new()
            marker.name = "Current" if n==0 else "Preview"
            # Slots jump between fixed gates. Never interpolate a marker across the sky.
            marker.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
            marker.mesh = ring
            marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            var mat := ShaderMaterial.new()
            mat.shader = GATE_SHADER
            mat.set_shader_parameter("tint", Color("ffac38") if n==0 else Color("69d2ee"))
            marker.material_override = mat
            add_child(marker)
            _gates.append(marker)
    _refresh()

func _refresh() -> void:
    done = passed>=total
    if not done: target=centers[passed]
    for n in 2:
        var index := passed+n
        var gate := _gates[n]
        gate.visible = index<total
        if gate.visible:
            gate.transform = Transform3D(Basis.looking_at(normals[index],Vector3.UP).scaled(Vector3.ONE*radius/RADIUS),centers[index])
            gate.material_override.set_shader_parameter("finish",index==total-1)

func tick(dt:float,player:Node3D) -> void:
    if done or dt<=0.: return
    var previous := _prev
    _prev = player.position
    _show_for = maxf(0.,_show_for-dt)
    if passed>0:
        elapsed += dt
        if _line and not _pace.is_empty(): _update_pace(_prev)
    var axis := normals[passed]
    var before := (previous-target).dot(axis)
    var after := (_prev-target).dot(axis)
    if not ((before<0. and after>=0.) or (before>0. and after<=0.)): return
    var alpha := before/(before-after)
    var hit := previous.lerp(_prev,alpha)
    var offset := hit.distance_to(target)
    if offset>radius:
        if not _missed:
            misses+=1
            _missed=true
        _guide="Пропуск • вернись к воротам"
        _show_for=3.
        return
    _missed=false
    # Interpolate time at both planes. The result is independent of render FPS.
    if passed==0: elapsed = dt*(1.-alpha)
    passed += 1
    var when := maxf(0.,elapsed-dt*(1.-alpha))
    splits.append(when)
    if passed==total:
        elapsed=when
        if _line: _line.hide()
    var centre:=offset<=radius*.30
    if centre: precise+=1
    _guide="В центр" if centre else "Ворота %d"%passed
    if passed>1:
        if _pace.is_empty():
            _guide+="   •   %.2f с"%(when-float(splits[passed-2]))
        else:
            _guide+="   •   %+.2f с к рекорду"%(when-float(_pace[passed-1]))
    _show_for=2.2
    _refresh()
    cleared.emit(passed)

func guidance() -> String:
    if done: return ""
    if _show_for>0.: return _guide
    if passed==0:
        return "Бирюзовый след • твой рекорд" if not _pace.is_empty() else "Золото • до %.1f с"%_gold
    return ""

func medal() -> String:
    if not done: return "Сход"
    if elapsed<=_gold: return "Золото"
    if elapsed<=_gold*1.25: return "Серебро"
    return "Бронза"

func summary() -> String:
    return "%s   •   в центр %d/%d   •   пропусков %d"%[medal(),precise,total,misses]

# Reference uses gate times only. It glides along the centre line rather
# than claiming to reproduce the pilot's exact movements between gates.
func set_pace(kind:int,best_time:float,previous_splits:Array) -> void:
    _gold=GOLD_SECONDS[course_id][clampi(kind,0,2)]
    _pace=[]
    _sector=0
    if _line: _line.hide()
    if not is_finite(best_time) or best_time<=0. or previous_splits.size()!=total: return
    var last:=-1.
    for stamp in previous_splits:
        if not (stamp is float or stamp is int) or not is_finite(float(stamp)) or stamp<=last: return
        last=float(stamp)
    if absf(last-best_time)>.01 or previous_splits[0]!=0.: return
    _pace=previous_splits.duplicate()
    if not _line: _build_pace()

func _build_pace() -> void:
    # A single bright, unlit chevron with a split tail. Always hidden near
    # the player, so a close race never obscures the aircraft or camera.
    _line=MeshInstance3D.new()
    _line.name="PersonalBest"
    _line.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _line.hide()
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for side in [-1,1]:
        var wing:=Vector3(11.*side,0.,6.)
        var tail:=Vector3(3.*side,0.,2.)
        var tip:=Vector3(0.,1.,-12.)
        st.add_vertex(tip)
        st.add_vertex(wing)
        st.add_vertex(tail)
        st.add_vertex(tail)
        st.add_vertex(wing)
        st.add_vertex(Vector3(4.*side,2.,34.))
        st.add_vertex(tip)
        st.add_vertex(tail)
        st.add_vertex(Vector3(0.,-4.,4.))
    _line.mesh=st.commit()
    var mat:=StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    mat.albedo_color=Color("4cffcb")
    _line.material_override=mat
    add_child(_line)

func _update_pace(at:Vector3) -> void:
    while _sector+1<total and elapsed>=_pace[_sector+1]: _sector+=1
    if _sector+1>=total:
        _line.hide()
        return
    var a:=centers[_sector]
    var b:=centers[_sector+1]
    var alpha:=inverse_lerp(_pace[_sector],_pace[_sector+1],elapsed)
    var pos:=a.lerp(b,alpha)
    _line.transform=Transform3D(Basis.looking_at(b-a,Vector3.UP),pos)
    var show_pace:=at.distance_squared_to(pos)>105.*105.
    if show_pace and not _line.visible: _line.reset_physics_interpolation()
    _line.visible=show_pace

# The chamfered rim, calibration marks and chevrons form a single draw call.
# UV.x is unwrapped azimuth. UV.y selects a material band in the shader.
func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,u:float,v:float,band:float) -> void:
    st.set_uv(Vector2(u,band))
    st.add_vertex(a)
    st.set_uv(Vector2(v,band))
    st.add_vertex(b)
    st.add_vertex(c)
    st.set_uv(Vector2(u,band))
    st.add_vertex(a)
    st.set_uv(Vector2(v,band))
    st.add_vertex(c)
    st.set_uv(Vector2(u,band))
    st.add_vertex(d)

func _build_ring() -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var r := RADIUS
    # Eight separate sectors. A blue-steel edge retains contrast against snow.
    for segment in 8:
        for i in 28:
            var u := (float(segment)+.015+float(i)*.97/28.)*.125
            var v := (float(segment)+.015+float(i+1)*.97/28.)*.125
            var a := Vector3(cos(u*TAU),sin(u*TAU),0)
            var b := Vector3(cos(v*TAU),sin(v*TAU),0)
            for sign_z in [-1.,1.]:
                var z := Vector3(0,0,sign_z*3.)
                _quad(st,a*r,b*r,b*(r+3.)+z,a*(r+3.)+z,u,v,1.)
                _quad(st,a*(r+3.)+z,b*(r+3.)+z,b*(r+13.)+z,a*(r+13.)+z,u,v,2.)
                _quad(st,a*(r+13.)+z,b*(r+13.)+z,b*(r+16.),a*(r+16.),u,v,0.)
            if i==0 or i==27:
                var edge:=a if i==0 else b
                var dz:=Vector3(0,0,3.)
                _quad(st,edge*r,edge*(r+3.)+dz,edge*(r+13.)+dz,edge*(r+16.),u,v,0.)
                _quad(st,edge*r,edge*(r+3.)-dz,edge*(r+13.)-dz,edge*(r+16.),u,v,0.)
    for i in 48:
        var angle:=float(i)*TAU/48.
        var out:=Vector3(cos(angle),sin(angle),0)
        var sid:=Vector3(-out.y,out.x,0)
        if i%12==0:
            # Paired chevrons point into the aperture without obscuring it.
            for layer in 2:
                var tip:=out*(r+21.+21.*layer)
                for side in [-1.,1.]:
                    var wing:Vector3=tip+out*14.+sid*side*20.
                    _quad(st,tip,wing,wing+out*9.,tip+out*9.,0.,0.,2. if layer==0 else 1.)
        else:
            var high:=i%3==0
            var span:=sid*(3.0 if high else 1.65)
            var inner:=out*(r+21.)
            var outer:=inner+out*(13. if high else 6.)
            _quad(st,inner-span,inner+span,outer+span,outer-span,0.,0.,1. if high else 2.)
    st.index()
    return st.commit()
