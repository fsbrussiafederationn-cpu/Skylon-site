extends SceneTree
# Bake from the project root using godot --headless --script verification/district_bake.gd.
# No procedural noise, erosion or chart generation is needed during gameplay.
const R=preload("res://maps/registry.gd")
const T=preload("res://terrain/terrain.gd")
const MAP=preload("res://terrain/terrain.tscn")
const N:=960
const PITCH:=R.WIDTH/N
const BASE:= [Color("365550"),Color("738d9e"),Color("916f54"),Color("487865"),Color("4c6761")]
const RIDGE:=[Color("a7b6be"),Color("deecff"),Color("d6b883"),Color("939276"),Color("94a4a2")]
const TOP:=[2400.,1100.,760.,600.,760.]
var id:=0
var broad:=FastNoiseLite.new()
var detail:=FastNoiseLite.new()
var sites:Array[Vector2]=[]
var old:T

func _initialize():call_deferred("_build")

func _build():
    broad.frequency=.00021
    broad.fractal_octaves=4
    broad.fractal_gain=.43
    detail.frequency=.00061
    detail.fractal_octaves=3
    for district in R.NAMES.size():
        id=district
        sites.clear()
        for slot in 4:sites.append(R.site(id,slot))
        broad.seed=94047+id*13
        detail.seed=51553+id*11
        old=MAP.instantiate()
        old.baking=true
        old.region=district
        root.add_child(old)
        var raw:=PackedByteArray()
        var tiles:Array[PackedFloat32Array]=[]
        tiles.resize(T.TILES*T.TILES)
        old.outer_sizes.resize(T.TILES*T.TILES)
        for z in T.TILES:
            for x in T.TILES:
                var side:=T.width_at(x,z)
                if side==0:continue
                var p:=Vector2(x,z)*T.WIDE-Vector2.ONE*T.HALF
                var data:=PackedFloat32Array()
                for j in side:
                    for i in side:
                        var v:=p+Vector2(i,j)*(T.WIDE/(side-1))
                        if side==51 and absf(v.x)==18000. and j%2:
                            data.append((_height(v+Vector2.UP*60)+_height(v+Vector2.DOWN*60))*.5)
                        elif side==51 and absf(v.y)==18000. and i%2:
                            data.append((_height(v+Vector2.LEFT*60)+_height(v+Vector2.RIGHT*60))*.5)
                        else:data.append(_height(v))
                tiles[z*T.TILES+x]=data
                old.outer_sizes[z*T.TILES+x]=side
                raw.append_array(data.to_byte_array())
        old.outer=tiles
        var atlas:=_chart()
        var out:=FileAccess.open("res://terrain/district%d.bin"%id,FileAccess.WRITE)
        out.store_32(atlas.size())
        out.store_buffer(atlas)
        out.store_32(raw.size())
        out.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
        print(R.NAMES[id]," chart+height bytes: ",out.get_position())
        out.close()
        old.free()
    quit()

func _height(p:Vector2)->float:
    var d:=maxf(absf(p.x),absf(p.y))-T.CORE
    var edge:=p.clamp(-Vector2.ONE*T.CORE,Vector2.ONE*T.CORE)
    if d<=0.:return old.ground_height(p.x,p.y)
    var ridge:=broad.get_noise_2dv(p)
    var grain:=detail.get_noise_2dv(p)
    var h:=0.
    match id:
        0:h=94.+1850.*pow(1.-absf(ridge),2.7)+grain*225.
        1:h=100.+ridge*713.+grain*108.
        2:h=185.+ridge*292.+grain*77.+38.*cos(p.x*.0042+grain*3.+p.y*.0028)
        3:h=-138.+ridge*440.+grain*35.
        4:h=58.+ridge*389.+grain*51.
    if id==0:h=maxf(h,24.)
    if d<2800.:
        var anchor:=old.ground_height(edge.x,edge.y)
        h=lerpf(anchor+grain*d*.095,h,smoothstep(0.,2800.,d))
    for k in sites.size():
        var delta:Vector2=(p-sites[k]).abs()
        if delta.x>3300. or delta.y>3300.:continue
        var core:float=[1190.,536.,510.,817.][k]
        var norm:=maxf(delta.x,delta.y)*.65+delta.length()*.35
        var blend:=smoothstep(core,core+1830.,norm)
        var level:float=R.LEVEL[id][k]
        if k==3:level-=minf(level*.74,61.)*(1.-smoothstep(528.,703.,delta.x))
        h=lerpf(level,h,blend)
    return snappedf(maxf(-233.,h),.0625)

func _chart()->PackedByteArray:
    var heights:=PackedFloat32Array()
    for y in range(-1,N+1):
        for x in range(-1,N+1):
            heights.append(old.ground_height((x+.5)*PITCH-R.HALF,(y+.5)*PITCH-R.HALF))
    var relief:=Image.create_empty(N,N,false,Image.FORMAT_RGB8)
    var sun:=Vector3(-.69,.55,-.67).normalized()
    for y in N:
        for x in N:
            var i:=(y+1)*(N+2)+x+1
            var h:=heights[i]
            var d:=Vector2(heights[i+1]-heights[i-1],heights[i+N+2]-heights[i-N-2])
            var normal:=Vector3(-d.x*1.35,2.*PITCH,-d.y*1.35).normalized()
            var brightness:=.58+normal.dot(sun)*.81
            var color:Color=BASE[id].lerp(RIDGE[id],smoothstep(0.,TOP[id],h))
            var contour:=absf(fposmod(h+125.,250.)-125.)/maxf(1.,d.length()*.5)
            if h>100.:brightness+=.155*(1.-smoothstep(.0,.8,contour))
            color=Color("101e2b").lerp(color,clampf(brightness,.12,1.42))
            if h< -12.:
                color=Color("498c9e").lerp(Color("153a55"),smoothstep(-12.,-88.,h))
                if h> -16.:color=color.lightened(.23)
            relief.set_pixel(x,y,color)
    return relief.save_jpg_to_buffer(.91)
