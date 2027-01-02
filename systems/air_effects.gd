extends Node3D
## Air and ground effects share the same billow textures and lighting model.
## All knots and bursts are allocated once, even in a crowded round.
const Fleet=preload("res://fleet/catalog.gd")
const BURSTS:=4
const BITS:=16
const TRAILS:=5
const STEPS:=14
const Fall=preload("res://flight/airframe_fall.gd")
const Skins=preload("res://systems/skin_marks.gd")
const MAX_CELLS:=BURSTS*18+TRAILS*(STEPS+3)+Skins.MAX_DRAW
var marks=Skins.new()
const NOTICE:=4.5
class Blast:
    var origin:=Vector3.ZERO
    var flow:=Vector3.ZERO
    var age:=10.
    var phase:=0.
class Trail:
    var points:=PackedVector3Array()
    var head:=0
    var used:=0
    var age:=0.
    func _init():points.resize(STEPS)
    func update(at:Vector3,dt:float):
        age+=dt
        if age<.05 and used>0 and at.distance_squared_to(points[posmod(head-1,STEPS)])<20.:return
        age=0.
        points[head]=at
        head=(head+1)%STEPS
        used=mini(used+1,STEPS)

var clouds:=MultiMesh.new()
var debris:=MultiMesh.new()
var _shader:=ShaderMaterial.new()
var _trails:Array[Trail]=[]
var _slots:=PackedInt32Array()
var _distances:=PackedFloat32Array()
var own_fall=Fall.new()
var impacts:=0
var _bursts:Array[Blast]=[]
var _next:=0
var _count:=0
var _bits:=0
var _clock:=0.
var _g
var _reduced:=false
var _lite:=false
var _lines:=PackedStringArray(["","",""])
var _ends:=PackedFloat32Array([0.,0.,0.])
var notice_rect:=Rect2()

func _batch(mesh:MultiMesh,smoke:bool):
    mesh.transform_format=MultiMesh.TRANSFORM_3D
    mesh.use_custom_data=smoke
    mesh.use_colors=not smoke
    mesh.mesh=QuadMesh.new() if smoke else BoxMesh.new()
    mesh.instance_count=MAX_CELLS if smoke else BURSTS*BITS
    mesh.visible_instance_count=0
    var item:=MultiMeshInstance3D.new()
    item.multimesh=mesh
    if smoke:item.material_override=_shader
    else:
        var mat:=StandardMaterial3D.new()
        mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.vertex_color_use_as_albedo=true
        mat.vertex_color_is_srgb=true
        item.material_override=mat
    item.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    item.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
    add_child(item)

func setup(g):
    _g=g
    name="AirEffects"
    _shader.shader=preload("res://systems/plume.gdshader")
    _shader.set_shader_parameter("relief",preload("res://systems/smoke_relief.res"))
    _shader.set_shader_parameter("billow",preload("res://systems/billow.res"))
    _batch(clouds,true)
    _batch(debris,false)
    marks.setup(self,g)
    _slots.resize(TRAILS)
    _distances.resize(TRAILS)
    for j in BURSTS:_bursts.append(Blast.new())
    for i in (g.traffic.bots.size()+1 if g.traffic else 1):_trails.append(Trail.new())

func _puff(at:Vector3,w:float,h:float,energy:float,phase:float,mode:float,opacity:float):
    if opacity<.01 or _count>=MAX_CELLS:return
    clouds.set_instance_transform(_count,Transform3D(Basis.IDENTITY.scaled(Vector3(w,h,1.)),at))
    clouds.set_instance_custom_data(_count,Color(energy,phase,mode,opacity))
    _count+=1

func burst(at:Vector3,flow:Vector3,seed_id:int):
    var event:=_bursts[_next]
    event.origin=at
    event.flow=flow
    event.age=0.
    event.phase=seed_id*1.73
    _next=(_next+1)%BURSTS
    var dist:float=_g.camera.position.distance_to(at)
    _g.sound.cue("blast",clampf(510./maxf(1.,dist),.23,1.),1.13)

func boom(bot:Node3D,i:int):
    var pilot=_g.traffic._pilots[i]
    burst(bot.position+bot.basis.y*1.8,pilot.course*pilot.speed*.17,i)
    for j in range(2,0,-1):
        _lines[j]=_lines[j-1]
        _ends[j]=_ends[j-1]
    var airframe:int=bot.get_meta("vehicle_id",bot.get_meta("kind"))
    _lines[0]="Сбит  ·  %s  /  %s"%[bot.get_meta("callsign","Борт"),Fleet.NAMES[airframe]]
    _ends[0]=_clock+NOTICE

