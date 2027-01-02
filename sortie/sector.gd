extends "res://systems/arena.gd"
## Short mixed match. Terrain, drop animations, pooled smoke and service
## are shared with the long campaign. Its persistent hp is never modified.
const Column=preload("res://sortie/column.gd")
const SITES:=4
const CLASS:=[0,0,1,2]
const NAMES:=["Танк","ПВО","Транспорт"]
const RADIUS:=[5.7,6.1,5.]
const PAINT:=[Color.WHITE,Color("d4d8c6"),Color("eae8cf"),Color("d5dbe2")]
const MAX_UNITS:=16
const NEAR:=3500.
var ground_mode:=false
var kills:=0
var contribution:=0
var _vehicles:Array[MultiMesh]=[]
var _positions:=PackedVector3Array()
var _angles:=PackedFloat32Array()
var _health:=PackedInt32Array()
var _hits:=PackedInt32Array()
var _count:=PackedInt32Array([0,0,0,0,0,0])
var _headings:=PackedFloat32Array([0.,PI,PI*.5,-PI*.5])
const STRAIGHT:=376.
const TURN:=PI*6.
const HALF:=STRAIGHT+TURN
var _clock:=0.
var _scan_in:=0.
var _exposure:=0.
var _threat:=-1
var _cool:=0.
var _stream:=0.
var _target:=Vector3.ZERO
var _from:=Vector3.ZERO
var _refresh:=0.
var _win_time:=0.
var _centres_of_damage:=PackedVector3Array()

func setup(context):
    game=context
    name="MixedMatch"
    var paint:=_palette()
    fab=game.sortie.active.fab
    if Plan.Fleet.bomber(game.vehicle_id()):
        capacity=Plan.MIXED[fab]
    stock=capacity
    _service_time=5.-float(game.sortie.active.skills[1])*.6
    _previous=game.player.position
    _assemble(game.region,paint)
    _prepare_carriage(paint[0])
    _prepare_particles()
    _load()
    _select()
    _move(0.)
    add_child(monitor)
    monitor.setup(game)
    game.sparks.outposts=self
    game.hud.draw.connect(_hud)
    print("[Sector] ",game.region," / 2 ППД + 2 ПВД / ",MAX_UNITS," machines")

# Replays build only the fixed sites and vehicle batches. They have no
# connection to flight callbacks, the score, or the real sortie.
func _assemble(region:int,paint:Array):
    _centres_of_damage.resize(SITES)
    for i in SITES:
        var root:=Node3D.new()
        root.name=("Camp" if i%2 else "Garrison")+str(i+1)
        add_child(root)
        root.position=Lots.LOTS[region][i]
        root.rotation.y=PI*[0,1,.5,1.5][i]
        centers.append(root.position)
        _roots.append(root)
        _blocks.append(Town.new().build(root,i,region,paint[0],paint[1],i%2==1))
        _remaining.append(1)
        _marks.append(-1.)
        hp.append(4)
        _hits.append(0)
    for k in 6:_vehicles.append(Column.batch(self,paint[0],k,SITES if k>=4 else MAX_UNITS))
    for j in MAX_UNITS:
        _health.append([5,4,2][CLASS[j%4]])
        _positions.append(Vector3.ZERO)
        _angles.append(0.)

func title(i:int)->String:
    return ("ПВД " if i%2 else "ППД ")+TITLES[i]

func _eligible()->bool:
    return true

func _load():
    if capacity:
        game.player.store_loss=float([26.,64.,118.][fab])*stock/capacity

func _preview():
    if ground_mode:super()
    else:preview_point=Vector3.INF

func choose(i:int):
    if i<0 or i>=SITES or hp[i]==0:return
    ground_mode=true
    selected=i
    homeward=false
    _select()
    _preview()
    game._say("%s   ·   %d%%   /   ПВО %s"%[title(i),hp[i]*25,"активна" if _health[i*4+2]>0 else "подавлена"])

func switch():
    ground_mode=not ground_mode
    if ground_mode:
        if nearest>=0:choose(nearest)
        else:game._say("Базы разрушены   ·   Осталась техника")
    else:
        _preview()
        game._say("Воздушные цели")

func _patrol(j:int,i:int,n:int):
    # Two parallel lanes joined by half circles. Offset the other vehicle
    # by half a circuit, including at the gates.
    var distance:=fposmod(_clock*(9.25+i*.62)+i*91.+n*HALF+188.,HALF*2.)
    var reverse:=distance>=HALF
    if reverse:distance-=HALF
    var u:=Vector3(distance-188.,.135,6.)
    var angle:=-PI*.5
    if distance>STRAIGHT:
        var turn:=(distance-STRAIGHT)/6.
        u.x=188.+6.*sin(turn)
        u.z=6.*cos(turn)
        angle+=turn
    if reverse:
        u.x=-u.x
        u.z=-u.z
        angle+=PI
    _positions[j]=_roots[i].transform*u
    _angles[j]=angle+_roots[i].rotation.y

