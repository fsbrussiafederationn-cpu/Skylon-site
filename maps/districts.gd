extends RefCounted
## Buildings share the regional material, sector batches, and collision grid.
## The terrain baker levels these four footprints before the flight loads.
const R=preload("res://maps/registry.gd")
const WALL:=Color("928a79")
const IVORY:=Color("d9d4c4")
const ROAD:=Color("3a424c")
const DARK:=Color("333940")
const TILE:=Color("a35a40")
const STONE:=Color("797262")
const GLASS:=Color("608293")
const GOLD:=Color("deb77b")
var world
var rng:=RandomNumberGenerator.new()
var local:=Color.WHITE
var id:=0

func build(regions):
    world=regions
    id=world.region
    rng.seed=69723+id
    local=[Color("748355"),Color("c5d0d5"),Color("b59363"),Color("477056"),Color("61785e")][id]
    for i in R.SITES.size():
        var pt:=R.site(id,i)
        var p:Vector3=world._site(pt.x,pt.y)
        world.features[R.LABELS[id][i]]=p
        match i:
            0:_city(p)
            1:_citadel(p)
            2:_observatory(p)
            3:_aqueduct(p)
        _groves(p,i)

func _groves(p:Vector3,slot:int):
    # Sparse bands of locally culled trees break up the bare edges of each site.
    if id==2:return
    var radius:float=[1300.,710.,620.,760.][slot]
    for i in 12:
        var a:=i*TAU/12.+rng.randf_range(-.21,.21)
        var v:=p+Vector3(sin(a),0,cos(a))*radius*rng.randf_range(.92,1.32)
        for j in 17:
            var x:=v.x+rng.randf_range(-99.,99.)
            var z:=v.z+rng.randf_range(-95.,95.)
            var h:float=world._height(x,z)
            if h< -8. or (slot==3 and absf(p.z-z)<35.):continue
            var crown:=rng.randf_range(12.,24.)
            var shade:=Color("223923").lerp(local,.38 if id==1 else rng.randf_range(.07,.34))
            world._solid(Vector3(x,h+crown*.38,z),Vector3(crown*.56,crown,crown*.56),shade,0.,2)


func _tree(p:Vector3):
    var h:=rng.randf_range(10.,19.)
    world._solid(p+Vector3.UP*h*.48,Vector3(1.7,h,1.7),DARK)
    world._solid(p+Vector3.UP*h*.81,Vector3(9,h,9),local.darkened(.29),0.,2 if id in [0,1] else 4)

