extends Node3D
## Fictional set pieces. A short game animation ends at the terrain.
## Only the mesh footprint of a ground compound can change the score.
const Kit=preload("res://cockpit/shell.gd")
const Town=preload("res://systems/compound.gd")
const Lots=preload("res://systems/plateaus.gd")
const Plan=preload("res://sortie/plan.gd")
const TOTAL:=20
const TITLES:=["РУБЕЖ","ВЕГА","СКАЛА","МЕТЕЛЬ","ЛАДОГА","ШТОРМ","ЛИМАН","ГРАНИТ",
    "АЛМАЗ","ВЫМПЕЛ","ЗАРЯ","ДОЗОР","РИФ","ТУНДРА","САЯН","ПЛАТО","ВОЛНА","ПОЛЮС","КЕДР","МАЯК"]
const Y:=Vector3.UP
const Z:=Vector3.BACK
const X:=Vector3.RIGHT
const EFFECT_CAP:=8
const HOME:=Vector3(0.,.12,0.)
var fab:=0
var capacity:=0
var hp:=PackedInt32Array()
var selected:=-1
var homeward:=false
var look_down:=0.
var servicing:=0.
var _service_time:=5.
var _clips:=[]
var _anchors:Array[Transform3D]=[]
var _layer:=0
var _bursts:=0
var _saved_count:=0
var _busy:Array[Rect2]=[]
var _preview_age:=0.
const CELLS:=320
var game
var centers:=PackedVector3Array()
var cleared:=0
var ready_to_drop:=false
var nearest:=-1
var stock:=0
var _remaining:=PackedByteArray()
var _roots:Array[Node3D]=[]
var _blocks:Array=[]
var _slots:Array[Node3D]=[]
var _falls:Array=[]
var _clouds:Array=[]
var _pool:MultiMeshInstance3D
var _bits:MultiMeshInstance3D
var _cooldown:=0.
var _complete:=false
var _delay:=0.
var _marks:=PackedFloat32Array()
var _previous:=Vector3.ZERO
var _airframe:Node3D
var _flash:=0.
var _elapsed:=0.
var _detail:=true
var monitor=preload("res://systems/clip_monitor.gd").new()

func setup(g):
    game=g
    name="GroundOutposts"
    if not _eligible():
        hide()
        return
    var materials:=_palette()
    var walls:Material=materials[0]
    var glows:Material=materials[1]
    fab=g.sortie.active.fab
    capacity=Plan.STOCK[fab]
    stock=capacity
    _service_time=5.-float(g.sortie.active.skills[1])*.6
    _remaining.resize(TOTAL)
    hp.resize(TOTAL)
    _marks.resize(TOTAL)
    _marks.fill(-1.)
    _previous=game.player.position
    var prev=game.sortie.data.arena.get(game.region)
    if not prev is PackedInt32Array or prev.size()!=TOTAL or prev.count(0)==TOTAL:prev=[]
    for i in TOTAL:
        var place:=Node3D.new()
        place.name="Block"+str(i+1)
        add_child(place)
        place.position=g.sortie.field.sites[i]
        place.rotation.y=PI*[0,1,.5,1.5][i%4]
        centers.append(place.position)
        if i<4:
            _blocks.append(Town.new().build(place,i,game.region,walls,glows))
        else:
            # Four silhouettes. Reuse geometry, but damage is per building.
            var src:=_roots[i%4]
            var slab:ShaderMaterial=_blocks[i%4][4].duplicate()
            for old:MeshInstance3D in src.get_children():
                var node:=MeshInstance3D.new()
                node.name=old.name
                node.mesh=old.mesh
                node.cast_shadow=old.cast_shadow
                node.material_override=slab if old.name=="Apron" else old.material_override
                place.add_child(node)
            place.get_node("Ruins").hide()
            _blocks.append([[place.get_node("Hangars"),place.get_node("Tower"),place.get_node("Yard")],
                place.get_node("Beacon"),place.get_node("Ruins"),_blocks[i%4][3],slab])
        place.hide()
        _roots.append(place)
    for i in TOTAL:
        hp[i]=clampi(prev[i],0,4) if not prev.is_empty() else 4
        _remaining[i]=int(hp[i]>0)
        if hp[i]<4:_show_damage(i,true)
        if hp[i]==0:cleared+=1
    _saved_count=cleared
    print("[Frontier] ",TOTAL," sites / ",Plan.FAB[fab]," x ",capacity," / prior ",cleared)
    _prepare_carriage(walls)
    _prepare_particles()
    _load()
    _select()
    game.hud.draw.connect(_hud)
    add_child(monitor)
    monitor.setup(game)

