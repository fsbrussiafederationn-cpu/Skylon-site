extends Node3D
## Six original game aircraft, built once in length-normalized coordinates.
## Paint and panel breaks are geometry/vertex colours, with one surface per hinge.
const Batch=preload("res://cockpit/shell.gd")
const SPAN=[18.2,12.8,6.9,11.6,9.8,14.8]
const LENGTH=[12.4,8.6,6.2,8.1,7.3,10.1]
const AXIS_Y=[.196,.203,.196,.183,.209,.204]
const RADIUS=[.082,.071,.074,.078,.073,.065]
const CHORD=[.202,.215,.223,.201,.205,.194]
const TIP_RATIO=[.86,.75,.72,.76,.91,.52]
const DIHEDRAL=[.016,.031,.009,.023,.024,.062]
const LIVERIES=[
    ["d9d4c6","135790","fc6d20"],
    ["e9a716","222835","ffebbf"],
    ["c92030","e7e1d6","1b2944"],
    ["d34e1e","dad8d4","263e5a"],
    ["206048","dcb164","f6ecce"],
    ["19365c","cb8926","ffedb8"]
]
const X=Vector3.RIGHT
const Y=Vector3.UP
const Z=Vector3.BACK
const BLACK=Color("181d27")
const RUBBER=Color("242730")
const IRON=Color("4b5260")
const ALLOY=Color("bcc7cf")
const LENS=Color("4d809f")
const GLASS=Color("223648")
const RED=Color("ff3030")
const GREEN=Color("3afeac")

var variant:int
var body:Color
var trim:Color
var accent:Color
var h:float
var r:float
var b:float
var length_m:float
var body_node:Node3D
var hub:Vector3
var speed:=0.
var _angle:=0.
var _wheel_angle:=0.
var _tail_angle:=0.
var panel_flaps:=Vector2(-1.,-1.)
var aileron_hold:=Vector2(2.,2.)
var _flaps:=0.
var _pose_received:=false
var _links:Dictionary={}
var _finish:StandardMaterial3D
var _airframe:Batch
var _panes:Batch
var _wheel_y:float
var _axle_z:float
var _tail_wheel_y:float
var _rest_angle:float
var _tail_radius:float
var _foil:float
static var _cache:Dictionary={}

func setup(id:int):
    variant=clampi(id-5,0,5)
    var colors:Array=LIVERIES[variant]
    accent=Color(colors[2])
    h=AXIS_Y[variant]
    r=RADIUS[variant]
    length_m=LENGTH[variant]
    b=SPAN[variant]/(2.*length_m)
    _wheel_y=[.036,.045,.042,.053,.048,.045][variant]
    _axle_z=.069 if variant==3 else -.193 if variant!=5 else -.143
    _tail_radius=.019 if variant!=3 else .039
    _tail_wheel_y=.108 if variant!=3 else _tail_radius
    # Rest on both tyres, accounting for differing radii.
    var wheelbase:=Vector2(.385-_axle_z,_tail_wheel_y-_wheel_y)
    _rest_angle=0. if variant==3 else wheelbase.angle()+asin((_wheel_y-_tail_radius)/wheelbase.length())
    hub=Vector3(0.,h,-.464)
    _foil=CHORD[variant]
    _pose_received=false
    _flaps=0.
    speed=0.
    _angle=.25
    _wheel_angle=0.
    _tail_angle=0.
    _assemble(Color(colors[0]),Color(colors[1]),true)
    _stance(_rest_angle)
    _hinge("Propeller",hub,Z,_angle)

func custom_paint(base:Color,secondary:Color):
    if base==body and secondary==trim:return
    var colors:Array=LIVERIES[variant]
    _assemble(base,secondary,base==Color(colors[0]) and secondary==Color(colors[1]))

func _assemble(main:Color,second:Color,stock:bool):
    var last:=Basis.IDENTITY
    var shift:=Vector3.ZERO
    if is_instance_valid(body_node):
        last=body_node.basis
        shift=body_node.position
        body_node.free()
    _links.clear()
    body=main
    trim=second
    body_node=Node3D.new()
    body_node.name="PropAirframe"
    body_node.basis=last
    body_node.position=shift
    add_child(body_node)
    if stock and _cache.has(variant):
        var saved:Dictionary=_cache[variant]
        for key in saved:
            var obj:=MeshInstance3D.new()
            obj.name=key
            obj.mesh=saved[key]
            _links[key]=obj
            body_node.add_child(obj)
        return
    _finish=StandardMaterial3D.new()
    _finish.vertex_color_use_as_albedo=true
    _finish.vertex_color_is_srgb=true
    _finish.roughness=.44
    _finish.metallic=.11
    _finish.cull_mode=BaseMaterial3D.CULL_DISABLED
    _airframe=Batch.new()
    _panes=Batch.new()
    _hull()
    _motor()
    _wings()
    _tail()
    _gear()
    _cabin()
    _batch(_airframe,"Body")
    if _panes.v.size()>0:
        var polished:=_finish.duplicate() as StandardMaterial3D
        polished.roughness=.18
        polished.metallic=.38
        _batch(_panes,"Glazing",polished)
    if stock:
        var saved:Dictionary={}
        for key in _links:saved[key]=_links[key].mesh
        _cache[variant]=saved
    _airframe=null
    _panes=null