func _city(p:Vector3):
    # Eight by eight blocks with continuous avenues and four separate plots.
    var roof:Color=[DARK,IVORY,TILE,Color("569499"),GLASS][id]
    world._solid(p,Vector3(1324,.50,1324),ROAD)
    for i in range(-4,5):
        for j in [-1,1]:
            world._solid(p+Vector3(i*160+j*.8,.30,0),Vector3(.32,.08,1323),GOLD)
            world._solid(p+Vector3(0,.35,i*160+j*.8),Vector3(1323,.08,.32),GOLD)
    for x in range(-4,4):
        for z in range(-4,4):
            var b:=p+Vector3(x*160+80,.58,z*160+80)
            var park:bool=(x==-1 and z in [0,-1]) or rng.randf()<.12
            world._solid(b,Vector3(136,.84,136),local if park else WALL)
            if park:
                world._solid(b+Vector3.UP*.56,Vector3(8,.4,136),IVORY)
                world._solid(b+Vector3.UP*.60,Vector3(136,.4,8),IVORY)
                for k in 8:
                    _tree(b+Vector3(rng.randf_range(14.,55.)*(-1 if k%2 else 1),.43,rng.randf_range(-57.,57.)))
                continue
            for sx in [-1,1]:
                for sz in [-1,1]:
                    var q:=b+Vector3(32*sx,.42,32*sz)
                    var radius:=Vector2(q.x-p.x,q.z-p.z).length()
                    var height:=rng.randf_range(24.,61.)+rng.randf_range(58.,155.)*(1.-smoothstep(80.,660.,radius))
                    var w:=rng.randf_range(29.,52.)
                    var d:=rng.randf_range(30.,54.)
                    var tint:Color=[GLASS,IVORY,WALL,roof,DARK][rng.randi_range(0,4)]
                    world._solid(q+Vector3(1.,.07,.6),Vector3(w+9,.2,d+8),ROAD)
                    world._block(q+Vector3.UP*(height*.5),Vector3(w,height,d),tint,.62)
                    world._solid(q+Vector3.UP*(height+1.),Vector3(w+1.6,2.,d+1.6),roof)
                    if height>97.:
                        world._block(q+Vector3.UP*(height+10.),Vector3(w*.67,18.,d*.67),tint,.66)
                        world._solid(q+Vector3.UP*(height+24.),Vector3(2.,11.,2.),GLASS)
                        world._solid(q+Vector3.UP*(height+30.),Vector3(1.5,1.8,1.5),TILE,.98)
                    elif rng.randf()<.4:
                        world._solid(q+Vector3.UP*(height+4.),Vector3(w*.41,4.,d*.48),IVORY)
    # A clock tower and low glass rotunda in the central square.
    var civic:=p+Vector3(-80,1.,80)
    world._solid(civic+Vector3.UP*.5,Vector3(94,2,94),WALL,0.,1)
    world._solid(civic+Vector3.UP*18,Vector3(71,36,71),GLASS,.65,1)
    world._solid(civic+Vector3.UP*36,Vector3(74,7,74),DARK,0.,1)
    world._solid(civic+Vector3.UP*37,Vector3(60,40,60),TILE,0.,4)
    world._register(civic+Vector3.UP*27,Vector3(61,56,61))
    civic.z-=160.
    world._block(civic+Vector3.UP*48,Vector3(35,96,35),WALL,.61)
    world._block(civic+Vector3.UP*110,Vector3(42,32,42),TILE,.49)
    world._solid(civic+Vector3.UP*144,Vector3(65,49,65),GLASS,0.,3,Basis(Vector3.UP,PI*.25))
    world._register(civic+Vector3.UP*141,Vector3(31,43,31))
    for k in 4:
        var face:=Basis(Vector3.UP,k*PI*.5)
        var disc:=civic+face*Vector3(0,110,21.5)
        world._solid(disc,Vector3(24,1,24),IVORY,0.,1,face*Basis(Vector3.RIGHT,PI*.5))
        world._beam(disc+face*Vector3.BACK,disc+face*Vector3(0,9,1),2.,DARK)
        world._beam(disc+face*Vector3.BACK,disc+face*Vector3(-6,4,1),2.,DARK)
    # Suburban edge with tiled houses and low workshops.

    for sign_x in [-1,1]:
        var row:=p+Vector3(783*sign_x,.1,0)
        world._solid(row,Vector3(18,.27,1120),ROAD)
        for end in [-1,1]:
            world._solid(p+Vector3(720*sign_x,.1,end*480),Vector3(131,.31,18),ROAD)
        for k in range(-7,8):
            if abs(k)!=7:world._cabin(row+Vector3(-53*sign_x,0,k*72),rng.randf_range(35.,49.),IVORY,roof)
            _tree(row+Vector3(-32*sign_x,0,k*72+27))
        for k in range(-2,3):
            var q:=row+Vector3(79*sign_x,0,k*142)
            world._block(q+Vector3.UP*13,Vector3(92,26,101),WALL,.61)
            world._solid(q+Vector3.UP*27,Vector3(95,2,104),DARK)
            for s in 3:world._solid(q+Vector3(0,29,(s-1)*21),Vector3(79,2,8),GLASS)

func _citadel(p:Vector3):
    var stone:Color=STONE.lerp(local,.19)
    world._solid(p,Vector3(195.,1.4,346.),WALL.darkened(.22),.51)
    world._solid(p,Vector3(480.,1.,45.),STONE,.51)
    for k in 5:world._solid(p+Vector3(0,1.1+k*.8,140-k*5),Vector3(91.-k*2,2.,5.),WALL,.53)
    # Interrupted ramparts: collision is per surviving section, never a box
    # spanning the ruined courtyard, missing walls, or open gates.
    for side in 4:
        var along:=Vector3.RIGHT.rotated(Vector3.UP,side*PI*.5).round()
        var outward:=along.cross(Vector3.UP)
        var dim:=along.abs()*28.+outward.abs()*9.
        for j in range(-8,9):
            if abs(j)<2 or rng.randf()<.26:continue
            var b:=p+outward*238+along*(j*28)
            var h:=rng.randf_range(8.,43.)
            world._block(b+Vector3.UP*h*.5,dim+Vector3.UP*h,stone,.51)
            for k in [-1,0,1]:
                if rng.randf()<.35:continue
                world._block(b+Vector3.UP*(h+2.7)+along*k*9,Vector3(5,5.4,5),WALL)
        var tower:=p+(outward+along)*238
        var ht:float=[67.,24.,47.,92.][side]
        world._solid(tower+Vector3.UP*ht*.5,Vector3(54,ht,54),stone,.51,1)
        world._register(tower+Vector3.UP*ht*.5,Vector3(48,ht,48))
        world._solid(tower+Vector3.UP*(ht+.25),Vector3(44,1,44),DARK,0.,1)
        for arc in 9:
            if arc<side+1:continue
            var extension:=rng.randf_range(3.,16.)
            var center:=tower+Vector3.UP*(ht+extension*.5)+Vector3.BACK.rotated(Vector3.UP,TAU*arc/9.)*23
            world._block(center,Vector3(8,extension,8),WALL)
    # Remains of the great hall. Tilted lintels and scattered column drums.
    for s in [-1,1]:
        for i in range(-4,5):
            var base:=p+Vector3(51*s,0,i*38)
            var h:=53. if i>0 else rng.randf_range(5.,40.)
            world._block(base+Vector3.UP*h*.5,Vector3(11,h,11),WALL,.53)
            world._solid(base+Vector3.UP*h,Vector3(15,3,15),stone)
            if i>=2:world._block(base+Vector3(0,h+3,-19),Vector3(11,7,38),WALL)
            if i<0:world._beam(base+Vector3.UP*h,base+Vector3(20*s,2,-24),7.,stone)
    for k in 10:
        var bend:=k*PI/10.
        var a:=Vector3(cos(bend)*45.,sin(bend)*44.+55.,76.)
        var b:=Vector3(cos(bend+PI/10.)*45.,sin(bend+PI/10.)*44.+55.,76.)
        world._beam(p+a,p+b,13.,stone,.52)
        world._register(p+(a+b)*.5,(a-b).abs()+Vector3(10,10,10))
    for k in 132:
        var a:=rng.randf_range(.0,TAU)
        var q:=p+Vector3(sin(a),0,cos(a))*rng.randf_range(86.,395.)
        var size:=rng.randf_range(4.,14.)
        world._solid(q+Vector3.UP*(size*.15),Vector3(size,size*.73,size*1.6),stone.darkened(rng.randf()*.33),.37,0,Basis.from_euler(Vector3(.17,a,-.32)))
        world._register(q+Vector3.UP*(size*.24),Vector3(size,size*.6,size))