func _trail(i:int,node:Node3D,dt:float):
    var trail:=_trails[i]
    var at:=node.position+node.basis*Vector3(0.,2.,3.7)
    trail.update(at,dt)
    var dist:float=_g.camera.position.distance_to(node.position)
    var scale:=clampf(dist*.0028,1.,3.2)
    if i==_trails.size()-1:scale=.52
    var skip:=2 if _lite or dist>1700. else 1
    for j in range(trail.used-1,-1,-skip):
        var pos:=trail.points[posmod(trail.head-1-j,STEPS)]
        var age:=float(j)/STEPS
        var width:=(7.5+age*16.)*scale*(1.3 if skip==2 else 1.)
        var offset:=Vector3(sin(j*.45+i)*age*2.,age*5.,0.)
        _puff(pos+offset,width,width*1.28,.13*(1.-age),i*.33-j*.03,.824,.89*(1.-age))
    var flame:=.57 if _reduced else .81+.13*sin(_clock*13.+i)
    _puff(at,8.*scale,6.*scale,flame,i*.07+_clock*.41,0.,.9)
    _puff(at+node.basis.z*1.3,12.*scale,8.*scale,.95,0.,1.,.34 if _reduced else .68)

func impact(at:Vector3,i:int):
    impacts+=1
    if at.distance_squared_to(_g.camera.position)<5500.*5500.:
        burst(at+Vector3.UP*1.9,Vector3.UP*3.1,43+i)
    var trail:=_trails[i]
    trail.used=0
    trail.age=0.

func _burn(i:int,node:Node3D,fall,dt:float):
    if not fall.grounded:
        _trail(i,node,dt)
        return
    # Ground smoke rises and shears in the wind instead of piling up
    # identical trail quads at a stationary exhaust. No per-wreck nodes.
    var life:float=1.-smoothstep(Fall.FIRE_TIME-12.,Fall.FIRE_TIME,fall.rest)
    if life<=0.:return
    var source:Vector3=fall.contact+Vector3.UP*1.5
    var wind:Vector3=_g.dynamics.wind*.35 if _g.dynamics else Vector3.ZERO
    var far:=source.distance_squared_to(_g.camera.position)>1200.*1200.
    var phase:=i*1.73
    var drift:=Vector3(sin(phase)*2.1,0.,cos(phase)*2.4)+wind
    var count:=5 if _lite or far else 9
    for j in count:
        var age:=fposmod(_clock*.145+phase+float(j)/count,1.)
        var size:=(9.+29.*age)*(1.23 if far else 1.)
        var curl:=Vector3(cos(phase+age*7.),0.,sin(phase+age*6.))*age*4.
        var pos:=source+drift*age*4.+curl+Vector3.UP*(2.+age*(32.+age*15.))
        var alpha:=smoothstep(.0,.11,age)*(1.-smoothstep(.50,1.,age))
        _puff(pos,size,size*1.28,.05,phase+age*.26,.817,alpha*.94*life)
    for j in (2 if _lite or far else 4):
        var t:=phase+float(j)*2.13
        var flame:=.65 if _reduced else .76+.13*sin(t+_clock*8.)+.075*cos(_clock*14.+t)
        var at:=source+node.basis*Vector3(cos(t)*1.9,flame*1.1,sin(t)*3.2)
        _puff(at,5.8,6.+flame*5.,flame,t+_clock*.24,0.,.95*life)
    _puff(source,16.,8.,.95,0.,1.,(.29 if _reduced else .51)*life)