func _batch(mesh:Batch,title:String,mat:Material=null):
    for i in mesh.v.size():mesh.v[i]*=length_m
    var obj:=mesh.finished(body_node,title,_finish if not mat else mat)
    obj.material_override=null
    obj.mesh.surface_set_material(0,_finish if not mat else mat)
    obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    _links[title]=obj

func _hinge(key:String,pivot:Vector3,axis:Vector3,a:float):
    var rotation_at:=Basis(axis,a)
    var point:=pivot*length_m
    _links[key].transform=Transform3D(rotation_at,point-rotation_at*point)

func _stance(a:float):
    body_node.rotation.x=a
    var axle:=Vector3(0.,_wheel_y,_axle_z)*length_m
    body_node.position=axle-body_node.basis*axle
    roll_wheels(0.)

func ground_pose(speed_mps:float,airborne:bool,pitch:float):
    _pose_received=true
    _stance(0. if airborne else maxf(0.,_rest_angle*(1.-smoothstep(2.,24.,speed_mps))-maxf(pitch,0.)))

const Tyres=preload("res://planes/tyres.gd")
func roll_wheels(distance_m:float,dt:=0.):
    _wheel_angle=fmod(_wheel_angle-Tyres.angle(distance_m,_wheel_y*length_m,dt),TAU)
    _tail_angle=fmod(_tail_angle-Tyres.angle(distance_m,_tail_radius*length_m,dt),TAU)
    _hinge("Wheels",Vector3(0.,_wheel_y,_axle_z),X,_wheel_angle-body_node.rotation.x)
    _hinge("SmallWheel",Vector3(0.,_tail_wheel_y,-.335 if variant==3 else .385),X,_tail_angle-body_node.rotation.x)

func set_flaps(deployment:float):
    _flaps=clampf(deployment,0.,1.)

func animate(dt:float,running:bool,power:float,pitch:float,roll:float,yaw:float):
    if _links.is_empty():return
    if not _pose_received and running:_stance(0.)
    var rpm:float=[25.,31.,40.,28.,21.,37.][variant]
    speed=move_toward(speed,7.5+rpm*clampf(power,0.,1.) if running else 0.,dt*34.)
    _angle=fposmod(_angle-dt*speed,TAU)
    _hinge("Propeller",hub,Z,_angle)
    _hinge("Elevator",Vector3(0.,h+.014,.412),X,-.455*clampf(pitch,-1.,1.))
    _hinge("Rudder",Vector3(0.,h+.014,.42),Y,.48*clampf(yaw,-1.,1.))
    for s:float in [-1.,1.]:
        var start:=_wing_pt(s,.49,.765,0.,false)
        var axis:=(_wing_pt(s,.96,.765,0.,false)-start).normalized()
        var side:=int(s>0.)
        var actual:=aileron_hold[side] if aileron_hold[side]<=1. else roll
        var position_flap:=panel_flaps[side] if panel_flaps[side]>=0. else _flaps
        _hinge("Starboard" if s>0. else "Port",start,axis,-.436*clampf(actual,-1.,1.))
        _hinge("FlapR" if s>0. else "FlapL",start,axis,.50*position_flap*s)

# Longitude and latitude arcs use half-height and half-width independently.
func _skin_point(section:Vector4,a:float)->Vector3:
    var px:=cos(a)
    var py:=sin(a)
    if variant in [0,3]:
        px=signf(px)*pow(absf(px),.72)
        py=signf(py)*pow(absf(py),.72)
    return Vector3(px*section.z,h+section.y+py*section.w,section.x)

func _skin(profile:Array,main:Color,livery:bool=false,count:int=24):
    for j in profile.size()-1:
        var p:Vector4=profile[j]
        var q:Vector4=profile[j+1]
        for k in count:
            var a:=TAU*float(k)/count
            var d:=TAU*(k+1.)/count
            var p1:=_skin_point(p,a)
            var p2:=_skin_point(p,d)
            var q1:=_skin_point(q,a)
            var q2:=_skin_point(q,d)
            var u:=(p2-p1).cross(q1-p1).normalized()
            var na:=(p2-_skin_point(p,a-TAU/count)).cross(q1-p1).normalized()
            var nb:=(_skin_point(p,d+TAU/count)-p1).cross(q2-p2).normalized()
            var col:=main
            if livery:
                var arc:=sin((a+d)*.5)
                if arc<-.28:col=trim
                if arc>=-.28 and arc<0.:col=accent
                if arc>.0 and arc<.28 and variant in [1,2,4,5]:col=trim
                if j==profile.size()-3:col=accent
                if arc<-.83:col=col.darkened(.115)
            _airframe.smooth(p1,p2,q2,q1,na if na.length()>.1 else u,nb if nb.length()>.1 else u,col)

