extends SubViewport
## Independent inspection light and hull. Only redraw when an event changes
## or while the pilot drags the model. Never touch the live aircraft.
const Model=preload("res://planes/aircraft.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Finish=preload("res://sortie/finish.gd")
const Kit=preload("res://cockpit/shell.gd")
const Panels=preload("res://sortie/spars.gd")
const LINK:=[-1,-1,-1,-1,1,1,1,3,5,5,-1,-1,0,1,2,4]
var display
var parts=Finish.new()
var camera:=Camera3D.new()
var affected:MeshInstance3D
var vehicle:=-1
var highlight:=-1
var target:=Vector3.ZERO
var angle:=Vector2(-1.06,.782)
var zoom:=1.
var event:Dictionary={}
var center:=Vector3.ZERO
var distance:=0.

func _ready():
    world_3d=World3D.new()
    transparent_bg=true
    gui_disable_input=true
    render_target_update_mode=SubViewport.UPDATE_DISABLED
    handle_input_locally=false
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.near=.1
    camera.far=240.
    add_child(camera)
    camera.make_current()

func resize_to(rect:Vector2):
    size=Vector2i((rect*minf(1.45,986./rect.x)).round())
    if vehicle>=0:pose()

func show_event(e:Dictionary):
    event=e
    var i:int=e.airframe
    if i!=vehicle:
        if is_instance_valid(display):
            parts.close()
            display.free()
        vehicle=i
        display=Model.new()
        add_child(display)
        display.setup(i)
        display.set_flying(true)
        display.animate(.01,.0)
        parts.xray(display)
        center=Vector3.UP*(Fleet.HEIGHT[i]*.445)
        distance=maxf(Fleet.SPAN[i],Fleet.LENGTH[i])
    highlight=e.section
    _mark()
    pose()

func _mark():
    if is_instance_valid(affected):affected.free()
    var slot:int=LINK[highlight] if highlight>=0 and highlight<LINK.size() else -1
    for i in parts.modules.size():
        parts.modules[i].material_override.set_shader_parameter("selected",slot==i)
    target=parts.anchors[slot] if slot>=0 else center
    if highlight<0:return
    var kit=Kit.new()
    var side:=1. if highlight%2 else -1.
    var wing:float=Fleet.SPAN[vehicle]*.5
    var length:float=Fleet.LENGTH[vehicle]
    var u:=clampf(length*.05,.48,1.3)
    var at:Vector3=event.point
    var precise:=at.is_finite() and at.length_squared()>.01 and at.length()<distance
    var span:=wing if not Fleet.rotor(vehicle) else 2.95
    if highlight<6:
        # Draw one structural member with its adjacent ribs instead of a
        # floating decoration. Position is calibrated to the actual hit.
        var ratio:=.84 if highlight<2 else .515 if highlight<4 else .61
        var mid:=at if precise else center+Vector3(span*ratio*side,0.,length*(.19 if highlight<2 else .102))
        var rib:=Vector3(side*.16*span,0.,length*.051 if Fleet.jet(vehicle) else 0.)
        var width:=.082*u
        kit.beam(mid-rib,mid+rib,width*2.7,width*2.,Color.WHITE)
        for k in range(-2,3):
            var p:=mid+rib*k*.43
            kit.beam(p-Vector3.BACK*u*.48,p+Vector3.BACK*u*.46,width,width,Color(.74,.74,.74))
        target=mid
    elif highlight==Panels.FIN:
        target=at if precise else center+Vector3.BACK*(length*.346)
        var arm:=Vector3.RIGHT*wing*.29
        kit.beam(target-arm,target+arm,.16*u,.27*u,Color.WHITE)
        kit.beam(target,target+Vector3.UP*1.6*u,.18*u,.15*u,Color.WHITE)
    elif highlight==Panels.DISH:
        target=center+Vector3.FORWARD*(length*.353)
        kit.tube(target,target+Vector3.FORWARD*.11*u,.48*u,.45*u,Color.WHITE,16)
        kit.beam(target,target+Vector3.FORWARD*.48*u,.07*u,.07*u,Color.WHITE)
    elif highlight==Panels.LEG:
        target=at if precise else center-Vector3.UP*u
        for direction:float in [-1.,1.]:
            var down:=target+Vector3(direction*.16,-.95,.36)*u
            kit.beam(target,down,.095*u,.095*u,Color.WHITE)
            kit.tube(down,down+Vector3.RIGHT*direction*.12*u,.22*u,.22*u,Color(.6,.6,.6),12)
    elif highlight in [8,9] and Panels.twin(vehicle):target.x=side*absf(target.x)
    if precise:target=at
    kit.ellipsoid(target,Vector3.ONE*.142*u,Color.WHITE,Basis.IDENTITY,8)
    var mat:=ShaderMaterial.new()
    mat.shader=Finish.STUDY
    mat.set_shader_parameter("selected",true)
    affected=kit.finished(display,"Hit",mat)

func pose():
    var basis:=Basis(Vector3.UP,angle.x)*Basis(Vector3.RIGHT,-angle.y)
    camera.transform=Transform3D(basis,center+basis.z*distance*1.6)
    var ratio:=float(size.x)/maxf(1.,size.y)
    var span:float=Fleet.SPAN[vehicle]
    var length:float=Fleet.LENGTH[vehicle]
    var across:=maxf(absf(basis.x.x)*span,absf(basis.x.z)*length)
    var down:float=maxf(absf(basis.y.x)*span,absf(basis.y.z)*length)+absf(basis.y.y)*Fleet.HEIGHT[vehicle]*.65
    camera.size=maxf(across/ratio,down)*1.24/zoom
    render_target_update_mode=SubViewport.UPDATE_ONCE

func slide(delta:Vector2):
    angle.x=wrapf(angle.x+delta.x*.009,-PI,PI)
    angle.y=clampf(angle.y+delta.y*.008,-1.46,1.46)
    pose()

func spot()->Vector2:
    var local:Vector3=camera.transform.affine_inverse()*target
    return Vector2(.5,.5)+Vector2(local.x*size.y/size.x,-local.y)/camera.size
