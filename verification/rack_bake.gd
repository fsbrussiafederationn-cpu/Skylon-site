extends SceneTree
## Offline low-poly game art. No geometry work at runtime. To regenerate,
## pass the two original GLBs listed in fleet/rotors/CREDITS.txt as
## PEREZ_GLB and POLY_GLB, and an empty directory as RACK_MESH_OUT.
## All meshes share the existing mount origin and rear VFX socket.
const ENDS:=2.1
const BODY:=0
const FIN:=1
const METAL:=2
const BAND:=3
const DOME:=4
const GLASS:=5
const JET:=6
const DARK:=7
const PALE:=8
const PEREZ:="476bb1add036fda5f4fb2a628311a930136a2ea32348ed0aa0c9d672fecac736"
const POLY:="b85940e2882924f882aefd6e9b11c1b5186f4768ae325d08c033152d4a1cf033"
var _st:=SurfaceTool.new()
var _r:=0.
var _nose:=0.
var _polys:=0
var _total:=0

func _initialize():call_deferred("_bake")

func _pt(v:Vector3,n:Vector3,id:int):
    _st.set_normal(n)
    _st.set_color(Color(id*.1,0.,0.))
    _st.add_vertex(v)

func _face(a:Vector3,b:Vector3,c:Vector3,id:int):
    var n:Vector3=(b-a).cross(c-a).normalized()
    if n.length_squared()<.1:return
    _pt(a,n,id)
    _pt(c,n,id)
    _pt(b,n,id)
    _polys+=1

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,id:int):
    _face(a,b,c,id)
    _face(c,d,a,id)

func _ring(z:float,a:float,end:float,b:float,id:int,steps:=14):
    var along:=Vector2(end-z,a-b).normalized()
    for i in steps:
        var t:=float(i)*TAU/steps
        var next:=float(i+1)*TAU/steps
        var ra:=Vector3(cos(t),sin(t),0.)
        var rb:=Vector3(cos(next),sin(next),0.)
        var na:=ra*along.x+Vector3.BACK*along.y
        var nb:=rb*along.x+Vector3.BACK*along.y
        var from:=Vector3.BACK*z
        var to:=Vector3.BACK*end
        if a>0.:
            _pt(ra*a+from,na,id)
            _pt(ra*b+to,na,id)
            _pt(rb*a+from,nb,id)
            _polys+=1
        if b>0.:
            _pt(rb*a+from,nb,id)
            _pt(ra*b+to,na,id)
            _pt(rb*b+to,nb,id)
            _polys+=1

# Closed thin swept blades. The bevel has its own material index.
func _wing(start:float,end:float,outer:float,trailing:float,height:float,id:=FIN,roll:=.0,amount:=4,base:=.0,thick:=.013):
    for i in amount:
        var a:=roll+float(i)*TAU/float(amount)
        var r:=Vector3(cos(a),sin(a),0.)
        var b:=Vector3(-r.y,r.x,0.)*thick
        var off:=r*(_r*.84 if base==.0 else base)
        var l:=off+Vector3.BACK*start
        var u:=r*height+Vector3.BACK*outer
        var v:=r*height+Vector3.BACK*trailing
        var h:=off+Vector3.BACK*end
        _quad(l+b,u+b,v+b,h+b,id)
        _quad(h-b,v-b,u-b,l-b,id)
        _quad(u+b,u-b,v-b,v+b,METAL)
        _quad(l+b,l-b,u-b,u+b,METAL)
        _quad(h+b,v+b,v-b,h-b,DARK)
        if base>.0:_quad(h+b,h-b,l-b,l+b,DARK)

func _shell(length:float,r:float,cap:float,tip:=DOME,round_tip:=false):
    _nose=ENDS-length
    _r=r
    if round_tip:
        _ring(_nose,0.,_nose+cap*.14,r*.53,tip)
        _ring(_nose+cap*.14,r*.53,_nose+cap*.5,r*.86,tip)
        _ring(_nose+cap*.5,r*.86,_nose+cap,r,tip)
    else:
        _ring(_nose,0.,_nose+cap*.55,r*.69,tip)
        _ring(_nose+cap*.55,r*.69,_nose+cap,r,tip)
    _ring(_nose+cap,r,_nose+cap+.036,r*1.04,METAL)
    _ring(_nose+cap+.036,r*1.04,_nose+cap+.054,r,DARK)
    _ring(_nose+cap+.054,r,1.88,r,BODY)
    _ring(1.88,r,1.905,r*1.04,METAL)
    _ring(1.905,r*1.04,1.93,r,DARK)
    _ring(1.93,r,2.035,r*.82,METAL)
    _ring(2.035,r*.82,ENDS,r*.86,DARK)
    _ring(ENDS,r*.86,ENDS,r*.69,METAL)
    _ring(ENDS,r*.69,2.04,r*.34,DARK)
    _ring(2.04,r*.34,2.04,0.,JET)