func _hull():
    var width:=r*(1.12 if variant==0 else .92)
    var tall:=r*(1.23 if variant in [0,3] else 1.01)
    var nose:=.054 if variant==5 else r*.92
    var profile:=[
        Vector4(-.386,.0,nose,nose),Vector4(-.315,0.,r*.98,r),Vector4(-.23,-.002,width,tall),
        Vector4(-.076,0.,width,tall),Vector4(.04,0.,width,tall*.98),
        Vector4(.158,.004,width*.90,tall*.88),Vector4(.315,.006,r*.53,r*.54),
        Vector4(.353,.009,r*.46,r*.47),Vector4(.412,.014,.026,.027),
        Vector4(.463,.016,.005,.009)]
    if variant==5:
        profile[0]=Vector4(-.42,0,.043,.043)
        profile[1]=Vector4(-.302,0,.052,.059)
    if variant==4:
        profile[2]=Vector4(-.23,0,width,width)
    _skin(profile,body,true)
    # Thin panel breaks between riveted body sections.
    for j in [1,2,4,5,6]:
        var station:Vector4=profile[j]
        var offset:=Vector4(.00062,0.,0.,0.)
        station.z+=.00029
        station.w+=.00029
        _skin([station-offset,station+offset],body.darkened(.44) if j==1 else body.darkened(.234),true)
    # Fine trim along the midline on each side.
    for j in range(1,7):
        var a:Vector4=profile[j]
        var d:Vector4=profile[j+1]
        for side:float in [-1.,1.]:
            var metal:=accent.lightened(.13)
            var p:=Vector3(a.z*side,a.y+h,a.x)
            var q:=Vector3(d.z*side,d.y+h,d.x)
            _airframe.tube(p,q,.00105,.00105,metal,4,false)

    for s:float in [-1.,1.]:
        if variant==0 or variant==3:
            var seats:=6 if variant==0 else 3
            for i in seats:
                var z:=-.147+i*.046
                var win:=Vector3(s*(width*(.954 if variant==0 else .940)),h+.037,z)
                _airframe.ellipsoid(win,Vector3(.0078,.022,.021),ALLOY,Basis.IDENTITY,10)
                _panes.ellipsoid(win+X*s*.003,Vector3(.0072,.019,.0188),GLASS,Basis.IDENTITY,10)
            var door_x:=s*(width+.0007)
            var seam:=body.darkened(.34)
            var top:=.060 if variant==0 else .053
            var front:=Vector3(door_x,h-.050,-.183)
            var back:=front+Z*(.107 if variant==0 else .098)
            for pt:Vector3 in [front,back]:
                _airframe.tube(pt,pt+Y*.077,.0012,.0012,seam,4)
                _airframe.tube(pt+Y*.077,pt+Y*(.050+top)-X*s*.009,.0012,.0012,seam,4)
            _airframe.tube(front+Y*(.050+top)-X*s*.009,back+Y*(.050+top)-X*s*.009,.0014,.0014,seam,4)
            _airframe.tube(front,back,.0011,.0011,seam,4)
            _airframe.box(back+Y*.06-Z*.017,Vector3(.007,.005,.021),IRON)
            var a:=Vector3(s*width,h-.036,-.14)
            _airframe.box(a,Vector3(.004,.003,.026),IRON)
            _airframe.box(a+Vector3(.013*s,-.056,0),Vector3(.036,.004,.046),IRON)
        if variant==1 or variant==5:
            var shade:=BLACK.lightened(.1)
            for i in 6:
                var pt:=Vector3(s*(.055 if variant==5 else .070),h-.004,-.299+i*.009)
                _airframe.box(pt,Vector3(.005,.028,.004),shade,Basis(X,-.24))
    if variant in [0,4]:
        _airframe.tube(Vector3(0,h+r,.021),Vector3(0,h+r+.049,.033),.0026,.0009,IRON,6)
        _airframe.tube(Vector3(0,h+r+.049,.033),Vector3(0,h+.179,.389),.00065,.00065,IRON,4)

