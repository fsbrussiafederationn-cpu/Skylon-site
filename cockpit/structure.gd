extends RefCounted
const Deck=preload("res://cockpit/types.gd")
const MeshKit=preload("res://cockpit/shell.gd")

const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const BLACK:=Color("0b1015")
const EDGE:=Color("39444d")
const IRON:=Color("7e898c")
const SOFT:=Color("232a32")
const ORANGE:=Color("d18732")
const RED:=Color("b33523")
const CREAM:=Color("d3c5a2")
const RUBBER:=Color("15181b")
const LEATHER:=Color("5e3421")
const SEAMS:=Color("41352f")
const ORIGIN:=Vector3(0,-.344,-.798)
const ANGLE:=-.25
const WIDTH:=1.154
const HEIGHT:=.33466
var frame=MeshKit.new()
var vintage:=false
var color:=Color("212833")
var trim:=IRON
var coating:=EDGE
var model:=0

func create(g,root:Node,material:Material):
    var id:=Deck.frame(g)
    model=g.kind
    vintage=model==2
    coating=[Color("67788e"),Color("607083"),Color("dbad45")][model]
    color=Color(Deck.FACE[id])
    trim=[IRON,Color("738987"),Color("c09855")][model]
    if g.get("up")!=null:
        var tilt:=Basis(X,-1.24)
        var knee:=Vector3(-.21,-.37,-.235)
        frame.box(knee,Vector3(.210,.257,.012),BLACK,tilt)
        frame.box(knee+tilt.z*.007,Vector3(.192,.236,.004),Color("142127"),tilt)
        for side in [-1,1]:
            frame.box(knee+tilt.y*.13*side,Vector3(.1,.013,.024),SEAMS,tilt)
    _pod()
    if id in Deck.SQUARE:Deck.brace(id,frame)
    else:_bow(id)
    Deck.brow(id,frame)
    _sides()
    if not g.get("sortie"):_wings()
    frame.finished(root,"Frame",material)

func _pod():
    var b:=Basis(X,ANGLE)
    var panel:Vector3=ORIGIN
    frame.box(panel-b.z*.083,Vector3(WIDTH+.09,HEIGHT+.10,.154),color,b)
    frame.box(panel-b.z*.022,Vector3(WIDTH+.035,HEIGHT+.035,.039),BLACK,b)
    frame.box(Vector3(0,-.827,-.744),Vector3(1.34,.66,.28),SOFT)
    # Beneath the panel the two rudders travel into separate footwells.
    frame.box(Vector3(0,-.955,-.13),Vector3(1.41,.11,1.58),BLACK)
    frame.box(Vector3(0,-.766,-.453),Vector3(.106,.35,.34),EDGE)
    frame.box(Vector3(0,-.627,-.453),Vector3(.12,.078,.35),RUBBER)
    for i in 7:
        frame.tube(Vector3(-.06,-.626,-.322-i*.04),Vector3(.06,-.626,-.322-i*.04),.009,.009,EDGE,6)
    var outer:=.613
    for side in [-1,1]:
        var x:float=outer*side
        frame.box(panel+b.x*x,Vector3(.037,.418,.025),EDGE if not vintage else LEATHER,b)
        frame.box(panel+b.y*(.182*side),Vector3(1.19,.024,.026),RUBBER if not vintage else LEATHER,b)
        for i in 8:
            var at:=panel+b.x*x+b.y*(.157-.045*i)+b.z*.012
            frame.tube(at,at+b.z*.006,.009,.006,trim,6)
        var corners:=[Vector3(.625*side,-.144,-.68),Vector3(.53*side,-.119,-.72),Vector3(.285*side,-.112,-.76),Vector3(.232*side,-.080,-.82),Vector3(0,-.075,-.84)]
        if vintage:corners=[Vector3(.625*side,-.143,-.69),Vector3(.41*side,-.133,-.7),Vector3(.164*side,-.124,-.72),Vector3(0,-.124,-.72)]
        for i in range(1,corners.size()):
            var p:Vector3=corners[i-1]
            var q:Vector3=corners[i]
            frame.quad(p,q,q+Vector3(0,-.02,-.31),p+Vector3(0,-.02,-.31),SOFT)
            frame.quad(p,p-Y*.055,q-Y*.055,q,RUBBER)
            frame.tube(p,q,.017,.017,LEATHER if vintage else BLACK,9)
            frame.tube(p-Y*.023,q-Y*.023,.004,.004,trim,6)
        # Chamfered side vents.
        for j in 7:
            var z:float=-.559+.026*j
            frame.beam(Vector3(side*.51,-.298,z),Vector3(side*.612,-.239,z),.014,.016,IRON if j==0 else EDGE)
    if vintage:
        for i in [107.,1093.]:
            for y in [66.,175.,286.]:_knob(i,y,b,trim)
    elif model==0:
        # Raised display dividers and physical side-key banks.
        for x in [374.,826.]:
            frame.box(ORIGIN+b.x*((x-600)*WIDTH/1200.)+b.z*.011,Vector3(.042,.346,.023),SOFT,b)
            for i in 6:_knob(x,48.+49*i,b,IRON if i%2==0 else EDGE)
    else:
        for x in [-.555,.555]:
            frame.tube(ORIGIN+b.x*x-b.y*.18,ORIGIN+b.x*x-b.y*.18+b.z*.035,.02,.018,trim,8)
    if not vintage:
        # Heat shield and warning stripes across brow.
        for side in [-1,1]:
            for j in 7:
                var pos:=Vector3(side*(.31+j*.024),-.124,-.722-j*.002)
                frame.box(pos,Vector3(.013,.012,.014),ORANGE if j%2==0 else BLACK,Basis(Z,.25))
            frame.box(Vector3(side*.159,-.094,-.755),Vector3(.075,.023,.042),EDGE)
            frame.box(Vector3(side*.159,-.094,-.732),Vector3(.053,.011,.006),Color(.44,.55,.44,.25 if side<0 else .75))

