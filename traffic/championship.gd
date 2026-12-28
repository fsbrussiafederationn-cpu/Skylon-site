extends Node3D
## Single-player alpine championship. Each opponent owns a timed spline and
## sector splits. Rub-through is avoided by anticipatory side and height bias.
const Pilot=preload("res://flight/player.gd")
const Library=preload("res://traffic/library.gd")
const Names:=["Ладога","Ветер","Рысь","Сапсан"]
const Styles:=["Точность","Ровный темп","Риск","Спринт"]
const Schedule:=[2,1,5,0]
const Payout:=[12,9,6,4,2]
const Model=preload("res://planes/aircraft.gd")
var g
var prefs:Dictionary
var circuit
var event:=0 # 0 time trial, 1 mass, 2 staggered, 3 duel
var elapsed:=0.
var delay:=0.
var penalty:=0.
var before_gate:=0.
var last_gate:=0
var announce:=""
var announce_time:=0.
var rivals:Array=[]
var competitors:Array=[]
var recorded:Array=[]
var personal:Array=[]
var _ghost
var _head:=0
var _next:=0.
var _player_v:=Vector3.ZERO
var _player_stamp:=0.
var _line_up:=Vector3.ZERO
var _normal_view:=Transform3D.IDENTITY

class Rival:
    var node:Node3D
    var number:int
    var lane:float
    var points:Array[Vector3]=[]
    var times:Array[float]=[]
    var slips:Array[float]=[]
    var offset:=0.
    var horizon:=0.
    var current:=0
    var side:=Vector3.ZERO
    var drift:=Vector3.ZERO
    var tier:=0.
    var bank:=0.
    var finish:=0.
    var takeoff:=0.

    func plan(t,kind:int,id:int,format:int,seed_value:int):
        var rng:=RandomNumberGenerator.new()
        rng.seed=seed_value+id*131+t.course_id*79
        number=id
        lane=[-.71,.71,-.36,.36][id]
        if format==2:offset=[-2.8,-1.4,1.4,2.8][id]
        var start_side:Vector3=t.normals[0].cross(Vector3.UP)
        points.append(t.start_pos+start_side*lane*t.radius)
        times.append(offset)
        slips.append(0.)
        tier=float([1.23,1.125,1.025,.965][id])
        var caution:float=[.17,.23,.49,.42][id]
        var radius:float=t.radius
        var distance:=0.
        var mistakes:=0
        for i in t.total:
            var ahead:Vector3=t.normals[i]
            var across:=ahead.cross(Vector3.UP)
            var lean:=lane*.81+rng.randf_range(-.055,.055)
            var h:float=float([-1,1,1,-1][id])*radius*.17
            var point:Vector3=t.centers[i]+across*radius*lean+Vector3.UP*h
            points.append(point)
            if i>0:distance+=point.distance_to(points[i])
        takeoff=points[0].distance_to(points[1])/(Pilot.start_speed(kind)+3.-tier)
        times.append(offset+takeoff)
        var base:float=t.GOLD_SECONDS[t.course_id][kind]*tier
        for i in range(1,t.total):
            var bend:float=1.-t.normals[i].dot(t.normals[i-1])
            var spice:=rng.randf()
            var slip:=i>=2 and mistakes<2 and (spice<caution*(.32+bend*3.) or (id==2 and i==3 and mistakes==0))
            if slip:mistakes+=1
            var slow:float=(.19+.23*spice) if slip else 0.
            var drag:float=1.+slow+bend*(1.-caution)*.71+rng.randf_range(-.025,.025)
            times.append(times.back()+base*drag*points[i+1].distance_to(points[i])/distance)
            slips.append((80.+100.*spice)*signf(lane) if slip else 0.)
        finish=times.back()-times[1]
        var excess:Vector3=(points.back()-points[points.size()-2]).normalized()*1400.
        points.append(points.back()+excess)
        times.append(times.back()+4.9)
        slips.append(0.)

    func sample(time:float)->Vector3:
        if time<=times[0]:
            return points[0]+(points[1]-points[0])*((time-times[0])/takeoff)
        var j:=clampi(current,0,times.size()-2)
        while j>0 and times[j]>time:j-=1
        while j<times.size()-2 and times[j+1]<time:j+=1
        var a:=points[j]
        var b:=points[j+1]
        var t:=clampf(inverse_lerp(times[j],times[j+1],time),0.,1.)
        var length:=a.distance_to(b)
        var in_dir:=(b-points[maxi(0,j-1)]).normalized()
        var out_dir:=(points[mini(points.size()-1,j+2)]-a).normalized()
        var point:=a.bezier_interpolate(a+in_dir*length*.33,b-out_dir*length*.33,b,t)
        if slips[j]!=0.:
            var swing:=sin(t*PI)
            point+=(b-a).normalized().cross(Vector3.UP)*slips[j]*swing*swing
        return point

    func tick(t:float,dt:float,p,others:Array):
        while current<times.size()-2 and t>=times[current+1]:current+=1
        var pos:=sample(t)
        var v:=sample(t+.08)-pos
        var ahead:=v.normalized()
        if ahead.length_squared()<.1:
            node.hide()
            return
        var right:=ahead.cross(Vector3.UP).normalized()
        var future:=sample(t+.32)
        var nudge:=Vector3.ZERO
        var player_dist:Vector3=future-p.position-p.velocity*.32
        if player_dist.length_squared()<58.*58.:
            var sign_x:=1. if player_dist.dot(right)>=0 else -1.
            nudge+=right*sign_x*maxf(0.,58.-player_dist.length())+Vector3.UP*float(12-8*number)
        for o in others:
            if o==self:continue
            var diff:Vector3=future-o.sample(t+.32)
            if diff.length_squared()<49.*49.:
                var weight:=49.-diff.length()
                nudge+=right*signf(lane-o.lane)*weight+Vector3.UP*signf(float(number-o.number))*weight*.45
        drift=drift.lerp(nudge,1.-exp(-dt*5.7))
        pos+=drift
        var delta:Vector3=pos-p.position
        if delta.length_squared()<21.*21.:
            pos=p.position+delta.normalized()*21. if delta.length()>.02 else p.position+right*signf(lane)*21.
        for o in others:
            if o==self or o.number>=number:continue
            var pair:Vector3=pos-o.node.position
            if pair.length_squared()<21.*21.:
                pos=o.node.position+pair.normalized()*21. if pair.length()>.02 else o.node.position+Vector3.UP*21.
        var aim:Vector3=sample(t+.55)-sample(t+.32)
        var roll:=clampf(4.2*aim.normalized().dot(right)+.003*drift.dot(right),-1.08,1.08)
        bank=lerpf(bank,roll,1.-exp(-dt*5.))
        var basis:=Basis.looking_at(ahead,Vector3.UP)*Basis(Vector3.FORWARD,bank)
        node.transform=Transform3D(basis,pos)