func _motor():
    if variant==5:
        _skin([Vector4(-.455,0,.026,.026),Vector4(-.443,0,.036,.034),Vector4(-.416,0,.044,.045)],trim)
        _airframe.ellipsoid(Vector3(0,h-.036,-.388),Vector3(.024,.024,.057),body)
        _airframe.ellipsoid(Vector3(0,h-.041,-.426),Vector3(.018,.014,.017),BLACK)
    else:
        var radial:=variant!=3
        var cyl:=r*(1.055 if variant!=0 else .97)
        var nacelle:=trim if variant in [0,2] else body
        if variant!=4:
            _skin([Vector4(-.448,0,cyl*.85,cyl*.85),Vector4(-.438,0,cyl*.98,cyl*.98),
                Vector4(-.425,0,cyl,cyl),Vector4(-.369,0,cyl,cyl)],nacelle)
            _skin([Vector4(-.425,0,cyl*1.005,cyl*1.005),Vector4(-.417,0,cyl*1.005,cyl*1.005)],accent)
            _skin([Vector4(-.371,0,cyl,cyl),Vector4(-.360,0,cyl*.99,cyl*.99)],IRON)
        _airframe.tube(Vector3(0,h,-.396),Vector3(0,h,-.437),cyl,cyl*.832,BLACK,24)
        if radial:
            for i in 9:
                var radial_axis:=X.rotated(Z,TAU*i/9.)
                var pt:=Vector3(0,h,-.429)
                var end:=cyl*(1.125 if variant==4 else .744)
                _airframe.tube(pt+radial_axis*.022,pt+radial_axis*end,.012,.014,IRON,8)
                for k in 3:
                    var loc:=pt+radial_axis*(end-k*.0045)
                    _airframe.tube(loc,loc+radial_axis*.002,.0144,.0144,ALLOY,8,false)
                _airframe.tube(pt+radial_axis*.022-Z*.015,pt+radial_axis*(end-.013)-Z*.0145,.002,.0016,ALLOY,5)
        else:
            for s:float in [-1.,1.]:
                _airframe.ellipsoid(Vector3(.037*s,h+.002,-.446),Vector3(.021,.014,.006),IRON)
    for s:float in [-1.,1.]:
        var exhaust:=Vector3(s*r*.72,h-r*.6,-.346)
        var outlet:=exhaust+Vector3(s*.024,-.024,.033)
        _airframe.tube(exhaust,outlet,.009,.008,IRON,10)
        _airframe.tube(outlet,outlet+Vector3(s*.002,-.002,.003),.007,.007,BLACK,10)
    _airframe.tube(Vector3(0,h,-.414),hub,.026,.015,IRON,16)
    var prop:=Batch.new()
    var blades:int=[4,3,2,2,2,5][variant]
    for i in blades:
        var direction:=Y.rotated(Z,TAU*i/blades)
        var side:=direction.cross(Z)
        var points:=[.012,.041,.107,.136,.154,.159]
        var widths:=[.004,.012,.013,.009,.007,.003]
        var cols:=[IRON,BLACK,BLACK,accent,accent]
        if variant==4:cols=[Color("885c36"),Color("ba804b"),Color("ae7741"),trim,trim]
        for j in 5:
            var a:=hub+direction*float(points[j])+side*(j*.0015)
            var d:=hub+direction*float(points[j+1])+side*((j+1)*.0015)
            var u:=(side+Z*(.56-j*.09))*float(widths[j])
            var v:=(side+Z*(.47-j*.09))*float(widths[j+1])
            prop.quad(a-u,a+u,d+v,d-v,cols[j])
            prop.quad(a-u,a-u-Z*.0019,d-v-Z*.0014,d-v,ALLOY if variant in [0,5] else IRON)
            prop.quad(a-u-Z*.0019,d-v-Z*.0014,d+v-Z*.0014,a+u-Z*.0019,cols[j])
    var cap_color:=accent if variant!=4 else ALLOY
    prop.tube(hub+Z*.013,hub-Z*.013,.025,.023,cap_color,20)
    prop.ellipsoid(hub-Z*.011,Vector3(.023,.023,.024),cap_color,Basis.IDENTITY,18)
    _batch(prop,"Propeller")

func _double()->bool:
    return variant in [0,2,4]

func _wing_pt(side:float,t:float,u:float,sign_y:float,upper:bool)->Vector3:
    var span:=b
    var y:float=[-.070,-.044,-.047,.112,-.055,-.044][variant]
    var z:float=[-.128,-.185,-.133,-.177,-.138,-.177][variant]
    if _double():
        if upper:
            y=[.131,0.,.157,0.,.153,0.][variant]
            z-=.075 if variant!=4 else .030
        else:span*=.853 if variant==0 else .953
    var taper:float=TIP_RATIO[variant]
    var wing_chord:=_foil*(1.-t*(1.-taper))
    var outline:float=[.17,.145,.32,.187,.404,.125][variant]
    var corner:=maxf(0.,(t-.915)/.085)
    var rounded:=(1.-sqrt(maxf(0.,1.-corner*corner)))*outline
    var chord_u:=lerpf(rounded,1.-rounded,u)
    var height:=.084*sqrt(maxf(0.,4.*u*(1.-u)))*(1.22-.79*u)
    var camber:=.019*sin(PI*u)
    y+=h+t*float(DIHEDRAL[variant])
    if upper and variant==0:y-=.017*t
    y+=wing_chord*((camber+height*sign_y)*(1.-corner*.789))
    z+=(_foil-wing_chord)*(.48 if variant!=5 else .87)+wing_chord*chord_u
    return Vector3(side*t*span,y,z)

func _wing_paint(t:float,u:float,upper:bool)->Color:
    var base:=body
    match variant:
        0:
            if t>.882:return accent
            if t>.845 or (u<.12 and t<.80):return trim
            if t<.22 and not upper:return trim
        1:
            if t>.84 or u<.1:return trim
            if t>.63 and u>.35 and (int((t-.615)*19.)%2==0):return trim
        2:
            if t>.66 and u>.11:
                return body if (int((t-.66)*15.)+int(u*5.))%2==0 else trim
            if absf(t-.48-.11*u)<.065 or u<.10:return trim
        3:
            if t>.81 or t<.24:return body
            if t>.735 or u<.10:return accent
            return trim
        4:
            if t>.94:return body
            if t>.795 and t<.848:return accent
            if t<.16:return body
            return trim
        5:
            if t>.797:return trim
            if t>.746:return accent
            if u<.1:return trim
            if absf(t-.42-u*.13)<.07:return trim
    return base

