extends RefCounted
## Removable service tags. Fit to original triangle surfaces only when an
## owned machine is selected. No physics bodies or extra work in flight.
const Fleet=preload("res://fleet/catalog.gd")
const History=preload("res://sortie/service_history.gd")
const Kit=preload("res://cockpit/shell.gd")
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const LIMIT:=3
const ROWS:=41
const HEIGHT:=-1000.
var marks:Dictionary={}
var layer:Node3D
var tile:Mesh
var steel:StandardMaterial3D

func _init():
    steel=StandardMaterial3D.new()
    steel.vertex_color_use_as_albedo=true
    steel.metallic=.466
    steel.roughness=.54

func update(g,model):
    marks.clear()
    if is_instance_valid(layer):layer.free()
    var id:int=model.model_id
    var entries:Array=History.entry(g,id).list
    if entries.is_empty() or not g.sortie.data.patches:return
    var hull:=model.find_child("Body",true,false) as MeshInstance3D
    if not hull or not hull.mesh:return
    layer=Node3D.new()
    layer.name="ServiceTags"
    model.add_child(layer)
    var occupied:=0
    var extended:=id==13
    for i in entries.size():
        var row:Dictionary=entries[i]
        if row.repairs==0:continue
        var side:=1 if row.mask & 42 else -1
        if row.mask & 21:side=-1
        var slot:=int(side>0)
        if occupied & (1<<slot):slot+=2
        if occupied & (1<<slot):
            slot=0
            while occupied & (1<<slot):slot+=1
            side=1 if slot%2 else -1
        var skin:=hull
        if extended:
            var other:=model.find_child("Port" if side<0 else "Starboard",true,false) as MeshInstance3D
            if other:skin=other
        var t:Transform3D=model.global_transform.affine_inverse()*skin.global_transform
        var ratio:=.58 if slot<2 else .771
        var radius:float=Fleet.SPAN[id]*.5
        if Fleet.rotor(id):
            radius=hull.get_aabb().size.x*.5
            ratio=.757 if slot<2 else .453
        if extended:radius=9.18
        var width:=clampf(radius*.133,.42,1.08)
        var at:=_anchor(skin,t,radius*side*ratio,width)
        if at==Transform3D.IDENTITY:continue
        occupied|=1<<slot
        var m:=_plate(row.date,at,width)
        marks[i]=m
        if marks.size()>=LIMIT:break

# Trace two parallel strips to pick a wide, nearly planar area. Find the
# normal from neighbouring hits, rather than from tiny bevel triangles.
func _anchor(skin:MeshInstance3D,t:Transform3D,x:float,width:float)->Transform3D:
    var strip:=PackedFloat32Array()
    strip.resize(ROWS*3)
    strip.fill(HEIGHT)
    var span:=skin.get_aabb().size.z
    var start:=skin.get_aabb().position.z
    var step:=span/(ROWS-1)
    var space:=width*.431
    var points:=skin.mesh.get_faces()
    var tx:float=(t.affine_inverse()*Vector3(x,0.,0.)).x
    for j in range(0,points.size()-2,3):
        var a:=points[j]
        var b:=points[j+1]
        var c:=points[j+2]
        var x0:=minf(a.x,minf(b.x,c.x))
        var x1:=maxf(a.x,maxf(b.x,c.x))
        if x1<tx-space or x0>tx+space:continue
        var n0:=maxi(0,ceili((minf(a.z,minf(b.z,c.z))-start)/step))
        var n1:=mini(ROWS-1,floori((maxf(a.z,maxf(b.z,c.z))-start)/step))
        for r in 3:
            var u:=tx+(r-1)*space
            if u<x0 or u>x1:continue
            for n in range(n0,n1+1):
                var p=Geometry3D.ray_intersects_triangle(Vector3(u,30.,start+n*step),Vector3.DOWN,a,b,c)
                if p!=null:
                    var index:=n*3+r
                    strip[index]=maxf(strip[index],p.y)
    var best:=INF
    var ans:=Transform3D.IDENTITY
    for n in range(1,ROWS-1):
        var i:=n*3+1
        var pos:=Vector3(tx,strip[i],start+n*step)
        if pos.y<=HEIGHT or strip[i-1]<=HEIGHT or strip[i+1]<=HEIGHT:continue
        if strip[i-3]<=HEIGHT or strip[i+3]<=HEIGHT:continue
        var ax:=Vector3(2.*space,strip[i+1]-strip[i-1],0.).normalized()
        var az:=Vector3(0.,strip[i+3]-strip[i-3],2.*step).normalized()
        var normal:=az.cross(ax).normalized()
        var curvature:=absf(strip[i+1]+strip[i-1]-2.*pos.y)+absf(strip[i-3]+strip[i+3]-2.*pos.y)
        var score:float=curvature*52.+(1.-normal.y)*5.+absf(float(n)/ROWS-.58)*.44-pos.y*.03
        if score<best:
            best=score
            ans=t*Transform3D(Basis(ax,normal,ax.cross(normal)),pos)
    return ans

func _plate(date:String,frame:Transform3D,width:float)->MeshInstance3D:
    var mark:MeshInstance3D
    if not tile:
        var k:=Kit.new()
        k.box(Vector3(0,.004,0),Vector3(1.,.026,.482),Color("2d3539"))
        k.box(Vector3(0,.019,0),Vector3(.986,.012,.467),Color("a7a596"))
        k.box(Vector3(0,.026,-.094),Vector3(.79,.004,.064),Color("876347"))
        for j in 8:
            for z:float in [-.189,.189]:
                var p:=Vector3(lerpf(-.45,.45,j/7.),.025,z)
                k.tube(p,p+.009*Vector3.UP,.017,.013,Color("3b4146"),6,false)
        mark=k.finished(layer,"Tag",steel)
        tile=mark.mesh
    else:
        mark=MeshInstance3D.new()
        mark.mesh=tile
        mark.material_override=steel
        layer.add_child(mark)
    mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mark.transform=frame.scaled_local(Vector3.ONE*width)
    var stamp:=Label3D.new()
    stamp.text=History.local_date(date)
    stamp.font=FONT
    stamp.modulate=Color("141c22")
    stamp.outline_size=0
    stamp.font_size=52
    stamp.pixel_size=.0035
    stamp.rotation.x=-PI*.5
    stamp.position=Vector3(0.,.031,.055)
    stamp.double_sided=false
    mark.add_child(stamp)
    return mark