static func ranks(options:Dictionary)->Array:
    var ids:=[0,1,2,3,4]
    var points:Array=options.get("points",[0,0,0,0,0])
    ids.sort_custom(func(a,b):return points[a]>points[b] or (points[a]==points[b] and a>b))
    return ids

static func neighbor(options:Dictionary)->int:
    var table:=ranks(options)
    var rank:=table.find(4)
    if rank==0:return table[1]
    if rank==4:return table[3]
    var p:Array=options.points
    if p[table[rank-1]]-p[4]<=p[4]-p[table[rank+1]]:return table[rank-1]
    return table[rank+1]

func setup(game,settings:Dictionary,format:int):
    g=game
    circuit=g.trial
    prefs=settings
    event=format
    if prefs.get("ghost",true):
        personal=Library.best(g.course,g.kind,g.course_times()[g.kind])
        if not personal.is_empty():
            _ghost=Model.new()
            add_child(_ghost)
            _ghost.setup(g.kind,true)
            _ghost.name="RecordedBest"
            for piece in _ghost.find_children("*","MeshInstance3D",true,false):
                var tint:=StandardMaterial3D.new()
                tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
                tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
                tint.albedo_color=Color(.19,1.,.86,.49)
                piece.material_override=tint
            _ghost.hide()
    if event==0:return
    var seed_value:=int(prefs.get("season",1))*1117+int(prefs.get("round",0))*119
    for i in 4:
        if event==3 and i!=neighbor(prefs):continue
        var bot:=Rival.new()
        bot.plan(circuit,g.kind,i,event,seed_value)
        bot.node=Model.new()
        add_child(bot.node)
        bot.node.setup(g.kind,true)
        bot.node.set_meta("callsign",Names[i])
        competitors.append(bot.node)
        rivals.append(bot)
    circuit.set_meta("opponents",competitors)
    for bot in rivals:
        bot.tick(0.,0.,g.player,rivals)
        bot.node.reset_physics_interpolation()
    delay=3.
    _normal_view=g.camera.transform
    _grid_camera()
    _line_up=circuit.normals[-1].cross(Vector3.UP)
    g._say("До старта не меняй тягу")
    _grandstand()