func _observatory(p:Vector3):
    var accent:=Color("996451") if id!=2 else GLASS
    world._solid(p+Vector3(0,.15,18),Vector3(483,.31,275),WALL)
    for k in [-1,1]:
        world._solid(p+Vector3(132*k,.55,27),Vector3(16,.49,277),ROAD)
        world._solid(p+Vector3(0,.57,96*k),Vector3(281,.55,16),ROAD)
    for i in 3:
        var c:=p+Vector3((i-1)*160,0,0 if i==1 else 77)
        var span:=96. if i==1 else 55.
        world._solid(c+Vector3.UP*16,Vector3(span,32,span),IVORY,.6,1)
        world._solid(c+Vector3.UP*34,Vector3(span,span,span),accent,0.,4)
        for k in range(-6,6):
            var a:=Vector3(sin(k*PI/12.),cos(k*PI/12.),0)*span*.506
            var b:=Vector3(sin((k+1)*PI/12.),cos((k+1)*PI/12.),0)*span*.506
            world._beam(c+Vector3.UP*34+a,c+Vector3.UP*34+b,4.,DARK)
        world._solid(c+Vector3.UP*34,Vector3(span+3,4,span+3),DARK,.3,1)
        world._register(c+Vector3.UP*(17+span*.25),Vector3(span*.84,34+span*.5,span*.84))
    for j in 6:
        world._cabin(p+Vector3(-225+j*90,0,-167),53.,WALL,DARK)
    world._solid(p+Vector3(0,.05,-117),Vector3(545,.18,21),ROAD)
    for j in 36:_tree(p+Vector3(rng.randf_range(-330.,330.),0,210.+rng.randf_range(-50.,50.)))

func _aqueduct(p:Vector3):
    var deck:Vector3=p+Vector3.UP*(R.LEVEL[id][3]-p.y+14.)
    world._block(deck,Vector3(1360.,8.,29.),STONE,.39)
    world._solid(deck+Vector3.UP*4,Vector3(1360.,.8,26.),ROAD)
    for side in [-1,1]:
        var a:=deck+Vector3(side*679.,0,0)
        for j in range(1,7):
            var b:=deck+Vector3(side*(679.+j*48.),0.,0.)
            b.y=lerpf(deck.y,world._height(b.x,b.z)-4.,j/6.)
            var run:=b-a
            var mid:Vector3=(a+b)*.5
            var rot:=Basis(Vector3.BACK,atan2(run.y,run.x))
            world._solid(mid,Vector3(run.length()+1.,8.,29.),STONE,.51,0,rot)
            world._solid(mid+Vector3.UP*4,Vector3(run.length()+1.,.8,26.),ROAD,.0,0,rot)
            world._register(mid,Vector3(48.,absf(run.y)+8.,29.))
            a=b
    for k in range(-8,9):
        var b:=deck+Vector3(k*80,0,0)
        var h:float=b.y-world._height(b.x,b.z)
        world._block(b-Vector3.UP*(h*.5+3.),Vector3(16.,h+6.,23.),WALL,.31)
        for s in [-1,1]:
            world._beam(b+Vector3(0,-29.,0),b+Vector3(s*30,-4.,0),9.,WALL)
            world._solid(b+Vector3(0,6.,s*13),Vector3(80,4.,2.),WALL)