func _wing_surface(side:float,upper:bool):
    var aileron:=Batch.new()
    var flap:=Batch.new()
    var slices:=[0.,.10,.165,.22,.295,.375,.435,.49,.545,.59,.65,.685,.72,.75,.80,.85,.888,.915,.945,.971,.989,.998,1.]
    var chord:=[0.,.03,.095,.173,.285,.392,.489,.607,.765,.813,.899,1.]
    for j in slices.size()-1:
        var t0:float=slices[j]
        var t1:float=slices[j+1]
        for k in chord.size()-1:
            var u0:float=chord[k]
            var u1:float=chord[k+1]
            var u:=(u0+u1)*.5
            var t:=(t0+t1)*.5
            var col:=_wing_paint(t,u,upper)
            var tone:=.007*(1.+cos(5.*j))+(.032 if k in [4,9] else .0)
            col=col.darkened(tone)
            var moving:=not upper and t>=.165 and t<.915
            var assembly:=_airframe
            if u0>=.765 and moving:
                assembly=aileron if t>=.49 else flap
                col=col.darkened(.055)
                if u0==.765:u0=.773
            var a:=_wing_pt(side,t0,u0,1.,upper)
            var d:=_wing_pt(side,t1,u0,1.,upper)
            var e:=_wing_pt(side,t1,u1,1.,upper)
            var f:=_wing_pt(side,t0,u1,1.,upper)
            var aa:=_wing_pt(side,t0,u0,-1.,upper)
            var dd:=_wing_pt(side,t1,u0,-1.,upper)
            var ee:=_wing_pt(side,t1,u1,-1.,upper)
            var ff:=_wing_pt(side,t0,u1,-1.,upper)
            if side>0:
                assembly.quad(a,f,e,d,col)
                assembly.quad(aa,dd,ee,ff,col.darkened(.09))
            else:
                assembly.quad(a,d,e,f,col)
                assembly.quad(aa,ff,ee,dd,col.darkened(.09))
            if t1==1.:
                assembly.quad(d,e,ee,dd,trim)
            if (t0==.165 or t0==.49 or t0==.915) and u0>=.765:
                assembly.quad(a,aa,ff,f,IRON)
            if u1==.765 or u0==.773:
                if u1==.765:assembly.quad(f,e,ee,ff,IRON)
                else:assembly.quad(a,d,dd,aa,IRON)
            # Individual fabric bays and panel edges catch light along the camber.
            if t0>.15 and t0<.90 and u0>.04 and u1<1. and j%2==0:
                var rib:=X*side*.0013
                assembly.quad(a+Y*.00044,f+Y*.00044,f+Y*.00044+rib,a+Y*.00044+rib,col.darkened(.19))
    if not upper:
        _batch(aileron,"Starboard" if side>0. else "Port")
        _batch(flap,"FlapR" if side>0. else "FlapL")
    if upper or not _double():
        _wing_mark(side,upper)
        var pt:=_wing_pt(side,1.,.32,0.,upper)
        _panes.ellipsoid(pt,Vector3(.003,.005,.009),GREEN if side>0 else RED)
        if variant==5:
            var back:=_wing_pt(side,1.,.91,0.,upper)
            var tip:=pt+Vector3(side*.018,.082,.041)
            _airframe.quad(pt-Z*.012,tip,tip+Z*.022,back,trim)
            _airframe.quad(pt-Z*.012-X*side*.003,tip-X*side*.003,tip+Z*.022-X*side*.003,back-X*side*.003,accent)
            _airframe.tube(pt-Z*.012,tip,.0025,.0013,trim,5)

func _wings():
    for side:float in [-1.,1.]:
        _wing_surface(side,false)
        if _double():
            _wing_surface(side,true)
            var steel:=IRON if variant!=0 else trim
            var lateral:=.73 if variant==0 else .697
            for t:float in [.115,lateral]:
                var a:=_wing_pt(side,t,.164,0.,false)
                var c:=_wing_pt(side,t,.69,0.,false)
                var u:=_wing_pt(side,t,.164,0.,true)
                var v:=_wing_pt(side,t,.69,0.,true)
                if t<.15:
                    a=Vector3(side*r*.69,h+r*.37,-.163)
                    c=Vector3(side*r*.75,h+r*.4,.014)
                _airframe.tube(a,u,.005,.004,steel,7)
                _airframe.tube(c,v,.004,.004,steel,7)
                if t>.15 and variant!=2:
                    _airframe.tube(c,u,.0025,.0025,steel,6)
            for u:float in [.172,.695]:
                var outer:=_wing_pt(side,lateral,u,0.,true)
                var inner:=_wing_pt(side,.10,u,0.,false)
                _airframe.tube(inner,outer,.00088,.00088,IRON,4)
                inner=_wing_pt(side,.115,u,0.,true)
                outer=_wing_pt(side,lateral,u,0.,false)
                _airframe.tube(inner,outer,.00088,.00088,IRON,4)
        if variant==3:
            for u:float in [.184,.69]:
                var start:=Vector3(side*.059,h-.058,-.12)
                var top:=_wing_pt(side,.62,u,0.,false)
                _airframe.beam(start,top,.008,.013,body)
                var brace:=_wing_pt(side,.363,u,0.,false)
                _airframe.tube(start.lerp(top,.525),brace,.002,.003,IRON)
        elif variant==1 or variant==5:
            # Small agricultural booms with short downward nozzles.
            var last:=Vector3.ZERO
            for i in 11:
                var frac:=.20+i*.073
                var pt:=_wing_pt(side,frac,.699,-1.,false)
                var end:=pt+Vector3(0.,-.032,.028)
                if i%3==0:_airframe.tube(pt,end,.0023,.0023,IRON,5)
                if i>0:_airframe.tube(last,end,.002,.002,ALLOY,6)
                _airframe.tube(end,end-Y*.008+Z*.004,.002,.0034,trim,5)
                last=end

