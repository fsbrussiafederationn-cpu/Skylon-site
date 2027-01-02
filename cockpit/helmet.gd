extends RefCounted
## The head cue is drawn in the same viewport as the instruments. The
## projection uses a recent observation, never a world-space enemy query.
const Types=preload("res://cockpit/types.gd")
const MAX_MARKS:=4
const SHADE:=Color(.03,.095,.105,.76)
const FOE:=Color("ffcc83")
const FRIEND:=Color("91cfff")
var marks:Array[Vector2]=[]
var targets:Array[Node3D]=[]
var count:=0
var chosen:=-1

func _init():
    marks.resize(MAX_MARKS)
    targets.resize(MAX_MARKS)

static func enabled(g,ops)->bool:
    return ops!=null and ops.cfg.visor>0 and ops.vehicle in Types.COMBINER and not ops.health._jammed and ops.crew.step==3 and g.distance_mode<=2 and not (g.comet_view and g.comet_view.live)

func collect(g,ops,canvas:Vector2):
    count=0
    chosen=-1
    if not enabled(g,ops) or not g.traffic or not ops.sensors.sampled:return
    var bounds:=canvas*.5
    var reach:=canvas.y*.297
    var focus:Node3D=g.focus_ring.current if g.focus_ring else null
    var frame:Vector2=canvas/Vector2(g.camera.get_viewport().size)
    var order:float=INF
    # Always process the selected track first, even in a dense furball.
    for i in range(-1,g.traffic.bots.size()):
        var other:Node3D=focus if i<0 else g.traffic.bots[i]
        if (other==focus and i>=0) or not is_instance_valid(other):continue
        if not other.visible or other.get_meta("round_hp",0)<=0:continue
        var sample=ops.sensors.read(other)
        if not sample or sample.age>0. or not (sample.optical or (sample.return_seen and ops.health.radar_on())):continue
        var local:Vector3=g.camera.to_local(sample.at)
        if local.z>=-.2:continue
        var where:Vector2=g.camera.unproject_position(sample.at)*frame
        var offset:=where.distance_to(bounds)
        if offset>reach:continue
        var clear:=true
        for k in count:
            if where.distance_squared_to(marks[k])<32.*32.:
                clear=false
                break
        if not clear:continue
        if i<0:
            chosen=count
            order=-1.
        elif offset<order and other.get_meta("team",1)!=0:
            chosen=count
            order=offset
        marks[count]=where
        targets[count]=other
        count+=1
        if count==MAX_MARKS:break

func _line(h,a:Vector2,b:Vector2,ink:Color):
    h.draw_line(a,b,SHADE,3.,true)
    h.draw_line(a,b,ink,1.35,true)

func paint(h,ops):
    var g=h.game
    collect(g,ops,h.size)
    if not enabled(g,ops) or ops.eyes.twin:return
    var tint:=Color(Types.INK[ops.vehicle])
    var center:Vector2=h.size*.5
    for side in 2:
        var a:=side*PI-.7
        h.draw_arc(center,24.,a,a+1.4,18,SHADE,3.,true)
        h.draw_arc(center,24.,a,a+1.4,18,tint,1.4,true)
    if g.looking.length()>.19 and g.distance_mode==2:
        var f:Vector3=g.camera.global_basis.z
        var bearing:=posmod(roundi(rad_to_deg(atan2(-f.x,f.z))),360)
        h._text("ВЗГ  %03d°"%bearing,center-Vector2(0,43.),14,tint)
    for k in count:
        var active:=chosen==k
        var at:=marks[k]
        var team:=int(targets[k].get_meta("team",1))
        var ink:=FRIEND if team==0 else FOE if active else tint
        var r:=14. if active else 9.
        if active and at.distance_squared_to(center)<18.*18.:r=30.
        for s:float in [-1.,1.]:
            var a:=at+Vector2(r*s,-r*.52)
            var b:=at+Vector2(r*s,r*.52)
            _line(h,a,b,ink)
            _line(h,a,a-Vector2(s*5.,0.),ink)
            _line(h,b,b-Vector2(s*5.,0.),ink)
        if team==0:_line(h,at-Vector2(4.,r),at+Vector2(4.,-r),ink)