func _burst(event:Blast,dt:float):
    var age:=event.age
    event.age+=dt
    var range_m:float=_g.camera.position.distance_to(event.origin)
    if range_m>5400.:return
    var scale:=clampf(range_m*.0025,1.,3.8)
    var center:=event.origin+event.flow*minf(1.,age)*.77+Vector3.UP*(age*5.)
    var bloom:=.56+smoothstep(.0,.52,age)
    var fade:=1.-smoothstep(1.6,4.2,age)
    var lobes:=6 if _lite or range_m>2200. or range_m<90. else 12
    for j in lobes:
        var angle:=event.phase+j*2.40
        var spread:=Vector3(cos(angle),sin(j*.8)*.6,sin(angle))
        var drift:=spread*(3.+j%5*2.)*bloom*scale+Vector3.UP*(age*(j%3)*1.6)
        var width:=(10.+j%4*2.7+age*7.)*scale*bloom
        var heat:=(1.-smoothstep(.07,.53+j*.066,age))*(.45 if _reduced else .9)
        _puff(center+drift,width,width*1.04,heat,event.phase+j*.133,.82 if heat<.12 else 0.,fade*.86)
    if age<.52:
        var flash:=(1.-smoothstep(.0,.52,age))*(.22 if _reduced else .78)
        _puff(center,scale*48.,scale*48.,1.,0.,1.,flash)
    if age>2.2:return
    for j in (7 if _lite else BITS):
        var a:=event.phase+j*2.4
        var scatter:=Vector3(cos(a),cos(j*1.54)*.68+.21,sin(a))*(10.+(j%7)*4.)
        var p:=event.origin+(scatter*scale+event.flow*1.9)*age-Vector3.UP*18.*age*age
        var size:=Vector3(.34+(j%3)*.51,.15,.78+j%5*.42)*scale*(1.-smoothstep(1.,2.2,age))
        var rot:=Basis(Vector3.RIGHT,age*(j+3))*Basis(Vector3.UP,a+age*4.)
        debris.set_instance_transform(_bits,Transform3D(rot*Basis.from_scale(size),p))
        debris.set_instance_color(_bits,Color("ff9938").lerp(Color("242629"),minf(1.,age*1.2+(j%3)*.4)))
        _bits+=1

func tick(dt:float):
    _clock+=dt
    _count=0
    _bits=0
    var settings=_g.up.mobile.prefs if _g.up.has("mobile") else null
    _reduced=settings!=null and settings.get("reduced",false)
    _lite=_g.effective_quality==0 or _reduced or settings!=null and settings.get("smoke",1)==0
    for b in _bursts:
        if b.age<4.2:_burst(b,dt)
    var used:=0
    var eye:Vector3=_g.camera.position
    var engine_fire:bool=_g.sortie.live!=null and _g.sortie.live.health.burning
    if own_fall.active and own_fall.rest<Fall.FIRE_TIME and eye.distance_squared_to(_g.player.position)<4500.*4500.:
        _burn(_trails.size()-1,_g.player,own_fall,dt)
        used+=1
    elif not own_fall.active and (engine_fire or (_g.lives==1 and _g.rivals and _g.rivals.lost_pips>0 and _g.phase=="flight")):
        _trail(_trails.size()-1,_g.player,dt)
        used+=1
    else:_trails[-1].used=0
    # Retain the nearest hot hulls without sorting the whole formation.
    # A small bias prevents trails from swapping at nearly equal distances.
    var budget:=TRAILS-used
    var count:=0
    for i in (_g.traffic.bots.size() if _g.traffic else 0):
        var node:Node3D=_g.traffic.bots[i]
        var trail:=_trails[i]
        if not node.visible or node.get_meta("round_health",100)>=30 or _g.traffic._pilots[i].fall.rest>=Fall.FIRE_TIME:
            trail.used=0
            continue
        var distance:=node.position.distance_squared_to(eye)
        if distance>=4500.*4500.:
            trail.used=0
            continue
        var rank:=distance*(.86 if trail.used>0 else 1.)
        var slot:=count
        while slot>0 and rank<_distances[slot-1]:slot-=1
        if slot>=budget:
            trail.used=0
            continue
        if count==budget:_trails[_slots[budget-1]].used=0
        else:count+=1
        for j in range(count-1,slot,-1):
            _slots[j]=_slots[j-1]
            _distances[j]=_distances[j-1]
        _slots[slot]=i
        _distances[slot]=rank
    for j in count:
        var i:=_slots[j]
        _burn(i,_g.traffic.bots[i],_g.traffic._pilots[i].fall,dt)
    marks.tick(dt,self)
    if _count>0:_shader.set_shader_parameter("plume_time",_clock)
    if clouds.visible_instance_count!=_count:clouds.visible_instance_count=_count
    if debris.visible_instance_count!=_bits:debris.visible_instance_count=_bits

func layout(h):
    notice_rect=Rect2()
    if _ends[0]<=_clock:return
    var dims:=Vector2(268.,32.)
    var origin:Vector2=h._area.position+Vector2(0,193)
    for j in 3:
        if _ends[j]<=_clock:break
        var r:=Rect2(origin,dims)
        for k in 6:
            if h._clear_label(r):break
            r.position.y+=34.
        if not h._clear_label(r):break
        origin.y=r.end.y+4.
        notice_rect=r if not notice_rect.has_area() else notice_rect.merge(r)
        h._plate(r,Color("e5c59792"))
        h._text(_lines[j],r.get_center(),14,h.WHITE)
