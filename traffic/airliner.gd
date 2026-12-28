extends RefCounted
## Low-poly utility trainer and twin-engine passenger aircraft. Dimensions
## are invented. The origin of the trainer is at the bottom of its tyres.
const WHITE:=Color("e9eef2")
const METAL:=Color("8995a4")
const NAVY:=Color("213a55")
const BLUE:=Color("197792")
const ORANGE:=Color("e46623")
const GLASS:=Color("14273d")
const RUBBER:=Color("131a24")
var _mesh:SurfaceTool
var _center:=Vector3.ZERO

func _tri(a:Vector3,b:Vector3,c:Vector3,paint:Color):
    var n:=(b-a).cross(c-a)
    if n.length_squared()<.0000001:return
    var nn:=-n.normalized()
    _mesh.set_normal(nn)
    _mesh.set_color(paint)
    _mesh.add_vertex(a+_center)
    _mesh.add_vertex(b+_center)
    _mesh.add_vertex(c+_center)

func _panel(a:Vector3,b:Vector3,c:Vector3,d:Vector3,paint:Color):
    _tri(a,b,c,paint)
    _tri(c,d,a,paint)

func _ribs(rows:Array,paint:Color,paint_trim:Color,steps:int=14):
    var last:Array[Vector3]=[]
    for idx in rows.size():
        var row:Array=rows[idx]
        var next:Array[Vector3]=[]
        for n in steps:
            var phi:=n*TAU/steps
            next.append(Vector3(cos(phi)*row[1],row[3]+sin(phi)*row[2],row[0]))
        if idx:
            for n in steps:
                var surface:=paint
                if n==0 or n==steps/2-1:surface=paint_trim
                if n>steps/2:surface=surface.darkened(.13)
                var j:=(n+1)%steps
                _panel(last[j],next[j],next[n],last[n],surface)
        last=next

func _wing(side:float,inner:Vector3,tip:Vector3,root_len:float,tip_len:float,height:float,paint:Color):
    # Tapered wing with swept edge and dihedral; mirror changes face order.
    var up:=Vector3.UP*height
    var a:=inner
    var b:=tip
    var c:=b+Vector3.BACK*tip_len
    var d:=a+Vector3.BACK*root_len
    var p:=[a,b,c,d]
    if side<0.:p.reverse()
    _panel(p[0],p[1],p[2],p[3],METAL)
    _panel(p[3]+up,p[2]+up,p[1]+up,p[0]+up,paint)
    for i in 4:
        var j:=(i+1)%4
        _panel(p[i],p[i]+up,p[j]+up,p[j],paint)

func _fin(x:float,y:float,z:float,h:float,span:float,paint:Color):
    var p:=[Vector3(x,y,z),Vector3(x,y+h,z+span*.57),Vector3(x,y+h,z+span),Vector3(x,y,z+span)]
    var w:=Vector3.RIGHT*h*.048
    _panel(p[0]+w,p[1]+w,p[2]+w,p[3]+w,paint)
    _panel(p[3]-w,p[2]-w,p[1]-w,p[0]-w,paint)
    for i in 4:
        var j:=(i+1)%4
        _panel(p[i]-w,p[j]-w,p[j]+w,p[i]+w,paint)

func _wheel(x:float,z:float,r:float):
    var center:=Vector3(x,r,z)
    var w:=Vector3.RIGHT*r*.35
    for i in 10:
        var phi:=TAU*i/10.
        var next:=TAU*(i+1)/10.
        var a:=center+Vector3(0,cos(phi),sin(phi))*r
        var b:=center+Vector3(0,cos(next),sin(next))*r
        _panel(a+w,b+w,b-w,a-w,RUBBER)
        _tri(center+w,b+w,a+w,RUBBER)
        _tri(center-w,a-w,b-w,RUBBER)
    _center=Vector3(x,0,z)
    _ribs([[-.055,.03,.43,r+.43],[.055,.03,.43,r+.43]],METAL,METAL,6)
    _center=Vector3.ZERO

func _liner():
    _center=Vector3.ZERO
    _ribs([[-18.,0.,0.,-.5],[-17.,1.24,.92,-.27],[-14.,1.95,1.8,0.],[-10.,2.,2.,0.],[8.,2.,2.,0.],[13.,1.35,1.22,.6],[18.,.12,.13,1.22],[18.1,0.,0.,1.22]],WHITE,BLUE)
    _center=Vector3.ZERO
    _ribs([[-16.9,.45,.04,.48],[-16.,1.46,.36,.78],[-14.,1.88,.46,.88],[-13.,.6,.02,.78]],GLASS,GLASS)
    for side in [-1.,1.]:
        _wing(side,Vector3(side*1.25,-1.,-5.),Vector3(side*18.,.24,2.4),9.2,1.45,.42,WHITE)
        _wing(side,Vector3(side*.4,1.1,11.1),Vector3(side*7.,1.7,15.),5.1,1.2,.26,WHITE)
        _fin(side*17.98,.2,2.4,1.9,1.5,BLUE)
        _center=Vector3(side*6.,-1.6,-2.)
        _ribs([[-2.15,0.,0.,0.],[-2.12,1.,1.,0.],[-1.95,1.14,1.14,0.],[.74,1.10,1.06,0.],[1.94,.69,.66,0.],[1.97,0.,0.,0.]],BLUE,NAVY)
        _ribs([[-2.17,0.,0.,0.],[-2.16,.94,.94,0.]],RUBBER,GLASS)
        _center=Vector3.ZERO
        for n in 24:
            if n==11:continue
            var d:=Vector3(1.993*side,.33,-10.+n*.78)
            _panel(d,d+Vector3.UP*.37,d+Vector3.UP*.37+Vector3.BACK*.44,d+Vector3.BACK*.44,GLASS)
    _fin(0.,1.3,9.3,6.1,7.7,BLUE)

func _trainer():
    _ribs([[-3.93,0.,0.,1.54],[-3.63,.65,.59,1.54],[-2.,.79,.73,1.54],[.6,.78,.70,1.54],[4.15,.22,.21,1.91],[4.44,0.,0.,1.92]],WHITE,ORANGE)
    _ribs([[-2.42,.4,.18,2.],[-1.1,.72,.69,2.01],[.55,.57,.53,2.1],[1.7,.1,.06,2.]],GLASS,GLASS)
    _fin(0.,1.89,2.28,1.74,2.06,ORANGE)
    for side in [-1.,1.]:
        _wing(side,Vector3(side*.2,1.23,-1.7),Vector3(side*5.6,1.52,-.96),2.02,1.04,.178,WHITE)
        _wing(side,Vector3(side*5.6,1.52,-.96),Vector3(side*6.,1.57,-.9),1.04,.94,.171,ORANGE)
        _wing(side,Vector3(side*.09,1.96,2.84),Vector3(side*2.15,2.03,3.54),1.27,.6,.112,ORANGE)
        _wheel(side*1.37,.17,.34)
    _wheel(0.,-2.55,.239)

func make(passenger:bool)->MeshInstance3D:
    _mesh=SurfaceTool.new()
    _mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    mat.roughness=.56
    _mesh.set_material(mat)
    if passenger:_liner()
    else:_trainer()
    _mesh.index()
    var plane:=MeshInstance3D.new()
    plane.mesh=_mesh.commit()
    plane.name="Ладья" if passenger else "Ласточка"
    plane.set_meta("callsign",plane.name)
    plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if passenger else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    return plane