func _palette()->Array:
    var walls:=StandardMaterial3D.new()
    walls.vertex_color_use_as_albedo=true
    walls.vertex_color_is_srgb=true
    walls.roughness=.91
    walls.cull_mode=BaseMaterial3D.CULL_DISABLED
    var glows:=StandardMaterial3D.new()
    glows.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    glows.vertex_color_use_as_albedo=true
    glows.vertex_color_is_srgb=true
    return [walls,glows]

func _prepare_carriage(mat):
    _airframe=Node3D.new()
    add_child(_airframe)
    if capacity<=0:return
    var k=Kit.new()
    var ink:=Color("454c45")
    var cap:=Color("747967")
    k.tube(-Z*1.35,-Z*.85,.07,.245,cap,12)
    k.tube(-Z*.85,Z*.61,.245,.238,ink,12)
    k.tube(-Z*.69,-Z*.6,.249,.249,Color("d29644"),12)
    k.tube(Z*.61,Z*1.13,.238,.14,cap,10)
    for j in 4:
        var b:=Basis(Z,PI*j*.5+.7854)
        k.box(b.y*.215+Z*.91,Vector3(.048,.22,.52),ink,b)
    var sample=k.finished(_airframe,"Store1",mat)
    var mounts=Kit.new()
    var width:float=[.69,.92,1.51][fab]
    var length:float=[.74,1.,1.4][fab]
    var span:float=preload("res://fleet/catalog.gd").SPAN[game.vehicle_id()]
    var depth:float=clampf(span/14.,.74,1.42)
    for i in capacity:
        var piece:MeshInstance3D=sample if i==0 else sample.duplicate()
        if i:_airframe.add_child(piece)
        var j:=i>>1
        var px:float=(1. if i%2 else -1.)*(minf(4.96*depth,6.)-j%5*.57) if fab<2 else (-2.85 if i==0 else 2.85)
        var pos:=Vector3(px,1.5+(j%5)*.021,2.4-(j%5)*.32-2.15*(j/5))
        if capacity<Plan.STOCK[fab]:
            # Mixed loads keep the five outer metres clear for the six rails.
            pos=Vector3((1. if i%2 else -1.)*.85 if capacity>1 else 0.,1.26,1.42-2.1*j)
        if game.vehicle_id()==15:
            pos.x*=1.33
            pos.y=2.1
        piece.position=pos
        piece.scale=Vector3(width,width,length)
        _anchors.append(piece.transform)
        _clips.append(Clip.new())
        mounts.box(pos+Y*.50,Vector3(.14,.68,.94),Color("606568"))
        _slots.append(piece)
    mounts.finished(_airframe,"Carrier",mat)
    _airframe.transform=game.player.transform

func _prepare_particles():
    var m:=ShaderMaterial.new()
    m.shader=preload("res://systems/plume.gdshader")
    m.set_shader_parameter("relief",preload("res://systems/smoke_relief.res"))
    m.set_shader_parameter("billow",preload("res://systems/billow.res"))
    var cinders:=StandardMaterial3D.new()
    cinders.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    cinders.vertex_color_use_as_albedo=true
    cinders.vertex_color_is_srgb=true
    for j in 2:
        var fx:=MultiMeshInstance3D.new()
        var mm:=MultiMesh.new()
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.use_custom_data=j==0
        mm.use_colors=j==1
        mm.mesh=QuadMesh.new() if j==0 else BoxMesh.new()
        mm.instance_count=8*(CELLS if j==0 else 96)
        mm.visible_instance_count=0
        fx.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        fx.multimesh=mm
        fx.material_override=m if j==0 else cinders
        fx.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        fx.custom_aabb=AABB(Vector3(-180000,-2500,-180000),Vector3(360000,42000,360000))
        add_child(fx)
        if j==0:_pool=fx
        else:_bits=fx

const Preview=preload("res://systems/clip_preview.gd")
const Clip=preload("res://systems/drop_clip.gd")
var preview_point:=Vector3.INF
var _next_clip=Clip.new()

func _preview():
    preview_point=Vector3.INF
    if game.phase!="flight" or not game.player.airborne or stock<=0 or _complete:return
    var slot:=_slots[capacity-stock]
    _next_clip.prepare(game,game.player.transform*slot.transform.orthonormalized())
    preview_point=_next_clip.end

