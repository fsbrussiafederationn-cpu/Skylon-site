extends RefCounted
## Visual profiles in the existing fleet order. Instrument families share
## readers, never their calibration. Coordinates are in the authored model.
const Fleet=preload("res://fleet/catalog.gd")
const EYES:=[
    Vector3(0,3.546,-4.16),Vector3(0,3.395,-4.682),Vector3(0,2.52,-.65),
    Vector3(0,2.98,-2.62),Vector3(0,3.21,-2.9),Vector3(-.31,3.39,-2.14),
    Vector3(0,2.68,-.47),Vector3(0,2.15,.28),Vector3(-.29,1.98,-.99),
    Vector3(0,2.06,.22),Vector3(-.26,2.56,-1.06),Vector3(0,3.54,-5.24),
    Vector3(0,3.36,-5.07),Vector3(0,3.67,-4.75),Vector3(0,3.24,-3.84),
    Vector3(-.37,3.75,-4.96),Vector3(-.48,3.74,-5.36)]
const FACE:=[
    "243041","2a454e","693f27","263228","405053","53685a",
    "2d3237","293c54","655d50","603b26","303f4b","30636a",
    "234958","353741","3f5b62","414935","374444"]
const INK:=[
    "82ef9b","9ddaff","e7c181","b4ee8f","9debdb","eddaaf",
    "ffe696","f7f1dc","ffcf88","dfb378","91d7fb","a8edb8",
    "9ae0fd","9fefb4","a7f3da","ece2bb","e2e8dd"]
const PANEL:=[
    "EAGLE","БЕЛКА","DUSTER","LONG BOW","НОЧНОЙ","СЕВЕР",
    "ПОЛЕ","СПОРТ","ПОЛЮС","КЛЕВЕР","ТУРБО","ФЛАНКЕР",
    "ИРБИС","TOMCAT","ВЕКТОР","FORTRESS","CATALINA"]
const ARCH:=[.67,.70,.82,.643,.694,.80,.76,.635,.86,.75,.812,.708,.743,.64,.694,.893,.905]
const RADIUS:=[.575,.653,.525,.587,.605,.83,.66,.49,.8,.53,.715,.59,.65,.53,.55,.81,.89]
const VINTAGE:=[2,5,6,7,8,9,10,15,16]
const TWIN:=[0,1,3,4,11,12,13,15,16]
const YOKES:=[5,8,10,15,16]
const SQUARE:=[3,4,5,8,10,15,16]
const SINGLE:=[2,6,7,9]
const GLASS:=[1,4,10,12]
const COMBINER:=[0,1,3,4,7,10,11,12,13,14]

static func frame(g)->int:
    return clampi(g.vehicle_id() if g.has_method("vehicle_id") else g.kind,0,Fleet.COUNT-1)

static func brace(frame_id:int,kit):
    var wide:float=RADIUS[frame_id]
    var depth:float=ARCH[frame_id]
    var a:=Vector3(0.,-.195,-depth)
    var steel:=Color("616663")
    var edge:=Color("151d24")
    var col:=Color(FACE[frame_id])
    var central:=frame_id in [4,5,8,15,16]
    for i:float in [-1.,1.]:
        var foot:=a+Vector3(wide*i,0.,0.)
        var top:=a+Vector3(wide*.65*i,.543,depth*.34)
        var corner:=a+Vector3(wide*.47*i,.621,depth*.47)
        kit.beam(foot,top,.061,.085,edge)
        kit.beam(top,corner,.065,.09,edge)
        kit.beam(foot+Vector3.RIGHT*i*.019,top+Vector3.RIGHT*i*.019,.026,.097,col)
        kit.beam(top,Vector3(i*wide*.86,.34,.33),.049,.074,edge)
        kit.beam(foot,Vector3(i*wide,-.091,.39),.057,.042,col)
        for j in 6:
            var h:=foot.lerp(top,j/6.)+Vector3.BACK*.045
            kit.tube(h,h+Vector3.BACK*.009,.005,.006,steel,5)
    kit.beam(a+Vector3(-wide*.47,.621,depth*.47),a+Vector3(wide*.47,.621,depth*.47),.081,.105,edge)
    if central:
        var lower:=Vector3(0.,-.13,-depth-.073)
        var upper:=Vector3(0.,.425,-depth*.535)
        kit.beam(lower,upper,.024,.038,edge)
        kit.beam(lower,upper,.026,.014,steel)
    if Fleet.rotor(frame_id):
        # Overhead breaker panel and the braced sides of the windscreen.
        kit.box(Vector3(.01,.368,-.216),Vector3(.428,.083,.433),edge)
        for k in 6:
            kit.box(Vector3(-.153+k*.059,.321,-.416),Vector3(.038,.013,.024),steel)
            kit.tube(Vector3(-.153+k*.059,.327,-.417),Vector3(-.153+k*.059,.308,-.408),.005,.007,Color("d59337"))
        kit.beam(Vector3(-.44,-.12,-.726),Vector3(-.12,-.09,-.779),.017,.014,edge)

static func brow(id:int,kit):
    if id not in COMBINER:return
    var w:=.138 if id in [0,11,13,14] else .176
    var base:=Vector3(0.,-.115,-.833)
    kit.box(base,Vector3(w*2.35,.032,.113),Color("192127"))
    for s:float in [-1.,1.]:
        var pos:=base+Vector3(s*w,.0,0.)
        kit.beam(pos,pos+Vector3(s*.009,.132,-.064),.011,.013,Color("232d34"))
        kit.beam(pos+Vector3(s*.009,.132,-.064),pos+Vector3(s*.001,.144,-.07),.01,.012,Color("384449"))

static func grip(id:int,kit):
    if id in YOKES:
        kit.beam(Vector3(-.206,.292,.0),Vector3(.073,.292,.0),.035,.037,Color("292c2e"))
        for side in [-.206,.069]:
            kit.tube(Vector3(side,.208,0.),Vector3(side,.359,0.),.026,.028,Color("1a2026"),10)
            kit.tube(Vector3(side,.351,0.),Vector3(side,.369,0.),.025,.021,Color("737878"))
    elif Fleet.rotor(id):
        kit.box(Vector3(.027,.337,0.),Vector3(.064,.061,.073),Color("344039"))
        kit.tube(Vector3(.047,.372,0.),Vector3(.047,.39,0.),.012,.011,Color("b23c24"),7)

static func power(id:int,kit):
    if Fleet.rotor(id):
        kit.beam(Vector3(0.,-.048,.248),Vector3(.0,.118,0.),.038,.047,Color("343e3e"))
        kit.box(Vector3(.0,.118,-.081),Vector3(.084,.052,.109),Color("242826"))
        for k in 3:kit.box(Vector3(.0,.144,-.054-k*.029),Vector3(.056,.013,.011),Color("b9844e"))
    elif id in TWIN:
        for i in (4 if id==15 else 2):
            var x:float=(float(i)-.5)*.043
            kit.beam(Vector3(x,.0,-.013),Vector3(x,.094,-.046),.014,.016,Color("777f85"))
            kit.box(Vector3(x,.097,-.052),Vector3(.034,.064,.043),Color("282f36"))
            kit.box(Vector3(x,.131,-.052),Vector3(.024,.006,.02),Color("d39e53"))