func _tail():
    var rudder:=Batch.new()
    var elevator:=Batch.new()
    var fin_h:float=[.208,.197,.191,.209,.191,.212][variant]
    var tip:float=[.369,.354,.337,.385,.348,.408][variant]
    var tail_span:float=[.267,.236,.245,.229,.264,.259][variant]
    var curved:=variant in [0,2,4]
    var low:=h+.014
    # Fixed fin and moving rudder meet on a straight hinge.
    var ramp:=[[.235,.064,.475],[.282,.083,.492],[tip-.048,fin_h*.764,.495],
        [tip-.023,fin_h*.929,.491],[tip,fin_h,.466],[.406,fin_h*1.013,.44]]
    if not curved:
        ramp=[[.256,.056,.486],[tip-.060,fin_h*.68,.5],[tip-.034,fin_h*.812,.496],
                [tip-.024,fin_h*.876,.492],[tip,fin_h,.485]]
    # Integrate the root below the horizontal stabilizer.
    var last:=[.245,-.009,.466]
    for row in ramp.size():
        var next:Array=ramp[row]
        var col:=trim if (row==3 or row==4) else body
        if row==4 and variant in [1,3,5]:col=accent
        if row==5:col=accent
        for sign_x:float in [-1.,1.]:
            var a:=Vector3(sign_x*.0045,low+float(last[1]),float(last[0]))
            var o:=Vector3(sign_x*.0045,low+float(next[1]),float(next[0]))
            var b1:=Vector3(sign_x*.0045,a.y,.416)
            var c1:=Vector3(sign_x*.0045,o.y,.416)
            if sign_x>0.:_airframe.quad(a,o,c1,b1,col)
            else:_airframe.quad(a,b1,c1,o,col)
            var s:=Vector3(sign_x*.004,a.y,.419)
            var t:=Vector3(sign_x*.004,o.y,.419)
            var e:=Vector3(sign_x*.004,o.y,float(next[2]))
            var f:=Vector3(sign_x*.004,a.y,float(last[2]))
            if sign_x>0.:rudder.quad(s,t,e,f,col)
            else:rudder.quad(s,f,e,t,col)
            if sign_x<0.:
                _airframe.tube(a+X*.0045,o+X*.0045,.0044,.0044,col,6)
                rudder.tube(e+X*.004,f+X*.004,.0044,.0044,col,6)
        last=next
    _airframe.tube(Vector3(0,low+.02,.418),Vector3(0,low+fin_h,.418),.0028,.0028,IRON,6)
    _airframe.beam(Vector3(0,low+fin_h,float(last[0])),Vector3(0,low+fin_h,float(last[2])),.008,.003,accent)
    _panes.ellipsoid(Vector3(0,low+fin_h+.004,.410),Vector3(.004,.003,.006),RED)
    for sx:float in [-1.,1.]:
        var pts:=[[.015,.264,.474],[.27,.28,.485],[.57,.304,.487],[.79,.325,.476],[.86,.335,.47],[.95,.353,.459],[1.,.371,.438]]
        if not curved:pts=[[.015,.263,.485],[.27,.279,.483],[.64,.315,.478],[.78,.329,.474],[.86,.336,.472],[1.,.355,.468]]
        for k in pts.size()-1:
            var ab:Array=pts[k]
            var cd:Array=pts[k+1]
            var a:=Vector3(sx*tail_span*float(ab[0]),low,float(ab[1]))
            var e:=Vector3(sx*tail_span*float(cd[0]),low+.006*float(cd[0]),float(cd[1]))
            a.y+=.006*float(ab[0])
            var col:=trim if k>=4 else body
            if k==3:col=accent
            var front:=Vector3(a.x,a.y,.407)
            var front2:=Vector3(e.x,e.y,.407)
            _plate(_airframe,a,e,front2,front,col)
            var rear:=Vector3(a.x,a.y,float(ab[2]))
            var rear2:=Vector3(e.x,e.y,float(cd[2]))
            _plate(elevator,front+Z*.003,front2+Z*.003,rear2,rear,col)
    for sx:float in [-1.,1.]:
        var ink:=trim if variant not in [3,5] else accent
        var center:=Vector3(sx*.0056,low+.103,.368)
        var code:int=[12,23,37,48,59,76][variant]
        _digit(center+Z*sx*.018,sx,int(code/10),ink)
        _digit(center-Z*sx*.018,sx,code%10,ink)
        # Registration underline and small tricolour on each fin.
        _airframe.box(center-Y*.033,Vector3(.0015,.003,.075),ink)
        for k in 3:
            _airframe.box(center+Y*.039+Z*(k-1)*.015,Vector3(.0015,.006,.014),[trim,accent,trim][k])
    _batch(rudder,"Rudder")
    _batch(elevator,"Elevator")