func _collar(z:float,w:float,id:=BAND):
    _ring(z,_r*.98,z+.01,_r*1.035,METAL)
    _ring(z+.01,_r*1.035,z+w-.01,_r*1.035,id)
    _ring(z+w-.01,_r*1.035,z+w,_r*.98,DARK)

func _booster():
    for s in [-1.,1.]:
        var at:=Vector3(.279*s,0.,-1.6)
        var root_:=Vector3(.279*s,0.,1.21)
        for i in 10:
            var a:=Vector3(cos(i*PI*.2),sin(i*PI*.2),0.)*.115
            var b:=a.rotated(Vector3.BACK,PI*.2)
            _quad(at+a,at+b,root_+b,root_+a,FIN)
            _face(at+Vector3.FORWARD*.43,at+b,at+a,METAL)
            _face(root_,root_+a,root_+b,DARK)

# Shape codes are stable thumbnail indices. The dimensions are artistic
# proportions for this game's pilots and third-person camera.
func _make(i:int):
    match i:
        1,2:
            var short_:=i==2
            _shell(4.35 if short_ else 4.7,.143,.26 if short_ else .73,GLASS if short_ else DOME,short_)
            _wing(-.74,-.36,-1.,-.14,.54,BODY)
            _wing(1.02,1.96,1.47,1.91,.413,FIN if short_ else PALE)
            _wing(-1.39,-1.23,-1.31,-1.24,.23,DARK,PI*.25)
            _collar(.38,.09)
        3:
            _shell(4.12,.148,.69)
            _wing(-.86,1.24,-.28,1.11,.314,FIN,PI*.25)
            # Raised outline and open grid tail.
            _wing(1.50,1.92,1.5,1.92,.235,DARK)
            for x in 4:
                var z:=1.52+x*.126
                _wing(z,z+.026,z,z+.026,.516,DARK,0.,4,.208,.017)
            for r in [.309,.417,.522]:
                _wing(1.51,1.927,1.51,1.927,r,FIN,0.,4,r-.027,.018)
        4,7,11,26:
            var early:=i==7
            _shell(3.92 if early else 3.8,.108,.19,GLASS,true)
            _collar(_nose+.215,.32,DARK)
            _wing(_nose+.26,_nose+.64,_nose+.52,_nose+.6,.287 if i!=11 else .22,METAL)
            if i==4 or i==26:_wing(_nose+.5,_nose+.73,_nose+.51,_nose+.63,.293,DARK)
            _wing(1.17,1.984,1.69,1.88,.45 if i!=11 else .323,FIN)
            if early or i==26:_wing(1.79,1.963,1.8,1.952,.469,METAL,0.,4,.37,.025)
            if i==4 or i==11:_wing(-.78,1.5,-.4,1.51,.132,METAL,PI*.25,2)
        5:
            _shell(4.29,.129,.71)
            _wing(-.57,.14,-.095,.145,.358,BODY)
            _wing(1.43,1.98,1.68,1.946,.362,FIN)
            _collar(1.1,.07,DARK)
        6,24:
            _shell(4.45,.151,.93 if i==6 else .52,DOME)
            _wing(-1.06,.22,-.13,.14,.56 if i==6 else .48,FIN)
            _wing(1.31,1.925,1.767,1.9,.441,BODY)
            _collar(.37,.105)
        8:
            _shell(3.15,.095,.15,GLASS,true)
            _wing(-.79,-.67,-.72,-.68,.22,METAL)
            _wing(-.58,-.26,-.33,-.27,.31,FIN)
            _wing(1.16,1.965,1.45,1.83,.409,BODY)
            _collar(.34,.08)
        9:
            _shell(3.5,.121,.22,GLASS,true)
            _wing(-1.16,-.81,-.96,-.75,.28,DARK)
            _wing(-.77,-.32,-.65,-.42,.335,FIN)
            _wing(1.26,1.923,1.6,1.895,.481,BODY,PI*.25)
        10:
            _shell(4.73,.204,.937)
            _wing(-1.22,1.26,.373,1.23,.467,BODY)
            _wing(1.36,1.968,1.74,2.,.443,FIN)
            _collar(-1.335,.11)
            _wing(-1.,1.93,-.9,1.92,.232,METAL,PI*.25,2)
        12,13:
            _shell(3.94,.131,.21,GLASS,true)
            _wing(-1.51,-1.39,-1.465,-1.36,.231,METAL)
            _wing(-1.35,-1.14,-1.355,-1.23,.326,FIN,PI*.25)
            _wing(-1.08,-.57,-1.04,-.73,.333,DARK)
            _wing(1.16,1.979,1.59,1.834,.494,FIN if i==12 else BODY,PI*.25 if i==12 else .0)
            _collar(.71,.102)
        15:
            _shell(4.68,.128,.624)
            _booster()
            _wing(.07,1.851,.8,1.89,.59,FIN,PI*.25)
        16:
            _shell(2.88,.084,.524)
            _wing(1.56,2.,1.89,2.036,.227,METAL,0.,3)
            _collar(.34,.09)
        17:
            _shell(3.1,.108,.402,METAL)
            _wing(1.6,2.004,1.57,2.01,.229,FIN,0.,6)
            _collar(-.53,.125)
            _collar(1.41,.08,METAL)
        18:
            _shell(3.53,.171,.42,DOME)
            _ring(-.95,_r,-.71,.211,BODY)
            _ring(-.71,.211,.14,.211,BODY)
            _ring(.14,.211,.19,_r,METAL)
            _wing(1.46,2.,1.48,2.01,.347,FIN,0.,5)
        20:
            _shell(3.39,.161,.46,DOME,true)
            _wing(1.,1.99,1.42,1.885,.431,FIN)
            _collar(-.73,.13)
        21,22,23:
            _shell(2.86,.091 if i!=23 else .113,.224,GLASS,i!=22)
            _wing(-.48,-.22,-.419,-.274,.201,DARK)
            _wing(1.48,2.,1.63,2.0,.264 if i!=23 else .32,BODY,PI*.25 if i==21 else .0)
            if i==22:_ring(-1.,0.,-.64,.042,METAL,8)
            else:_collar(-.18,.12,DOME)
        25:
            _shell(4.42,.163,.571,GLASS,true)
            _wing(-1.47,.56,.091,.5,.518,FIN)
            _wing(1.34,1.993,1.66,1.963,.482,BODY,PI*.25)
            _collar(.76,.12,METAL)
        27:
            _shell(4.06,.142,.532)
            _wing(-1.14,1.18,-.71,1.08,.268,BODY)
            _wing(1.43,1.95,1.64,1.939,.442,FIN,PI*.25)
            _collar(.26,.108)