func _knob(x:float,y:float,b:Basis,col:Color):
    var at:=ORIGIN+b.x*((x-600)*WIDTH/1200.)+b.y*((174-y)*HEIGHT/348.)+b.z*.015
    frame.tube(at,at+b.z*.019,.017,.013,BLACK,8)
    frame.tube(at+b.z*.019,at+b.z*.024,.011,.01,col,8)
    frame.box(at+b.z*.025,Vector3(.013,.002,.003),BLACK,b)

func _bow(id:int):
    var rx:float=Deck.RADIUS[id]
    var ry:float=[.69,.75,.622][model]
    var length:float=Deck.ARCH[id]
    var origin:=Vector3(0,-.204,-length)
    for i in 24:
        var a:=PI*i/24.
        var b:=PI*(i+1)/24.
        var p:=origin+Vector3(rx*cos(a),ry*sin(a),.12*sin(a))
        var q:=origin+Vector3(rx*cos(b),ry*sin(b),.12*sin(b))
        frame.tube(p,q,.024,.024,SOFT if not vintage else LEATHER,8)
        frame.tube(p+Z*.02,q+Z*.02,.008,.008,BLACK,6)
        frame.tube(p-Z*.022,q-Z*.022,.006,.006,trim,6)
        if i%2==0:frame.tube(p+Z*.022,p+Z*.032,.009,.008,trim,6)
        if not vintage:
            var aft:=Vector3(0,.026,1.55 if Deck.Fleet.jet(id) else 1.057)
            frame.tube(p+aft,q+aft,.036,.036,SOFT,7)
    if not vintage:
        for side in [-1,1]:
            frame.beam(Vector3(side*.58,-.204,-.755),Vector3(side*.384,-.124,-1.02),.044,.053,BLACK)
            frame.tube(Vector3(side*.555,-.185,-.675),Vector3(side*.55,-.156,-.38),.012,.013,trim)
    # Open biplane cockpit, with diagonal windscreen stays.
    else:
        for side in [-1,1]:
            frame.tube(Vector3(side*.56,-.174,-.42),Vector3(side*.472,.058,-.81),.013,.014,trim,7)
        frame.tube(Vector3(0,-.168,-1.74),Vector3(0,-.211,-.902),.139,.165,coating,20)

