extends RefCounted
## Local panel fatigue for both sides of the match. Game units, independent
## of remaining lives. A loose tip may fail several turns after the hit.
const Fleet=preload("res://fleet/catalog.gd")
const Sections=preload("res://sortie/sections.gd")
const TIP:=0
const ROOT:=2
const FLAP:=4
const FIN:=6
const WINDOW:=7
const MOTOR:=8
const LEG:=10
const DISH:=11
const TANK:=12
const SERVO:=13
const RADIO:=14
const BUS:=15
const LABELS:=["Левая законцовка","Правая законцовка","Левая консоль","Правая консоль","Левый закрылок","Правый закрылок","Хвост","Фонарь","Левый двигатель","Правый двигатель","Стойки","Радар","Топливный бак","Гидравлика","Связь","Электрика"]
const SIDE:=["Л","П"]
const HAND:=[-1.,1.]
var wear:=PackedFloat32Array()
var strain:=PackedFloat32Array()
var jam:=Vector2(2.,2.)
var stuck:=Vector2(-1.,-1.)
var detached:=0
var roll_bias:=0.
var lift:=1.
var response:=1.
var frame:=0
var total:=0
var last:=-1
var last_local:=Vector3.ZERO
var _load_side:=0

func _init():
    wear.resize(LABELS.size())
    strain.resize(5)

func reset(id:int):
    frame=id
    wear.fill(0.)
    strain.fill(0.)
    jam=Vector2(2.,2.)
    stuck=Vector2(-1.,-1.)
    detached=0
    roll_bias=0.
    lift=1.
    response=1.
    total=0
    last=-1
    last_local=Vector3.ZERO

static func twin(id:int)->bool:
    return id in [0,1,3,4,11,12,13,15,16]

func classify(q:Vector3)->int:
    var side:=int(q.x>0.)
    var z:float=q.z/Fleet.LENGTH[frame]
    var ratio:float=absf(q.x)/(2.75 if Fleet.rotor(frame) else Fleet.SPAN[frame]*.5)
    if z>.30:return FIN
    if ratio>.71 and frame!=13:return TIP+side
    if ratio>.32 or frame==13 and absf(q.x)>2.43:
        if z>.157 and not Fleet.rotor(frame):return FLAP+side
        return ROOT+side
    if z<-.347:return DISH if Fleet.jet(frame) else MOTOR
    if q.y<.94 and z>-.27:return LEG
    if z<-.095 and q.y>Fleet.HEIGHT[frame]*.52:return WINDOW
    if z>.1 or (not twin(frame) and z<-.22):return MOTOR+side if twin(frame) else MOTOR
    if z<-.155:return RADIO if q.x>0. else BUS
    return SERVO if q.y<1.38 else TANK

func lost(part:int)->bool:
    return (detached & (1<<part))!=0

func missing(side:int)->bool:
    return lost(Sections.INNER+side)

func mark(part:int,power:float,local:Vector3,stick_x:float,flaps:Vector2):
    if power<=0. or part<0 or part>=wear.size():return
    total+=1
    last=part
    last_local=local
    var i:=part%2
    wear[part]=minf(125.,wear[part]+power)
    if part<FLAP:
        if maxf(wear[i],wear[ROOT+i])>=46. and jam[i]>1.:jam[i]=clampf(stick_x,-1.,1.)
        if wear[ROOT+i]>=63. and stuck[i]<0.:stuck[i]=flaps[i]
    elif part<FIN:
        if wear[part]>=32. and stuck[i]<0.:stuck[i]=flaps[i]
        wear[ROOT+i]=minf(107.,wear[ROOT+i]+power*.24)
    refresh()

func refresh():
    lift=1.
    response=1.
    roll_bias=0.
    for i in 2:
        var cut:=missing(i)
        var clipped:=lost(Sections.OUTER+i)
        var penalty:=.407 if cut else .091 if clipped else minf(.064,wear[i]*.00032+wear[ROOT+i]*.00051)
        if Fleet.rotor(frame):penalty*=.24
        lift-=penalty
        roll_bias+=HAND[i]*penalty*1.94
        if cut:response-=.43
        elif clipped or jam[i]<=1.:response-=.25
    if lost(Sections.TAIL):response*=.55

func limit(i:int)->float:
    return maxf(.21,1.-(wear[ROOT+i]*.0067+wear[i]*.0041+wear[FLAP+i]*.0017))

func load_step(dt:float,load_g:float,max_g:float,roll:float):
    if max_g<=0.:return
    var effort:=absf(load_g)*(1.36 if load_g<0. else 1.)/max_g
    for i in 2:
        if missing(i):continue
        var fraction:float=effort*(1.+roll*HAND[i]*.17)/limit(i)
        # Allow a short transient over the limit. No frame-rate-dependent dice.
        var extra:=maxf(0.,fraction-1.)
        strain[i]=clampf(strain[i]+dt*(extra*1.54 if extra>0. else -.54),0.,1.1)
        if strain[i]>=1.:
            strain[i]=0.
            var point:=i if not lost(Sections.OUTER+i) and frame!=13 and wear[i]>=wear[ROOT+i] else ROOT+i
            wear[point]=minf(125.,wear[point]+27.+minf(23.,extra*14.))
            _load_side=i
    var tail_load:float=effort/(1.47-.008*wear[FIN])
    strain[4]=clampf(strain[4]+dt*(tail_load-1.),0.,1.1)
    if strain[4]>=1.:
        wear[FIN]=minf(125.,wear[FIN]+31.)
        strain[4]=0.

func bend_mask()->int:
    if frame==13 or Fleet.rotor(frame):return 0
    var mask:=0
    for side in 2:
        if missing(side) or lost(Sections.OUTER+side):continue
        if wear[side]>=51. or wear[ROOT+side]>=64.:mask|=1<<side
    return mask

func pending()->int:
    for i in 2:
        if missing(i):continue
        if not lost(Sections.OUTER+i) and (wear[i]>=72. or wear[ROOT+i]>=100.) and frame!=13:
            return Sections.OUTER+i
        if wear[ROOT+i]>=100. or (frame==13 and wear[i]>=72.):return Sections.INNER+i
    return Sections.TAIL if not lost(Sections.TAIL) and wear[FIN]>=100. else 0

func sever(section:int):
    detached|=1<<section
    if section<Sections.TAIL:
        var i:=(section-1)%2
        jam[i]=0.
        if section>=Sections.INNER:stuck[i]=0.
    refresh()

func diagnosis()->String:
    if lost(Sections.TAIL):return "Нет хвостового оперения"
    for i in 2:
        if missing(i):return "Оторвана %s консоль"%("правая" if i else "левая")
        if lost(Sections.OUTER+i):return "Оторвана %s законцовка"%("правая" if i else "левая")
    var bent:=bend_mask()
    if bent:return "Надлом крыла · "+("слева" if bent&1 else "справа")
    for i in 2:
        if jam[i]<=1.:return "%s элерон заклинило"%("Правый" if i else "Левый")
        if stuck[i]>=0.:return "%s закрылок заклинило"%("Правый" if i else "Левый")
    return "Пробоины обшивки" if total else "Управление исправно"