func _show(kind:int,j:int,rotation_y:float):
    var tf:=Transform3D(Basis(Y,rotation_y).scaled(Vector3.ONE*1.34),_positions[j])
    var dest:=_vehicles[kind]
    dest.set_instance_transform(_count[kind],tf)
    dest.set_instance_color(_count[kind],PAINT[j>>2])
    _count[kind]+=1

func _move(delta:float,view:=Vector3.INF):
    _clock+=delta
    var player_at:Vector3=game.player.position if view==Vector3.INF else view
    _count.fill(0)
    for i in SITES:
        var draw:=player_at.distance_squared_to(centers[i])<NEAR*NEAR
        if not draw and _clock>0.:continue
        for n in 4:
            var j:=i*4+n
            var k:int=CLASS[n] if _health[j]>0 else 3
            if k==0:_patrol(j,i,n)
            elif k==1:
                _positions[j]=_roots[i].transform*Vector3(26.,.054,-40.)
                _angles[j]=_roots[i].rotation.y+PI
            elif k==2:
                _positions[j]=_roots[i].transform*Vector3(-26.,.06,42.)
                _angles[j]=_roots[i].rotation.y-.25
            if draw:
                _show(k,j,_angles[j])
                if k==1:
                    var v:Vector3=player_at-_positions[j]
                    var aim:=atan2(-v.x,-v.z) if _threat==j else _angles[j]+.49*sin(_clock*.28)
                    _headings[i]=rotate_toward(_headings[i],aim,delta*2.7)
                    _show(4,j,_headings[i])
                    _show(5,j,_clock*1.84+i*.54)
    for k in _vehicles.size():_vehicles[k].visible_instance_count=_count[k]

func tick(dt:float):
    super(dt)
    if game.phase=="end":return
    _refresh-=dt
    if _refresh<=0.:
        _move(.05-_refresh)
        _refresh=.05
    _defense(dt)

func after_win(dt:float):
    # Let the final blast play, but never re-enter scoring, combat or flight.
    _win_time=maxf(0.,_win_time-dt)
    _elapsed+=dt
    _update_sites(game.player.position,dt,false)
    _effects(dt)
    _move(dt)

func _defense(dt:float):
    _scan_in-=dt
    _cool=maxf(0.,_cool-dt)
    if game.phase!="flight" or not game.player.airborne:
        _threat=-1
        _stream=0.
        _exposure=0.
        return
    var here:Vector3=game.player.position
    if _scan_in<=0.:
        _scan_in=.19
        var best:=1180.*1180.
        var id:=-1
        for i in SITES:
            var j:=i*4+2
            if _health[j]<=0 or not _remaining[i]:continue
            var delta:=here.distance_squared_to(_positions[j])
            if delta<best and game.clear_view(_positions[j]+Y*7.,here+Y*1.6):
                id=j
                best=delta
        if id!=_threat:
            _exposure=0.
            _threat=id
            if id>=0:game._say("ПВО   /   "+title(id>>2))
    if _threat<0 or _health[_threat]<=0 or not _remaining[_threat>>2]:
        _stream=0.
        return
    _exposure+=dt
    if _stream>0.:
        _stream=maxf(0.,_stream-dt)
        if _stream==0. and _exposure>2. and _target.distance_to(here)<76. and game.rivals._protected<=0.:
            game.rivals.hit(null,false,here+Y*1.2,_from)
            if game.phase=="flight":game._say("Попадание   /   ПВО")
    elif _exposure>1.5 and _cool<=0.:
        _from=_positions[_threat]+Basis(Y,_headings[_threat>>2])*Vector3(0.,6.05,-3.6)
        _target=here+game.player.velocity*.64
        _cool=4.8
        _stream=.64

func draw_fire(frame,eye:Basis):
    if _stream<=0.:return
    var u:=1.-_stream/.64
    for k in 4:
        var t:=u-k*.045
        if t<0.:break
        var dst:=_target+eye.x*sin(k*2.7)*12.+eye.y*(k-2.)*4.
        frame.line(_from.lerp(dst,maxf(0.,t-.047)),_from.lerp(dst,t),eye.y*.62,Color("ffc165"))

func trace(a:Vector3,b:Vector3,explosive:bool)->bool:
    if game.phase!="flight" or _win_time>0.:return false
    var near:=INF
    var unit:=-1
    var site:=-1
    var spot:=b
    for i in SITES:
        var center:=centers[i]
        if absf(center.x-b.x)>340. or absf(center.z-b.z)>340. or minf(a.y,b.y)>center.y+77.:continue
        var start:=_roots[i].to_local(a)
        var finish:=_roots[i].to_local(b)
        if _remaining[i]:
            for box:AABB in _blocks[i][3]:
                var contact=box.intersects_segment(start,finish)
                if contact==null:continue
                var range2:=start.distance_squared_to(contact)
                if range2>=near:continue
                site=i
                unit=-1
                near=range2
                spot=_roots[i].to_global(contact)
        for n in 4:
            var j:=4*i+n
            if _health[j]==0:continue
            var place:=_positions[j]+Y*1.92
            var closest:=Geometry3D.get_closest_point_to_segment(place,a,b)
            var hit_size:float=RADIUS[CLASS[n]]+(3. if explosive else 0.)
            if closest.distance_squared_to(place)>hit_size*hit_size:continue
            var d:=closest.distance_squared_to(a)
            if d>=near:continue
            site=i
            near=d
            spot=closest
            unit=j
        if explosive and site<0 and _remaining[i] and finish.y<1. and absf(finish.x)<233. and absf(finish.z)<169.:
            site=i
    if site<0:return false
    if unit>=0:
        _strike(unit,5 if explosive else 1)
    else:
        _hits[site]+=6 if explosive else 1
        if _hits[site]>=12:
            _hits[site]-=12
            _damage(site,1,spot)
    game.pulses.hit_flash=.22
    game.pulses.spark(spot,explosive)
    if explosive and (unit<0 or _health[unit]>0):game.air_effects.burst(spot,Vector3.ZERO,site)
    return true