func _plate(batch:Batch,a:Vector3,b1:Vector3,c:Vector3,d:Vector3,col:Color):
    if b1.x>a.x:
        batch.quad(a,d,c,b1,col)
        batch.quad(a-Y*.007,b1-Y*.007,c-Y*.007,d-Y*.007,col)
    else:
        batch.quad(a,b1,c,d,col)
        batch.quad(a-Y*.007,d-Y*.007,c-Y*.007,b1-Y*.007,col)
    batch.quad(a,a-Y*.007,b1-Y*.007,b1,col)
    batch.quad(d,c,c-Y*.007,d-Y*.007,col)
    batch.quad(c,b1,b1-Y*.007,c-Y*.007,col)


func _gear():
    var wheels:=Batch.new()
    var small:=Batch.new()
    var half_track:float=[.146,.167,.155,.145,.143,.174][variant]
    for s:float in [-1.,1.]:
        var center:=Vector3(s*half_track,_wheel_y,_axle_z)
        _tyre(wheels,center,_wheel_y)
        var attach:=Vector3(s*r*.82,h-.039,_axle_z+.096)
        var strut:=center-X*s*_wheel_y*.32
        if variant==2 or variant==5:
            _airframe.beam(strut,attach,.012,.033,body)
            _airframe.ellipsoid(center+Vector3(0,.018,.016),Vector3(.024,.043,.082),body,Basis(X,.10),16)
            _airframe.ellipsoid(center+Vector3(0,.011,.016),Vector3(.025,.013,.081),trim,Basis(X,.10),12)
        else:
            _airframe.tube(strut,attach,.0085,.0067,IRON,9)
            _airframe.tube(strut,strut.lerp(attach,.35),.0058,.0095,ALLOY,9)
            _airframe.tube(strut.lerp(attach,.41),attach,.0105,.0118,body,8)
            _airframe.tube(strut,Vector3(s*r*.72,h-.045,_axle_z-.046),.0042,.0052,IRON,7)
            if variant==4:
                _airframe.tube(center,Vector3(0.,_wheel_y,_axle_z),.005,.005,IRON,7)
                _airframe.tube(center,Vector3(-s*r*.45,h-.054,_axle_z),.0014,.0014,IRON,5)
    var rear:=Vector3(0.,_tail_wheel_y,-.335 if variant==3 else .385)
    _tyre(small,rear,_tail_radius)
    var leg:=rear+Vector3(0.,.042,.002 if variant==3 else -.034)
    _airframe.tube(leg,leg+Y*.05,.0051,.0065,IRON)
    for s:float in [-1.,1.]:
        _airframe.tube(rear+X*s*_tail_radius*.42,leg,.003,.004,ALLOY,6)
    _batch(wheels,"Wheels")
    _batch(small,"SmallWheel")

func _tyre(wheels:Batch,p:Vector3,radius:float):
    var dx:=radius*.347
    var a:=p-X*dx
    var b1:=p+X*dx
    wheels.tube(a,b1,radius,radius,RUBBER,20,false)
    for s:float in [-1.,1.]:
        var outer:=p+X*dx*s
        var lip:=p+X*dx*1.27*s
        wheels.tube(outer,lip,radius,radius*.852,BLACK,20)
        wheels.tube(lip,lip+X*s*.0012,radius*.512,radius*.467,ALLOY,16)
        wheels.tube(lip+X*s*.0012,lip+X*s*.0027,radius*.401,radius*.387,IRON,14)
        wheels.tube(lip+X*s*.0027,lip+X*s*.0037,radius*.226,radius*.166,accent,12)
        for k in 5:
            var bolt:=lip+Y.rotated(X,TAU*k/5.)*radius*.308
            wheels.tube(bolt+X*s*.002,bolt+X*s*.0035,radius*.048,radius*.048,ALLOY,5)