func _select():
    nearest=-1
    var best:=INF
    for i in centers.size():
        if not _remaining[i]:continue
        var d:float=centers[i].distance_squared_to(game.player.position)
        if d<best:
            best=d
            nearest=i
    if selected>=0 and hp[selected]>0:nearest=selected
    if _preview_age<=0.:
        _preview()
        _preview_age=.033
    ready_to_drop=game.player.airborne and stock>0 and _cooldown<=0. and not _complete

func trigger()->bool:
    if not _eligible() or not visible or game.phase!="flight" or not game.player.airborne or stock<=0 or _cooldown>0. or _complete:return false
    _preview()
    var clip=_clips[capacity-stock]
    clip.copy_keys(_next_clip)
    clip.dimensions=_slots[capacity-stock].scale
    _airframe.transform=game.player.transform
    var mesh:=_slots[capacity-stock]
    var t:Transform3D=clip.origin
    mesh.reparent(self,false)
    mesh.transform=t.scaled_local(clip.dimensions)
    mesh.reset_physics_interpolation()
    stock-=1
    _load()
    if stock==0:homeward=true
    ready_to_drop=false
    _cooldown=.23
    clip.piece=mesh
    _falls.append(clip)
    monitor.follow(mesh)
    _preview()
    game.sound.cue("release")
    return true

func _animate(f,dt:float)->bool:
    if not f.advance(dt):return false
    var p:Vector3=f.end
    f.piece.hide()
    var site:=-1
    for i in centers.size():
        if not _remaining[i]:continue
        var v:=_roots[i].to_local(p)
        if absf(v.x)<=240. and absf(v.z)<=175.:
            site=i
            break
    var down:=-1
    if site>=0:
        hp[site]=maxi(0,hp[site]-int(Plan.DAMAGE[fab]))
        var local:=_roots[site].to_local(p)
        _blocks[site][4].set_shader_parameter("event_at",Vector2(local.x,local.z))
        _show_damage(site,false)
        if hp[site]==0:
            down=site
            _remaining[site]=0
            cleared+=1
            if selected==site:selected=-1
            game.score+=2
            game._say("База «%s» разрушена    %d / %d"%[TITLES[site].capitalize(),cleared,TOTAL])
        else:game._say("«%s»    Осталось %d%%"%[TITLES[site].capitalize(),hp[site]*25])
        game.sortie.data.arena[game.region]=hp.duplicate()
        game._persist_in=.25
    elif not _complete:
        game._say("Мимо    /    Осталось %d"%stock if stock else "Пусто   ·   Возвращайся на базу")
    if p.y< -11.:p.y=-11.
    if _clouds.size()>=EFFECT_CAP:_clouds.pop_front()
    _clouds.append([p,0.,down,stock*.136])
    _bursts+=1
    game.sound.cue("blast",clampf(700./maxf(1.,game.player.position.distance_to(p)),.17,1.),[1.12,.94,.71][fab])
    return true

func _puff(n:int,at:Vector3,w:float,h:float,energy:float,seed_offset:float,dust:float,opacity:float):
    var m:=_pool.multimesh
    if n>=m.instance_count:return
    m.set_instance_transform(n,Transform3D(Basis.IDENTITY.scaled(Vector3(w,h,1.)),at))
    m.set_instance_custom_data(n,Color(energy,seed_offset,dust,opacity))