func _grandstand():
    # Build three tiers and a fabric roof beside the finish, on solid terrain.
    var site:Vector3=circuit.centers[-1]+_line_up*(circuit.radius+85.)
    site.y=g._ground(site)
    var pose:=Basis.looking_at(circuit.normals[-1],Vector3.UP)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var box:=BoxMesh.new()
    var faces:=box.get_faces()
    var details:=[]
    for i in 5:
        details.append([Vector3(i*5.,i*1.6,0.),Vector3(5.,4.+i*3.2,110.),Color("c4bcb0")])
        details.append([Vector3(i*5.,2.2+i*3.2,0.),Vector3(4.,.55,108.),Color("526d93")])
    for i in 5:
        details.append([Vector3(22.,11.,(i-2)*26.),Vector3(1.,27.,1.),Color("344665")])
    details.append([Vector3(11.,24.6,0.),Vector3(32.,1.4,116.),Color("dee5dc")])
    details.append([Vector3(-5.,24.2,0.),Vector3(1.,2.3,116.),Color("e27b36")])
    var near:Vector3=site
    for row in details:
        for v in faces:
            st.set_color(row[2])
            st.add_vertex(row[0]+v*row[1])
    st.generate_normals()
    var shell:=MeshInstance3D.new()
    shell.mesh=st.commit()
    shell.name="Grandstand"
    var material:=StandardMaterial3D.new()
    material.vertex_color_use_as_albedo=true
    shell.material_override=material
    g.world.add_child(shell)
    shell.transform=Transform3D(pose,site)
    circuit.set_meta("grandstand",near+pose*Vector3(4.,19.,12.))

func _grid_camera():
    if g.distance_mode!=0:return
    var blend:=smoothstep(.0,.58,delay)
    var player=g.player
    var stand:Vector3=player.position+player.basis*Vector3(10.,circuit.radius*.42,circuit.radius*1.3+110.)
    stand.y=maxf(stand.y,g._ground(stand)+4.)
    var wide:=Transform3D(Basis.looking_at(player.position-stand,Vector3.UP),stand)
    g.camera.transform=_normal_view.interpolate_with(wide,blend)

func hold(dt:float)->bool:
    if delay<=0.:return false
    if penalty==0. and (absf(g.throttle-.47)>.035 or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_S)):
        penalty=2.
        g.sound.cue("warning")
    var was:=ceili(delay)
    delay=maxf(0.,delay-dt)
    _grid_camera()
    if was!=ceili(delay):g.sound.cue("click" if delay>0. else "start")
    if delay==0.:g._say("Фальстарт    +2 с" if penalty>0. else "Старт")
    return true

func _trace():
    if circuit.passed==0:return
    var t:float=circuit.elapsed
    if recorded.is_empty():
        recorded.append([0.,g.player.transform])
        _next=.1
    elif t>=_next and recorded.size()<16000:
        recorded.append([t,g.player.transform])
        _next=t+.1
    if not _ghost:return
    if is_instance_valid(circuit._line):circuit._line.hide()
    while _head<personal.size()-1 and personal[_head+1][0]<t:_head+=1
    if _head>=personal.size()-1:
        _ghost.hide()
        return
    var a:Array=personal[_head]
    var b:Array=personal[_head+1]
    var alpha:=clampf(inverse_lerp(a[0],b[0],t),0.,1.)
    var here:Transform3D=a[1].interpolate_with(b[1],alpha)
    _ghost.transform=here
    _ghost.visible=here.origin.distance_squared_to(g.player.position)>26.*26.