func _cabin():
    if variant==4:
        for zz:float in [-.073,.081]:
            var seat:=Vector3(0,h+r*.95,zz)
            _airframe.ellipsoid(seat,Vector3(.048,.014,.066),Color("96623f"),Basis.IDENTITY,16)
            _airframe.ellipsoid(seat+Y*.003,Vector3(.041,.015,.059),BLACK,Basis.IDENTITY,16)
            _airframe.ellipsoid(seat+Z*.046+Y*.009,Vector3(.03,.033,.014),Color("8b503b"))
            var a:=seat+Vector3(-.037,.001,-.043)
            var o:=seat+Vector3(-.026,.038,-.023)
            var c:=seat+Vector3(.026,.038,-.023)
            var d:=seat+Vector3(.037,.001,-.043)
            _panes.quad(a,o,c,d,LENS)
            _airframe.tube(a,o,.0018,.0018,ALLOY,5)
            _airframe.tube(o,c,.0018,.0018,ALLOY,5)
            _airframe.tube(c,d,.0018,.0018,ALLOY,5)
            if zz>.03:
                _airframe.ellipsoid(seat+Y*.023,Vector3(.033,.035,.019),Color("614634"))
                _airframe.ellipsoid(seat+Y*.054,Vector3(.019,.022,.021),Color("6d4836"))
                _panes.ellipsoid(seat+Y*.056-Z*.009,Vector3(.0195,.008,.015),GLASS)
        return
    var rounded:=variant in [2,5]
    var canopy:Array
    # z, half width, roof height above axis
    match variant:
        0:canopy=[[-.34,.059,.059],[-.278,.071,.139],[-.238,.073,.148],[-.199,.074,.148],[-.15,.079,.12],[-.108,.079,.106]]
        1:canopy=[[-.118,.048,.067],[-.041,.051,.157],[.042,.052,.164],[.102,.044,.147],[.155,.044,.074]]
        2:canopy=[[-.138,.025,.073],[-.084,.055,.119],[.006,.057,.142],[.068,.055,.139],[.13,.043,.116],[.193,.029,.063]]
        3:canopy=[[-.285,.057,.07],[-.199,.071,.131],[-.112,.074,.131],[-.046,.072,.126],[.06,.062,.105],[.125,.059,.084]]
        5:canopy=[[-.125,.043,.061],[-.065,.047,.129],[.003,.049,.156],[.075,.046,.151],[.123,.04,.13],[.184,.031,.062]]
    var panel_count:=8 if rounded else 6
    var sill:float=[.048,.038,.045,.028,0.,.042][variant]
    for j in canopy.size()-1:
        var a:Array=canopy[j]
        var d:Array=canopy[j+1]
        for k in panel_count:
            var p:=_arch(a,k,panel_count,sill,rounded)
            var q:=_arch(a,k+1,panel_count,sill,rounded)
            var u:=_arch(d,k,panel_count,sill,rounded)
            var v:=_arch(d,k+1,panel_count,sill,rounded)
            var glass:=GLASS.lerp(LENS,sin((k+.5)/panel_count*PI)*.92)
            if j==canopy.size()-2:glass=glass.darkened(.29)
            if j==0:glass=glass.lightened(.14)
            if (not rounded and k>=2 and k<panel_count-2 and j>0) or (variant==0 and j>=3):
                _airframe.quad(p,q,v,u,body)
            else:
                _panes.quad(p,q,v,u,glass)
            var post:=accent if variant==5 else body.darkened(.144)
            if (not rounded or j==0 or j==2):
                _airframe.tube(p,q,.0026,.0026,post,6)
            if j==canopy.size()-2:_airframe.tube(u,v,.0029,.0029,post,6)
            if k==0 or (not rounded and k in [2,4]) or (j==0 and k==panel_count/2 and not rounded):
                _airframe.tube(p,u,.0027,.0027,post,6)
            if k==panel_count-1:_airframe.tube(q,v,.0027,.0027,post,6)
            if j==0:_airframe.cap(p,q,Vector3(0,h,float(a[0])),Vector3.FORWARD,body)
            if j==canopy.size()-2:_airframe.cap(u,v,Vector3(0,h,float(d[0])),Z,body)
    if variant==1 or variant==5:
        var top:=.145 if variant==1 else .126
        _airframe.tube(Vector3(0,h+top,.098),Vector3(0,h+top+.045,.119),.0017,.0008,IRON,5)
        _airframe.ellipsoid(Vector3(0,h+top+.003,.088),Vector3(.006,.006,.008),RED)

func _arch(seg:Array,k:int,count:int,sill:float,rounded:bool)->Vector3:
    var angle:=PI*k/count
    var x:=cos(angle)
    var y:=sin(angle)
    if not rounded:
        x=signf(x)*pow(absf(x),.31)
        y=pow(maxf(0.,y),.38)
    return Vector3(float(seg[1])*x,h+lerpf(sill,float(seg[2]),y),float(seg[0]))


func _digit(mid:Vector3,s:float,digit:int,ink:Color):
    var bits:int=[63,6,91,79,102,109,125,7,127,111][digit]
    const H=.022
    const W=.010
    for bit in 7:
        if not (bits & (1<<bit)):continue
        var px:float=[0.,W,W,0.,-W,-W,0.][bit]
        var py:float=[H,H*.5,-H*.5,-H,-H*.5,H*.5,0.][bit]
        var pos:=mid+Vector3(0.,py,(-px+py*.072)*s)
        var horizontal:=bit in [0,3,6]
        _airframe.box(pos,Vector3(.0018,.005 if horizontal else .021,.023 if horizontal else .0055),ink)

# Livery insignia follow the camber without any decal textures.
func _wing_mark(s:float,upper:bool):
    var start:=.374 if variant not in [2,5] else .322
    var ink:=trim if variant not in [3,4] else body
    var hilite:=accent
    for band in 2:
        for i in 12:
            var u:=i/12.
            var v:=(i+1)/12.
            var front:=.189+band*.173
            var a:=_wing_pt(s,start+.102*u,front+.129*u,1.,upper)
            var d:=_wing_pt(s,start+.102*v,front+.129*v,1.,upper)
            var e:=_wing_pt(s,start+.102*v,front+.129*v+.074,1.,upper)
            var f:=_wing_pt(s,start+.102*u,front+.129*u+.074,1.,upper)
            var rise:=Y*.0017
            var col:=ink if not band else hilite
            if s>0.:_airframe.quad(a+rise,f+rise,e+rise,d+rise,col)
            else:_airframe.quad(a+rise,d+rise,e+rise,f+rise,col)

