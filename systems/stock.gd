extends RefCounted
## Transient per-aircraft state. A new match never inherits a hot or empty stock.
const Fleet=preload("res://fleet/catalog.gd")
const WARN:=80.
const RESUME:=40.
const GAP:=.10
var capacity:=0
var remaining:=0
var heat:=0.
var locked:=false
var _cost:=0.
var _cool:=0.
var _delay:=0.

func configure(id:int):
    var row:Array=Fleet.PULSE[id]
    capacity=row[0]
    _cost=row[1]
    _cool=row[2]
    refill()

func refill():
    remaining=capacity
    heat=0.
    locked=false
    _delay=0.

func advance(dt:float):
    if heat<=0. or dt<=0.:return
    var idle:=maxf(0.,dt-_delay)
    _delay=maxf(0.,_delay-dt)
    heat=move_toward(heat,0.,idle*_cool)
    if locked and heat<=RESUME+.00001:locked=false

func take()->bool:
    if locked or remaining<=0 or _delay>.00001:return false
    remaining-=1
    heat=minf(100.,heat+_cost)
    locked=heat>=100.
    _delay=0. if locked else GAP
    return true