func tick(dt:float):
    _trace()
    if event==0:return
    elapsed+=dt
    announce_time=maxf(0.,announce_time-dt)
    for pilot in rivals:pilot.tick(elapsed,dt,g.player,rivals)
    if last_gate!=circuit.passed:
        last_gate=circuit.passed
        if last_gate==1:before_gate=elapsed-circuit.elapsed
        _player_stamp=circuit.elapsed+penalty
        if event==1:_player_stamp+=before_gate
        var nearest:float=INF
        var rival:=""
        for pilot in rivals:
            var split:float=pilot.times[last_gate]-(0. if event==1 else pilot.times[1])
            var margin:float=_player_stamp-split
            if absf(margin)<absf(nearest):
                nearest=margin
                rival=Names[pilot.number]
        announce="Створ %d   /   %s    %+.2f с"%[last_gate,rival,nearest]
        announce_time=2.8

func finish(win:bool):
    if not win or not circuit.done:return
    var best:float=g.course_times()[g.kind]
    if (best<=0. or circuit.elapsed<best) and not recorded.is_empty() and recorded.size()<16000:
        if circuit.elapsed>recorded.back()[0]+.00001:recorded.append([circuit.elapsed,g.player.transform])
        Library.put_best(g.course,g.kind,recorded)
    if event==0:return
    var my_time:float=circuit.elapsed+penalty+(before_gate if event==1 else 0.)
    var result:=[[4,my_time]]
    var margin:=INF
    var table:Dictionary={4:circuit.splits.duplicate()}
    for rival in rivals:
        var time:float=rival.finish+(rival.takeoff if event==1 else 0.)
        result.append([rival.number,time])
        var times:=[]
        for i in circuit.total:
            times.append(rival.times[i+1]-rival.times[1])
        table[rival.number]=times
        if absf(rival.times[circuit.total]-(before_gate+circuit.elapsed))<absf(margin):
            margin=rival.times[circuit.total]-(before_gate+circuit.elapsed)
    result.sort_custom(func(a,b):return a[1]<b[1])
    var place:=1
    var points:Array=prefs.get("points",[0,0,0,0,0])
    for i in result.size():
        var id:int=result[i][0]
        if id==4:place=i+1
        if event!=3:points[id]+=Payout[i]
    if event!=3:
        prefs.points=points
        prefs.round=int(prefs.get("round",0))+1
        if prefs.round==Schedule.size():
            prefs.podium=ranks(prefs)
            if prefs.podium[0]==4:prefs.cups=int(prefs.get("cups",0))+1
    prefs.results=result
    prefs.table=table
    prefs.penalty=penalty
    prefs.last_mode=event
    g.reason="%s   /   %d место   •   %.2f с%s"%["Дуэль" if event==3 else "Кубок долины",place,my_time,"   + штраф" if penalty>0. else ""]
    if absf(margin)<1.8:call_deferred("_photo_finish",margin)

func _photo_finish(margin:float):
    if not is_inside_tree() or g.phase!="end" or g.starting or not is_instance_valid(g.screen) or is_instance_valid(g.screen.editor):return
    g.screen._click("replay")
    var replay=g.screen.editor
    if not is_instance_valid(replay):return
    replay.freeze_frame(circuit.get_meta("grandstand"),margin)

func draw(h):
    if event==0:return
    var a:Rect2=h._area
    if delay>0. or elapsed<.55:
        var center:=a.get_center()+Vector2(0.,-139.)
        h._plate(Rect2(center-Vector2(156.,56.),Vector2(312.,112.)))
        for i in 3:
            h.draw_circle(center+Vector2((i-1)*60.,-17.),18.,Color("7dd288") if delay==0. else Color("ff4b37") if delay<=3.-i else Color("4a2929"))
        h._text("Фальстарт    +2 с" if penalty>0. else ("Старт" if delay<=0. else "Старт через %d"%ceili(delay)),center+Vector2(0,27),20,h.GOLD)
        return
    var place:=1
    var progress:float=circuit.passed
    for rival in rivals:
        if rival.current>progress or (rival.current==progress and circuit.target.distance_to(rival.node.position)<circuit.target.distance_to(g.player.position)):place+=1
    var text:String=announce if announce_time>0. else "%s  /  %d из %d"%[["","Массовый старт","На трассе","Дуэль"][event],place,rivals.size()+1]
    var anchor:Vector2=a.position+Vector2(132.,274.)
    h._plate(Rect2(anchor-Vector2(127.,20.),Vector2(254.,40.)))
    h._text(text,anchor,16,h.GOLD)