func _effects(dt:float):
    if _clouds.is_empty():return
    _pool.material_override.set_shader_parameter("plume_time",_elapsed)
    var n:=0
    var bits:=0
    var reduced:bool=game.up.has("mobile") and game.up.mobile.prefs.get("reduced",false)
    var level:int=game.up.mobile.prefs.get("smoke",1) if game.up.has("mobile") else 1
    if game.effective_quality==0:level=0
    for i in range(_clouds.size()-1,-1,-1):
        var row:Array=_clouds[i]
        row[1]+=dt
        var age:float=row[1]
        var hit:bool=row[2]>=0
        if age>(42. if hit else (5.1 if fab==0 else 7.5 if fab==1 else 14.)):
            _clouds.remove_at(i)
            continue
        var point:Vector3=row[0]
        var distance:float=game.player.position.distance_squared_to(point)
        if distance>13000.*13000.:continue
        var tier:=0 if distance<125.*125. or distance>2200.*2200. or i<_clouds.size()-3 else level
        var camera_far:=distance>2600.*2600.
        var size:float=[.73,1.24,2.28][fab]*(1.15 if hit else 1.)
        # Fresh dark smoke rolls underneath a broader, cooler upper plume.
        var wind:Vector3=game.dynamics.wind if game.dynamics!=null else Vector3.ZERO
        var advection:=Vector3(wind.x,0.,wind.z).limit_length(24.)
        var drift:Vector3=Vector3(10.,0.,-3.).lerp(advection*1.42,clampf(advection.length()/5.,0.,1.))
        if row.size()<5:row.append(drift)
        row[4]=row[4].lerp(drift,1.-exp(-dt*.54))
        drift=row[4]
        var scale:=float(row[3])
        var first:=age<3.38
        var film:float=1.-smoothstep(30.,42.,age) if hit else 1.-smoothstep([2.,4.,8.][fab],[5.,7.4,13.8][fab],age)
        if fab>0:
            n=_signature(n,point,age,tier,drift,film,reduced)
        # Secondary dust is anchored to the footprint of each collapsing set.
        if hit and age>.42 and age<30.:
            var site:int=row[2]
            var places:Array=_blocks[site][3]
            var fires:int=mini(places.size(),[3,6,8][tier])
            for k in fires:
                var index:=int([4,1,7,3,5,0,6,2][k])%places.size()
                var spot:Vector3=_roots[site].to_global(places[index].get_center())
                var t:=age-(.41 if index>=4 else .97)-k*.085
                if t<=0.:continue
                spot.y=centers[site].y+4.
                var heat:=.62+.17*sin(8.7*t+k)+.1*sin(17.3*t)
                if t<2.8:
                    var v:=1.-exp(-t*3.)
                    var width:=24.+v*80.
                    _puff(n,spot+Y*(11.*v)+drift*t*.52,width,width*.53,.22*(1.-v),k*.131,.62,smoothstep(.0,.32,t)*(1.-smoothstep(.95,2.77,t))*.82)
                    n+=1
                if k%2!=0 and tier==0:continue
                var u:=smoothstep(.0,.5,t)
                var extent:=u*(1.-smoothstep(3.,16.,t)*.62)*(.87+.22*sin(k*7.9))
                if camera_far and k>1:continue
                var foot:=spot+Vector3(sin(k*2.7)*11.,3.,cos(k*3.)*9.)
                _puff(n,foot+Y*extent*9.,(28.+k*3.)*extent,(35.+heat*21.)*extent,heat*(.79 if reduced else 1.),k*.193,0.,.97*u)
                n+=1
                if not camera_far:
                    var smoke_count:int=[3,6,9][tier]
                    var field:=.72+.28*sin(k*7.19)
                    for col in smoke_count:
                        var local_t:=t-col*3.7/smoke_count
                        if local_t<0.:break
                        var f:=fposmod(local_t,3.7)/3.7
                        var drift_wave:=Vector3(sin(k*4.3+f*6.),0.,cos(k*3.-f*4.))
                        var at:=foot+Y*(9.+f*114.*field)+drift*f*(1.9+f*2.4)+drift_wave*(5.+f*12.)
                        var w:=(38.+f*72.)*field*(1.-smoothstep(5.,18.,t)*.36)
                        var cover:=smoothstep(.0,.13,f)*(1.-smoothstep(.54,1.,f))
                        _puff(n,at,w,w*1.25,.25*(1.-f),k*.193+col*.127,.806+f*.02,cover*u*.99)
                        n+=1
        # Overlapping billows at the base keep the column opaque even when a
        # particle recycles. Outside billows peel away from the core.
        if age>.48:
            var sustain:=smoothstep(.48,1.42,age)*film
            var number:int=[5,9,13][tier] if not camera_far else 3
            for k in number:
                var phase:=fposmod((age-.48)*.29+k*.618,1.)
                var phi:=k*2.399+phase*1.04+scale
                var radial:=Vector3(cos(phi),0.,sin(phi))
                var high:=minf(phase*116.,(age-.48)*58.)
                var side:=radial*(12.+phase*29.)+drift*high*.023
                var middle:=point+(Y*(19.+high)+side)*size
                var span:=(85.+phase*73.)*size
                var thickness:=smoothstep(0.,.11,phase)*(1.-smoothstep(.69,1.,phase))
                var warmth:=(1.-phase)*(.22+.11*sin(age*4.4+k))
                _puff(n,middle,span*1.09,span,warmth,k*.146+scale,.805,thickness*sustain)
                n+=1
        var amount:int=[13,21,30][tier]
        var ramp:=smoothstep(.18,.93,age)
        var rise_time:=9.4 if hit else 4.9
        if camera_far:amount=6
        for k in amount:
            var time:=age-k*rise_time/amount
            if time<0.:break
            var life:=fposmod(time,rise_time)
            var u:=life/rise_time
            var roll:=float(k)*2.399+scale+life*.52
            var away:=Vector3(sin(roll),0.,cos(roll))
            var spread:=(15.+u*78.)*(.46+.47*sin(k*.66+u*5.2))
            var up:=life*(37.-u*14.)+sin(roll*.82)*6.+11.
            var pos:=point+(away*spread+drift*life*(.53+u*1.23)+Y*up)*size
            var span:=(91.+u*145.+13.*cos(roll*1.5))*size
            var fade:=(1.-smoothstep(.72,1.,u))*smoothstep(.0,.35,life)*ramp
            var warm:=.56*(1.-smoothstep(.06,.32,u))*(.36+.13*sin(age*4.2))
            _puff(n,pos,span*1.08,span*.96,warm,k*.193+scale,.81+u*.034,fade*film)
            n+=1
        # The first billow mushrooms out; its curved edge dissolves in the wind.
        if age<6.4 and not camera_far:
            var rings:int=[6,10,14][tier]
            var progress:=1.-exp(-age*.94)
            var fade:=smoothstep(.22,1.22,age)*(1.-smoothstep(2.4,6.32,age))*film
            for k in rings:
                var phi:=k*TAU/rings+scale
                var away:=Vector3(sin(phi),0.,cos(phi))
                var turn:=age*1.28+phi*2.
                var head:Vector3=point+(Y*(13.+progress*47.+22.*age+12.*sin(turn))+drift*age)*size
                var offset:=away*(73.+sin(phi*2.7)*21.+cos(turn)*14.)*progress*size
                var w:=(73.+age*14.+12.*sin(turn))*size
                var glow:=(1.-smoothstep(.45,2.38,age))*.83
                _puff(n,head+offset,w*1.21,w,glow,scale+k*.221,.812+progress*.014,fade*.98)
                n+=1
        if not first:continue
        # Low, wide dust billows speckled along an expanding front.
        var clouds:int=[7,13,18][tier]
        var growth:=1.-exp(-age*1.54)
        for k in (clouds if age<2.78 else 0):
            var phi:=k*TAU/clouds+scale
            var away:=Vector3(sin(phi),0,cos(phi))
            var f:=sin(k*13.4)
            var pos:=point+(away*growth*(110.+f*17.)+Y*(5.+growth*8.))*size
            var span:=(22.+growth*103.)*size
            _puff(n,pos,span,span*(.26+f*.08),.5*(1.-smoothstep(.0,.44,age)),k*.113+scale,.78,.85*(1.-smoothstep(.72,2.78,age)))
            n+=1
        if age<2.25:
            # Individual plumes roll upward and cool at slightly different times.
            var lobes:int=[6,11,15][tier]
            for k in lobes:
                var t:=maxf(.0,age-.025*(k%6))
                var q:=1.-exp(-t*5.2)
                var phi:=k*2.4+scale
                var away:=Vector3(sin(phi),0,cos(phi))
                var pos:=point+(away*(q*(15.+k*2.4))+drift*t+Y*(8.+q*31.+t*(12.+k%4*11.)))*size
                var span:=(8.+q*(94.+sin(k*3.5)*25.)+t*21.)*size
                var heat:=(1.-smoothstep(.22,1.14+(k%4)*.26,t))*1.16
                var alpha:=smoothstep(.0,.11,t)*(1.-smoothstep(1.48,2.23,age))
                _puff(n,pos,span,span*1.04,heat*(.7 if reduced else 1.),k*.083+scale,0.,alpha*.97)
                n+=1
        # Small, broken trails and glowing flecks around the silhouette.
        if age<1.88:
            var rays:int=[4,8,11][tier]
            for k in rays:
                var time:=age/(1.1+.115*(k%7))
                if time>=1.:continue
                var azimuth:=k*2.4+scale
                var dir:=Vector3(sin(azimuth),0.,cos(azimuth))
                var tangent:=Vector3(-dir.z,0.,dir.x)
                var fade:=1.-smoothstep(.34,.99,time)
                var range_x:=100.+float(k%5)*26.
                var rise:=51.+float(k%4)*27.
                var head:=1.-pow(1.-time,3.)
                var pieces:int=[4,8,11][tier]
                for tail in pieces:
                    var ratio:=1.-float(tail)/pieces
                    var along:=ratio*head
                    var off:=dir*range_x*along+tangent*sin(k*4.3+tail*1.85)*4.*head
                    off.y=rise*(along*(1.9-.94*along)-time*time*ratio)
                    var at:=point+off*size
                    var span:=(4.+(1.-ratio)*16.+time*9.)*size
                    _puff(n,at,span,span*1.19,.04+pow(ratio,12.)*.4*fade,k*.103+tail*.167,.1,fade*.71)
                    n+=1
                    if tail==0 or (tier>0 and tail%4==2):
                        var vec:=dir+tangent*sin(k*3.-tail)*.16+Y*(1.5-2.*time-ratio)
                        var spin:=Basis.looking_at(vec,Y)
                        var dim:=Vector3(.88,.9,6.6+3.*sin(k*.56))*size*fade
                        _bits.multimesh.set_instance_transform(bits,Transform3D(spin.scaled_local(dim),at))
                        _bits.multimesh.set_instance_color(bits,Color("ffb64a").lerp(Color("fffbd3"),ratio))
                        bits+=1
        # The hot core breaks into small tongues partly occluding the dark cap.
        if age>.34 and age<3.36:
            for k in int([4,8,12][tier]):
                var cycle:=fposmod(age*(1.34+.09*(k%4))+k*.413,1.)
                var azimuth:=k*2.4+scale+age*.3
                var dir:=Vector3(sin(azimuth),0.,cos(azimuth))
                var pos:=point+(dir*(29.+k%3*12.)+Y*(6.+cycle*32.)+drift*cycle)*size
                var span:=(24.+k%5*4.)*(1.-.56*cycle)*size
                var fade:=sin(cycle*PI)*smoothstep(.34,.67,age)*(1.-smoothstep(1.48,3.35,age))
                _puff(n,pos,span,span*1.94,(.98-.6*cycle)*(.69 if reduced else 1.),k*.15,.0,fade)
                n+=1
        if age<.46 and not reduced:
            var flash:=size*(100.+growth*365.)
            _puff(n,point+Y*38.*size,flash,flash*.83,1.,0.,1.,.98*(1.-smoothstep(.04,.46,age)))
            n+=1
        if age<2.15:
            var count:int=[16,29,44][tier]
            for k in count:
                var phi:=k*2.4+scale
                var axis:=Vector3(sin(phi),0,cos(phi))
                var fraction:=age/(1.+float(k%8)*.16)
                if fraction>=1.:continue
                var spin:=Basis(axis,phi+age*7.)
                var scale3:=Vector3(2.2,2.,4.7)
                var tint:=Color("383433")
                var curve:=sin(fraction*PI)
                if k%3!=0:
                    var v:Vector3=axis+Y*cos(fraction*PI)*2.1
                    spin=Basis.looking_at(v,Y)
                    scale3=Vector3(1.,1.,13.)*(1.-.56*fraction)
                    tint=Color("ffb131").lerp(Color("752609"),fraction)
                var pos:=point+(axis*fraction*(89.+k%7*17.)+Y*curve*(42.+k%6*24.))*size
                _bits.multimesh.set_instance_transform(bits,Transform3D(spin.scaled_local(scale3*size),pos))
                _bits.multimesh.set_instance_color(bits,tint)
                bits+=1
    _pool.multimesh.visible_instance_count=mini(n,_pool.multimesh.instance_count)
    _bits.multimesh.visible_instance_count=mini(bits,_bits.multimesh.instance_count)