# The author meshes have different longitudinal axes; keep the original
# triangles, normalize the game mount, and remap the surface groups.
func _import_glb(perez:bool)->bool:
    var path:=OS.get_environment("PEREZ_GLB" if perez else "POLY_GLB")
    if FileAccess.get_sha256(path)!=(PEREZ if perez else POLY):
        push_error("Use the matching source GLBs from CREDITS.txt")
        return false
    var loader:=GLTFDocument.new()
    var state:=GLTFState.new()
    if loader.append_from_file(path,state)!=OK:return false
    var first:=true
    for part in state.get_meshes():
        var m:Mesh=part.mesh.get_mesh()
        for surface in m.get_surface_count():
            var a:=m.surface_get_arrays(surface)
            var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var normals=a[Mesh.ARRAY_NORMAL]
            var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
            _polys+=indices.size()/3
            var n:=Vector3.ZERO
            for j in indices.size():
                var index:=indices[j]
                var v:=vertices[index]
                if normals!=null:n=normals[index]
                elif j%3==0:n=(vertices[indices[j+2]]-v).cross(vertices[indices[j+1]]-v).normalized()
                var tag:=FIN
                if perez:
                    var z:=ENDS-(v.y+1.98)*.845
                    tag=[DOME if z< -1.435 else METAL,BAND,DARK,BODY][surface]
                    if z>.76 and Vector2(v.x,v.z).length()>.35:tag=FIN
                    _pt(Vector3((v.x+.04)*.635,(v.z+.011)*.635,z),Vector3(n.x/.635,n.z/.635,-n.y/.845).normalized(),tag)
                else:
                    var z:=ENDS-(v.x+11.92)*.283
                    tag=FIN if first else GLASS if z< -1.21 else METAL if z>1.59 else BODY
                    _pt(Vector3(v.z*.198,v.y*.198,z),Vector3(n.z/.198,n.y/.198,-n.x/.283).normalized(),tag)
        first=false
    return _polys>500

func _bake():
    var dir:=OS.get_environment("RACK_MESH_OUT")
    if dir.is_empty() or not DirAccess.dir_exists_absolute(dir):
        push_error("Set an empty RACK_MESH_OUT")
        quit(1)
        return
    for i in range(1,28):
        var target:=dir+"/%02d.res"%i
        if FileAccess.file_exists(target):
            push_error("Use an empty output directory")
            quit(1)
            return
        _polys=0
        _st.clear()
        _st.begin(Mesh.PRIMITIVE_TRIANGLES)
        if i in [14,19]:
            if not _import_glb(i==14):
                quit(1)
                return
        else:_make(i)
        _st.index()
        var mesh:=_st.commit()
        mesh.resource_name="Pylon_%02d"%i
        if _polys<60 or _polys>2000 or ResourceSaver.save(mesh,target,ResourceSaver.FLAG_COMPRESS)!=OK:
            push_error("Mesh bake failed at "+str(i))
            quit(1)
            return
        _total+=_polys
        print("Pylon ",i," / ",_polys," faces / ",mesh.get_aabb())
    print("[Bake] 27 game meshes, ",_total," triangles")
    quit()