func _sides():
    var side_wall:=LEATHER if vintage else SOFT
    for side in [-1,1]:
        var d:=float(side)
        frame.box(Vector3(d*.632,-.58,.133),Vector3(.434,.448,1.392),side_wall)
        frame.box(Vector3(d*.622,-.29,.094),Vector3(.142,.217,1.52),color)
        frame.tube(Vector3(d*.58,-.16,-.71),Vector3(d*.58,-.16,.908),.036,.036,side_wall,10)
        frame.tube(Vector3(d*.552,-.136,-.633),Vector3(d*.552,-.136,.871),.009,.009,trim)
        frame.box(Vector3(d*.481,-.383,-.025),Vector3(.169,.034,1.008),EDGE if not vintage else LEATHER)
        # Each bank has ribbed guard bars so the switches read even at HD.
        for i in 6:
            var z:float=-.491+.148*i
            frame.box(Vector3(d*.49,-.363,z),Vector3(.17,.015,.127),BLACK if not vintage else SEAMS)
            frame.box(Vector3(d*.49,-.352,z+.067),Vector3(.164,.015,.009),trim)
            for j in 2:
                if d<0 and i<4 and j==0:continue
                var p:=Vector3(d*(.45+.079*j),-.341,z)
                if i%3==0:
                    frame.tube(p-Y*.011,p+Y*.018,.024,.019,RUBBER,10)
                    frame.box(p+Y*.021,Vector3(.005,.004,.024),CREAM,Basis(Y,.5*i))
                else:
                    frame.tube(p-Y*.01,p+Y*.025+Z*(.02*(1-2*j)),.009,.007,trim,6)
                    frame.ellipsoid(p+Y*.025+Z*(.02*(1-2*j)),Vector3(.013,.012,.016),RED if i==1 and j==0 else RUBBER)
        # Throttle slot.
        if side<0:
            frame.box(Vector3(-.442,-.333,-.291),Vector3(.057,.025,.298),BLACK)
            for i in 11:
                frame.box(Vector3(-.496,-.316,-.435+i*.027),Vector3(.028 if i%5==0 else .015,.004,.004),ORANGE if i==0 else CREAM)
        # Knee and articulated boot silhouette in footwell.
        frame.ellipsoid(Vector3(d*.217,-.551,-.112),Vector3(.126,.108,.334),Color("414a41"),Basis(X,.097),10)
        frame.tube(Vector3(d*.218,-.551,-.387),Vector3(d*.195,-.615,-.054),.096,.125,Color("303a36"),9)
    frame.box(Vector3(0,-.529,.428),Vector3(.669,.80,.19),RUBBER)
    frame.box(Vector3(0,.015,.428),Vector3(.396,.309,.19),RUBBER)
    frame.box(Vector3(0,-.12,.323),Vector3(.454,.546,.098),SEAMS if vintage else SOFT)
    for side in [-1,1]:
        frame.beam(Vector3(side*.164,-.021,.239),Vector3(side*.307,-.421,.218),.068,.022,Color("4a5242"))
        frame.box(Vector3(side*.226,-.215,.201),Vector3(.084,.052,.025),trim)

func _wings():
    for side in [-1,1]:
        var d:=float(side)
        if vintage:
            for upper in [true,false]:
                var h:=.673 if upper else -1.02
                frame.box(Vector3(d*2.725,h,-1.09),Vector3(5.45,.128,1.73),coating)
                frame.tube(Vector3(d*.399,h,-1.942),Vector3(d*5.45,h,-1.942),.077,.06,coating)
                for j in 12:
                    frame.box(Vector3(d*(.53+j*.411),h+.066*(1. if not upper else -1.),-1.09),Vector3(.03,.012,1.69),Color("b78a37"))
            for z in [-1.52,-.515]:
                frame.tube(Vector3(d*2.75,-.995,z),Vector3(d*3.13,.651,z),.047,.047,SOFT,9)
                frame.tube(Vector3(d*.882,-.923,z),Vector3(d*3.13,.635,z),.009,.009,IRON,5)
            frame.tube(Vector3(d*.606,-.186,-1.221),Vector3(d*.893,.64,-1.422),.028,.028,SOFT,8)
        else:
            var sweep:=4.37 if model==0 else 4.85
            var length:=6.5 if model==0 else 7.6
            var a:=Vector3(d*.52,-.99,-.897)
            var b:=Vector3(d*length,-.91,sweep)
            var c:=Vector3(d*length,-.97,sweep+1.44)
            var e:=Vector3(d*.58,-1.,6.57)
            frame.quad(a,b,c,e,coating)
            
            frame.tube(a,b,.106,.045,coating,6)
            frame.tube(b,c,.061,.05,IRON,6)
            frame.beam(a.lerp(b,.87)+Y*.037,e.lerp(c,.87)+Y*.037,.075,.016,RED)