func tick(dt:float):
    if not _eligible():return
    var pos:Vector3=game.player.position
    _elapsed+=dt
    _preview_age-=dt
    _service(dt)
    _airframe.transform=game.player.transform
    _airframe.visible=game.craft.visible and game.distance_mode!=2
    _cooldown=maxf(0.,_cooldown-dt)
    for i in range(_falls.size()-1,-1,-1):
        if _animate(_falls[i],dt):_falls.remove_at(i)
    if game.phase=="end":return
    _update_sites(pos,dt,true)
    if game.phase=="end":return
    _previous=pos
    _effects(dt)
    _select()
    if not _complete and cleared==TOTAL and centers.size()==TOTAL:
        _complete=true
        preview_point=Vector3.INF
        ready_to_drop=false
        _delay=5.8 if fab==2 else 3.1
    elif _complete:
        _delay-=dt
        if _delay<=0.:
            game.sortie.data.arena.erase(game.region)
            game._finish("Все 20 баз разрушены",true)

func _update_sites(pos:Vector3,dt:float,check_flight:bool):
    for i in centers.size():
        var d:=centers[i].distance_squared_to(pos)
        _roots[i].visible=d<14400.*14400.
        if _marks[i]>=0. and _marks[i]<2.45:
            _marks[i]+=dt
            var age:=_marks[i]
            var sections:Array=_blocks[i][0]
            _blocks[i][4].set_shader_parameter("scorch",smoothstep(.0,.68,age))
            var soften:bool=game.up.has("mobile") and game.up.mobile.prefs.get("reduced",false)
            _blocks[i][4].set_shader_parameter("burn",(.12 if soften else 1.)*(1.-smoothstep(.03,1.34,age)))
            if age>.51:_blocks[i][2].show()
            for band in 3:
                var elapsed:float=age-[.53,.06,.94][band]
                if elapsed<0.:continue
                var collapse:=smoothstep(.0,1.27,elapsed)
                sections[band].scale.y=maxf(.01,1.-collapse)
                sections[band].position.y=-1.85*collapse
                if elapsed>=1.27:sections[band].hide()
        if check_flight and d<335.*335. and game.player.airborne:
            var dst:=_roots[i].to_local(pos)
            var src:=_roots[i].to_local(_previous)
            if src.distance_squared_to(dst)<12000.:
                if _remaining[i]:
                    for box:AABB in _blocks[i][3]:
                        if box.intersects_segment(src,dst)!=null:
                            game._finish("Столкновение со зданием")
                            return

