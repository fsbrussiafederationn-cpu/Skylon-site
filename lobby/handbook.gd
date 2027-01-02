extends RefCounted
## Compact reference available before launch and during pause. Opening it
## doesn't change the pending mission, selected craft, radar or camera.
const CHAPTERS:=[
    ["Воздушное превосходство","Как набрать 5 очков",
        ["Самолёты и базы","За сбитый самолёт или разрушенную базу дают одно очко. Любые три уничтоженные машины на земле тоже приносят одно очко."],
        ["Выбор цели","Нажми на мини-радар. На карте выбери один из четырёх пунктов. ППД обозначает постоянную базу, ПВД — полевой лагерь."],
        ["Воздух и земля","Коснись боезапаса справа вверху, чтобы сменить тип целей. На бортах с ФАБ появится «Сброс». После посадки на базе остановись и убери тягу."]],
    ["Условия полёта","Три уровня помощи",
        ["Аркада","Больше подсказок, мягче влияние перегрузки. Двигатели запускаются автоматически, расход топлива снижен."],
        ["Реализм","Метки зависят от полученных контактов. В резком вираже теряется скорость. От перегрузок темнеет в глазах. Следи за запасом топлива и прочностью."],
        ["Симулятор","Обзор из кабины без меток над противниками. При старте с аэродрома нажми «Включить питание», затем «Запустить двигатель». Дождись раскрутки."]],
    ["Радар и помехи","Что видно на приборах",
        ["Режимы РЛС","На оснащённых бортах доступны поиск, ближний бой и сопровождение. Облака мешают обзору. Сквозь гору радар не видит. Число секунд у метки показывает давность контакта."],
        ["Предупреждения","Приёмник различает поиск, сопровождение и пуск. Доступные сигналы зависят от борта и состояния электроники."],
        ["Выбор помех","В оснащении открой «Системы» и нажми «Помехи». Тепловые ловушки и дипольные отражатели расходуются отдельно. Смешанный режим тратит оба запаса."]],
    ["Повреждения","Как осмотреть борт",
        ["Осмотр крыла","Коснись крыла на маленькой схеме внизу слева. Камера повернётся к повреждению. Повторное касание вернёт исходный обзор."],
        ["Борт","Нажми на середину схемы. Сравни углы закрылков, проверь состояние двигателей и время до выработки топлива. Кнопками «−» и «+» настрой триммер крена."],
        ["Авария","Если привод отказал, проверь резервный выпуск шасси и замки стоек. Заряды огнетушителя ограничены. На истребителе катапультирование нужно подтвердить."]],
    ["Возвращение","Помощь на посадке",
        ["Связь","В середине схемы самолёта открой «Связь». Попроси приоритет на посадке. Диспетчер освободит полосу, на подходе зажгутся аварийные огни."],
        ["Проверка снаружи","Выбери сторону осмотра. Дождись, пока напарник пристроится к крылу. Он может увидеть дым, оторванную часть или не вышедшую стойку."],
        ["Дотянуть до полосы","В подготовке открой «Кампании / Редактор» и выбери задание. Найди повреждённого ведомого, осмотри его, выбери аэродром и посади оба самолёта."]],
    ["Разбор вылета","Как повторить сложный момент",
        ["Чёрный ящик","После поражения открой «Разбор», после победы — «Чёрный ящик». Выбери событие на шкале. Поверни модель пальцем или перейди к причине отказа."],
        ["Повтор и тренировка","В повторе можно сменить камеру и участника. «Вторая попытка» возвращает управление за несколько секунд до конца вылета. Это тренировка без наград."],
        ["Журнал борта","В ангаре выбери самолёт и открой «Журнал борта». Включи заплаты и приблизь дату. Отключение заплат не стирает историю ремонтов."]]
]
var from:=""
var chapter:=0
var _face:Font
var _saved:=-1
var _limit:=0.
var _rows:=[[],[],[]]
var pixels:=20

func open(s):
    from=s.panel
    chapter=3 if from=="pause" else 0
    s.panel="handbook"
    s._paint_requested=true

func action(s,k:String):
    if k=="back":s.panel=from
    elif k.begins_with("page_"):chapter=clampi(k.get_slice("_",1).to_int(),0,CHAPTERS.size()-1)
    elif k=="page":chapter=(chapter+1)%CHAPTERS.size()
    s._paint_requested=true

func _wrap(width:float):
    if _saved==chapter and _limit==width:return
    _saved=chapter
    _limit=width
    pixels=21
    while pixels>=15:
        var peak:=0
        for i in 3:
            _rows[i].clear()
            var line:=""
            var text:String=CHAPTERS[chapter][i+2][1]
            for word in text.split(" "):
                var candidate:=line+" "+word if not line.is_empty() else word
                if _face.get_string_size(candidate,0,-1,pixels).x>width:
                    _rows[i].append(line)
                    line=word
                else:line=candidate
            _rows[i].append(line)
            peak=maxi(peak,_rows[i].size())
        if peak<=3 or pixels==15:break
        pixels-=1

func paint(s):
    var dim:=Vector2(minf(1340.,s.right-s.left-56.),650.)
    var x:float=(s.left+s.right-dim.x)*.5
    var y:float=s.cy-325.
    var side:=minf(dim.x*.325,387.)
    var left:=x+side+24.
    var w:=dim.x-side-24.
    var ink:=Color("d8e6ef")
    var sky:=Color("9fb6c8")
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("080f18"))
    s.fade(Rect2(0.,0.,s.w,s.h*.6),Color("172536"),Color("08101a00"))
    s._keycap(Rect2(x,y,146.,54.),"back","НАЗАД",false,19)
    s.txt(x+177.,y+37.,"ПАМЯТКА ПИЛОТА",29,s.WHITE,800,true)
    s.txt(x+dim.x-200.,y+36.,"%02d     /     %02d"%[chapter+1,CHAPTERS.size()],20,s.GOLD,715,false,200.,HORIZONTAL_ALIGNMENT_RIGHT)
    s.draw_line(Vector2(x,y+76),Vector2(x+dim.x,y+76),Color("2a4256"))
    var part:Array=CHAPTERS[chapter]
    for i in CHAPTERS.size():
        var r:=Rect2(x,y+103.+76.*i,side,67.)
        var chosen:=i==chapter
        s.plate(r,"page_"+str(i),chosen,true)
        var at:=r.position+Vector2(18.,41.)
        s.txt(at.x,at.y,"%02d"%(i+1),17,s.GOLD if chosen else sky,650)
        s.txt(at.x+43.,at.y,CHAPTERS[i][0],20,ink if not chosen else s.WHITE,685,false,side-68.)
    s._keycap(Rect2(x,y+584.,side,58.),"page","СЛЕДУЮЩИЙ РАЗДЕЛ    ›",false,18)
    s.txt(left+18.,y+137.,part[1],31,s.WHITE,775,false,w-26.)
    _face=s._font(520)
    _wrap(w-54.)
    for j in 3:
        var row:=Rect2(left,y+162.+163.*j,w,153.)
        s.draw_rect(row,Color("111e2c"))
        s.draw_line(row.position,row.position+Vector2(w,0.),Color("304759"))
        s.txt(left+24.,row.position.y+38.,part[2+j][0],22,s.GOLD,740)
        for k in _rows[j].size():
            s.txt(left+24.,row.position.y+72.+k*(pixels+6),_rows[j][k],pixels,ink,520)
