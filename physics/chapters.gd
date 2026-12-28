extends RefCounted
## Tutorial chapters are cues for a student. The telemetry grader can legitimately
## skip one when the airframe is already level, or re-enter it after a correction.
## Chapter starts always advance, including when a lesson begins ready to fly.
const TITLES:=[
    [],
    ["Нос вверх","Убрать тягу","Остановка","Выровнять"],
    ["Снижение","Первый крен","Смена сторон","Завершение"],
    ["Подготовка","Вход","Оборот","Выход"],
    ["Торможение","Педаль","Вращение","Выход"],
    ["Бочка","Горизонт","Петля","Связка"],
    ["Курс","Механизация","Касание","Торможение"],
    ["Ориентир","Снижение","Подготовка","Посадка"],
    ["Горизонт","Нос вверх","За вершиной","Выход"],
    ["Горизонт","Крен","Переворот","Выход"],
    ["Крен","Набор","Разворот","Горизонт"],
    ["Висение","Центр","Шаг","Удержание"],
    ["Положение","Правая педаль","Поворот","Остановка"],
    ["Шаг","Крен","Смещение","Висение"],
    ["Набор","Стик в центре","Высота","Висение"]
]
var starts:=PackedInt32Array([0,1,2,3])
var names:Array

func locate(frame:float)->int:
    for i in range(3,0,-1):
        if frame+.0001>=starts[i]:return i
    return 0

func index_flight(data:PackedFloat32Array,stride:int,ex:int):
    names=TITLES[ex]
    var last:=floori(data.size()/float(stride))-1
    for i in 4:starts[i]=-1
    starts[0]=0
    var coasting:=-1
    var extended:=-1
    var threshold:=-1
    var touchdown:=-1
    for frame in range(1,last+1):
        var k:=frame*stride
        var hint:=clampi(roundi(data[k+16]),0,3)
        if starts[hint]<0:starts[hint]=frame
        if data[k+10]<.08 and coasting<0:coasting=frame
        if data[k+11]>.12 and extended<0:extended=frame
        if data[k+2]<3000. and threshold<0:threshold=frame
        if data[k+14]<.5 and touchdown<0:touchdown=frame
    match ex:
        1:
            if coasting>0:
                starts[1]=coasting
                starts[2]=coasting+2
        6:
            starts[1]=maxi(1,extended)
            if touchdown>0:
                starts[2]=maxi(starts[1]+1,touchdown-32)
                starts[3]=touchdown
        7:
            if threshold>0:starts[2]=threshold
            if touchdown>0:starts[3]=maxi(starts[2]+1,touchdown-32)
        11:
            # One tap on hover can satisfy all three initial conditions.
            starts[1]=1
            starts[2]=5
            starts[3]=12
    for i in range(1,4):
        if starts[i]<0:starts[i]=floori(last*i*.25)
        starts[i]=clampi(starts[i],starts[i-1]+1,last-4+i)
