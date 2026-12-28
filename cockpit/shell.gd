extends RefCounted
## Low-poly cockpit components. Build a single vertex-colour batch for all rigid
## parts moving together. Normals stay in cockpit space, including on bank.
var v:=PackedVector3Array()
var n:=PackedVector3Array()
var c:=PackedColorArray()
var ix:=PackedInt32Array()
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK

func quad(a:Vector3,b:Vector3,d:Vector3,e:Vector3,tint:Color):
    var normal:=(b-a).cross(d-a).normalized()
    smooth(a,b,d,e,normal,normal,tint)

func smooth(a:Vector3,b:Vector3,d:Vector3,e:Vector3,na:Vector3,nb:Vector3,tint:Color):
    var k:=v.size()
    v.append(a); v.append(b); v.append(d); v.append(e)
    n.append(na); n.append(nb); n.append(nb); n.append(na)
    for j in 4:c.append(tint)
    ix.append(k); ix.append(k+2); ix.append(k+1)
    ix.append(k); ix.append(k+3); ix.append(k+2)

func cap(a:Vector3,b:Vector3,d:Vector3,normal:Vector3,tint:Color):
    var k:=v.size()
    for p in [a,b,d]:
        v.append(p)
        n.append(normal)
        c.append(tint)
    ix.append(k); ix.append(k+2); ix.append(k+1)

func box(pos:Vector3,sz:Vector3,tint:Color,axes:=Basis.IDENTITY):
    var x:=axes.x*(sz.x*.5)
    var y:=axes.y*(sz.y*.5)
    var z:=axes.z*(sz.z*.5)
    quad(pos-x-y+z,pos+x-y+z,pos+x+y+z,pos-x+y+z,tint)
    quad(pos-x-y-z,pos-x+y-z,pos+x+y-z,pos+x-y-z,tint)
    quad(pos-x+y+z,pos+x+y+z,pos+x+y-z,pos-x+y-z,tint)
    quad(pos-x-y+z,pos-x-y-z,pos+x-y-z,pos+x-y+z,tint)
    quad(pos+x-y+z,pos+x-y-z,pos+x+y-z,pos+x+y+z,tint)
    quad(pos-x-y+z,pos-x+y+z,pos-x+y-z,pos-x-y-z,tint)

func beam(a:Vector3,b:Vector3,width:float,depth:float,col:Color):
    var along:=b-a
    var u:=Vector3.BACK if absf(along.normalized().y)>.996 else Vector3.UP
    box((a+b)*.5,Vector3(width,depth,along.length()),col,Basis.looking_at(along,u))

func tube(a:Vector3,b:Vector3,r1:float,r2:float,tint:Color,count:int=8,close:=true):
    var axis:=(b-a).normalized()
    var x:=axis.cross(Y if absf(axis.y)<.98 else X).normalized()
    var y:=axis.cross(x)
    var slope:=axis*((r1-r2)/a.distance_to(b))
    var p:=x
    for j in count:
        var ang:=(j+1)*TAU/count
        var q:=cos(ang)*x+sin(ang)*y
        smooth(a+p*r1,a+q*r1,b+q*r2,b+p*r2,(p+slope).normalized(),(q+slope).normalized(),tint)
        if close:
            cap(a,a+q*r1,a+p*r1,-axis,tint)
            cap(b,b+p*r2,b+q*r2,axis,tint)
        p=q

func ellipsoid(f:Vector3,sz:Vector3,tint:Color,axes:=Basis.IDENTITY,count:int=8):
    var bands:=int(count/2.)
    for i in bands:
        var u:=PI*(float(i)/bands-.5)
        var w:=u+PI/bands
        var p:=X
        for j in count:
            var ang:=(j+1)*TAU/count
            var q:=cos(ang)*X-sin(ang)*Z
            var k:=v.size()
            for pt in [p*cos(u)+Y*sin(u),q*cos(u)+Y*sin(u),q*cos(w)+Y*sin(w),p*cos(w)+Y*sin(w)]:
                v.append(f+axes*(pt*sz))
                n.append(axes*(pt/sz).normalized())
                c.append(tint)
            if i>0:
                ix.append(k); ix.append(k+2); ix.append(k+1)
            if i<bands-1:
                ix.append(k); ix.append(k+3); ix.append(k+2)
            p=q

func finished(parent:Node,title:String,material:Material)->MeshInstance3D:
    var mesh:=ArrayMesh.new()
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=v
    arrays[Mesh.ARRAY_NORMAL]=n
    arrays[Mesh.ARRAY_COLOR]=c
    arrays[Mesh.ARRAY_INDEX]=ix
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var obj:=MeshInstance3D.new()
    obj.name=title
    obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    obj.mesh=mesh
    obj.material_override=material
    parent.add_child(obj)
    return obj