func _strike(index:int,loss:int):
    if _health[index]<=0:return
    _health[index]=maxi(0,_health[index]-loss)
    if _health[index]>0:return
    game.air_effects.burst(_positions[index]+Y*1.52,Vector3.ZERO,index)
    kills+=1
    var body:String=NAMES[CLASS[index%4]]
    var logbook=game.sortie.live.logbook
    logbook.add(body+" · "+title(index>>2)+" · уничтожено",logbook.FIELD)
    if kills%3==0:_point(body+"   ·   3/3")
    else:game._say("%s   ·   %d/3 до очка"%[body,kills%3])

func _point(reason:String):
    if _win_time>0.:return
    game.score+=1
    contribution+=1
    game._say(reason+"   +1")
    if game.score>=5:
        _win_time=2.35
        game._finish("Победа   /   Воздушное превосходство",true)

func _damage(site:int,amount:int,spot:Vector3)->int:
    if not _remaining[site]:return -1
    hp[site]=maxi(0,hp[site]-amount)
    var local:=_roots[site].to_local(spot)
    _centres_of_damage[site]=local
    _blocks[site][4].set_shader_parameter("event_at",Vector2(local.x,local.z))
    _show_damage(site,false)
    if hp[site]>0:
        game._say("%s   ·   Осталось %d%%"%[title(site),hp[site]*25])
        return -1
    _remaining[site]=0
    cleared+=1
    if selected==site:selected=-1
    var logbook=game.sortie.live.logbook
    logbook.add(title(site)+" · база разрушена",logbook.FIELD)
    _point(title(site))
    return site

func _animate(f,dt:float)->bool:
    if not f.advance(dt):return false
    var p:Vector3=f.end
    f.piece.hide()
    var down:=-1
    var hit:=false
    var radius:float=[72.,97.,168.][fab]
    for j in MAX_UNITS:
        if _health[j]>0 and _positions[j].distance_squared_to(p)<=radius*radius:
            _strike(j,10)
            hit=true
    for i in SITES:
        var local:=_roots[i].to_local(p)
        if _remaining[i] and absf(local.x)<=240. and absf(local.z)<=175.:
            down=_damage(i,Plan.DAMAGE[fab],p)
            hit=true
            break
    if not hit:game._say("Мимо   ·   %s ×%d"%[Plan.FAB[fab],stock])
    if _clouds.size()>=EFFECT_CAP:_clouds.pop_front()
    _clouds.append([p,0.,down,stock*.136])
    _bursts+=1
    game.sound.cue("blast",clampf(700./maxf(1.,game.player.position.distance_to(p)),.17,1.),[1.12,.94,.71][fab])
    return true

func _hud():
    var h=game.hud
    if not is_instance_valid(h) or not is_visible_in_tree() or not h.visible or game.paused or game.phase not in ["runway","flight"]:return
    var active:=_threat>=0 and _health[_threat]>0 and _remaining[_threat>>2]==1
    if not ground_mode and not active and _falls.is_empty():return
    _busy.clear()
    if ground_mode or not _falls.is_empty():super()
    if not game.player.airborne:return
    var site:=nearest if ground_mode else _threat>>2
    if site<0:return
    var cam:Camera3D=game.camera
    var color:Color=h.GOLD
    for index in [2,0,1,3]:
        var j:int=4*site+index
        if not _health[j] or (not ground_mode and index!=2):continue
        var p:=_positions[j]+Y*4
        if p.distance_to(game.player.position)>2200. or cam.is_position_behind(p):continue
        var xy:=cam.unproject_position(p)
        var rect:=Rect2(xy-Vector2(39.,33.),Vector2(78.,44.))
        if not h._area.encloses(rect) or not h._clear_label(rect):continue
        var blocked:=false
        for box in _busy:
            if box.intersects(rect):
                blocked=true
                break
        if blocked:continue
        _busy.append(rect)
        var tone:Color=h.HOT if index==2 and active else color
        h.draw_arc(xy,8.,0.,TAU,16,tone,1.6,true)
        h._caption(NAMES[CLASS[index]],xy-Vector2(0,21.),14.,tone,78.,true)