func _hud():
    var h=game.hud
    if not is_instance_valid(h) or not is_visible_in_tree() or not h.visible or game.paused or game.phase not in ["runway","flight"]:return
    _busy.clear()
    var busy:=_busy
    # An active circle stays at the original location even on the last drop.
    Preview.paint(h,preview_point,ready_to_drop,busy)
    for i in range(_falls.size()-1,maxi(-1,_falls.size()-4),-1):
        var clip=_falls[i]
        Preview.paint(h,clip.end,true,busy,clip.cursor/clip.duration)
    # Stores and the selected base share the main flight instruments.
    # The world-space direction cue becomes useful after takeoff.
    if nearest>=0 and game.player.airborne:
        var c:Color=h.GOLD
        var target:Vector3=HOME if homeward else centers[nearest]
        var delta:Vector3=target-game.player.position
        var text:="%s  %.1f км"%["ДОМ" if homeward else TITLES[nearest],delta.length()/1000.]
        var camera:Camera3D=game.camera
        var above:=target+Y*62
        var edge:Rect2=h._area.grow_individual(-90,-116,-90,-169)
        var p:=edge.get_center()
        # Use the same camera transform for the front test and projection.
        # With interpolation the previous view can lie on the target plane.
        var local:=camera.get_camera_transform().affine_inverse()*above
        if local.z < -maxf(.05,camera.near):
            var ndc:=camera.get_camera_projection()*Vector4(local.x,local.y,local.z,1.)
            if absf(ndc.w)<.001:return
            p=Vector2(.5+ndc.x*.5/ndc.w,.5-ndc.y*.5/ndc.w)*h.size
        else:
            p=Vector2(edge.end.x if local.x>0 else edge.position.x,edge.get_center().y)
        var at:=p.clamp(edge.position,edge.end)
        var avoid:=Rect2(at-Vector2(76,38),Vector2(152,39))
        if (h._on(h.HORIZON) or h._on(h.VECTOR)) and avoid.intersects(h._reserved[5]):return
        for box in busy:
            if avoid.intersects(box):return
        if not h._clear_label(avoid):return
        if at.distance_to(h._area.get_center())>36. and delta.length()>570.:
            h.draw_polyline(PackedVector2Array([at+Vector2(-9,-7),at+Vector2(0,-1),at+Vector2(9,-7)]),c,2,true)
            h._caption(text,at-Vector2(0,26),14.,h.WHITE,149.)

# Submit an invisible sample with the actual instance format for one frame.
func prime(enabled:bool):
    if enabled:
        var t:Transform3D=game.camera.transform.translated_local(Vector3(0,0,-2.))
        _pool.multimesh.set_instance_transform(0,t)
        _pool.multimesh.set_instance_custom_data(0,Color(0,0,0,0))
    _pool.multimesh.visible_instance_count=1 if enabled else 0

func _show_damage(i:int,restored:bool):
    var block:Array=_blocks[i]
    var damage:float=1.-hp[i]*.25
    block[4].set_shader_parameter("scorch",damage)
    if hp[i]<=2:block[1].hide()
    if hp[i]>0:
        # Keep the remaining buildings intact until the final event.
        block[0][2].scale.y=.38+.62*hp[i]*.25
        return
    if not restored:
        _marks[i]=0.
        return
    for part in block[0]:part.hide()
    block[2].show()

func _load():
    game.player.store_loss=float(Plan.LOSS[fab])*float(stock)/capacity

func _service(dt:float):
    if stock==capacity or not _falls.is_empty() or game.player.airborne or game.phase!="runway" or game.throttle>.05 or game.player.speed>.28 or absf(game.player.position.x)>1200. or absf(game.player.position.z)>1750. or not game._at_base(game.player.position):
        servicing=0.
        return
    servicing+=dt
    if servicing<_service_time:return
    monitor.clear()
    for i in capacity:
        var piece:=_slots[i]
        if piece.get_parent()!=_airframe:piece.reparent(_airframe,false)
        piece.transform=_anchors[i]
        piece.show()
        piece.reset_physics_interpolation()
    stock=capacity
    _load()
    homeward=false
    servicing=0.
    game._say("Запас восстановлен   ·   %s ×%d"%[Plan.FAB[fab],stock])
    game.sound.cue("score")

# The middle effect splits into a lateral curtain of fire. The largest uses
# a rising stem and a rolling cap with an expanding, cool dust skirt.
func _signature(n:int,at:Vector3,t:float,tier:int,wind:Vector3,alpha:float,quiet:bool)->int:
    var count:int=[8,15,23][tier]
    var light:=.61 if quiet else 1.
    if fab==1:
        if t>=5.:return n
        for j in count:
            var u:=2.*j/(count-1.)-1.
            var v:=t-absf(u)*.42
            if v<=0.:continue
            var flame:=smoothstep(0.,.2,v)*(1.-smoothstep(1.7,4.9,v))
            var h:=(64.+95.*smoothstep(0.,1.7,v))*(.87+.28*sin(j*11.3+v*8.))
            var pt:=at+Vector3(u*185.,h*.46,54.*sin(j*3.1))+wind*v
            _puff(n,pt,68.+40.*v,h*1.35,light*(1.-smoothstep(.97,2.8,v)),.62*j,.23,flame)
            n+=1
        return n
    if t>16.:return n
    var ramp:=smoothstep(.2,2.8,t)
    var head:=at+Y*(39.+664.*(1.-exp(-t*.39))+21.*t)+wind*t
    var f:=smoothstep(0.,.46,t)*(1.-smoothstep(11.,16.,t))*alpha
    for j in count:
        var phi:=j*TAU/count
        var a:=Vector3(cos(phi),0,sin(phi))
        var offset:=a*(1.-exp(-t*.86))*(220.+120.*ramp+18.*sin(4.*phi+t))
        var hot:=1.-smoothstep(1.6,6.,t)
        var width:=(185.+120.*ramp)*(1.+sin(3.*phi+t)*.13)
        _puff(n,head+offset+Y*(32.*sin(j*2.7+t*2.)),width*1.35,width,.92*hot*light,j*.145,.64,f)
        n+=1
        var u:=fposmod(t*.29+j*.618,1.)
        var stem:=at.lerp(head,u)+a*(32.+u*18.)
        _puff(n,stem,156.+74.*u,245.,hot*(1.-u*.79)*light,j*.47,.82,f)
        n+=1
        if t<6.:
            var dist:=1210.*(1.-exp(-t*.53))
            _puff(n,at+a*dist+Y*28.,155.+dist*6.6/count,80.+t*13.,.02,j*.23,.78,f*(1.-smoothstep(2.,6.,t)))
            n+=1
    _puff(n,head+Y*54.,630.+ramp*170.,292.+ramp*113.,.95*light*(1.-smoothstep(2.,4.7,t)),.51,.7,f)
    return n+1

func _eligible()->bool:
    return game.kind in [0,1] or game.vehicle_id()==15
