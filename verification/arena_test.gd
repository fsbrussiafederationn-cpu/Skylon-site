extends SceneTree
# Move the scene fixture, never alter the end point after a tap.
var checks:=0
var wins:=0
var failed:=0
var game
const Plan=preload("res://sortie/plan.gd")
func _initialize():call_deferred("begin")
func test(ok:bool,msg:String):
    checks+=1
    if not ok:
        push_error(msg)
        failed+=1

func return_home(a):
    var stock:int=a.stock
    game.phase="runway"
    game.player.reset_runway(game.kind)
    game.throttle=0.
    game.player.position.x=5500.
    a.tick(6.)
    test(a.stock==stock,"no remote reload")
    game.player.position.x=0.
    a.tick(2.)
    test(a.stock==stock,"no early reload")
    a.tick(3.1)
    test(a.stock==a.capacity and not a.homeward,"resupply at home")
    for j in a.capacity:
        test(a._slots[j].visible and a._slots[j].get_parent()==a._airframe and a._slots[j].transform.is_equal_approx(a._anchors[j]),"exact prop return")
    game.phase="flight"
    game.player.air_start(game.kind,Vector3(0,1234,0),0.)

func drop(a,i:int):
    game.player.position=a.centers[i]+Vector3(0,200,0)
    a.tick(.06)
    var shift:Vector3=a.centers[i]-a.preview_point
    shift.y=0.
    game.player.position+=shift
    a.tick(.06)
    var old:int=game.score
    var prev:int=a.hp[i]
    test(a.trigger() and game.score==old,"no immediate credit")
    var dt:float=a._falls.back().duration
    a.tick(dt-.1)
    test(a.hp[i]==prev,"damage waits for last frame")
    a.tick(.12)
    var expected:int=maxi(0,prev-Plan.DAMAGE[a.fab])
    test(a.hp[i]==expected,"quarter, half, full")
    test(a._clouds.size()<=8 and a._pool.multimesh.visible_instance_count<=a._pool.multimesh.instance_count,"bounded effects")
    if prev>0 and expected==0:
        a.tick(1.2)
        a.tick(1.1)
        test(game.score==old+2 and a._remaining[i]==0,"one completion")
        test(a._blocks[i][2].visible and a._blocks[i][0].all(func(part):return not part.visible) and not a._blocks[i][1].visible,"ruins")
    else:test(game.score==old,"no duplicate or partial credit")

func play(k:int,r:int,fab:int):
    game.kind=k
    game.region=r
    game.free_flight=true
    game.range_mode=true
    game.slalom=false
    game.practice_start=0
    game.mission=-1
    game.sortie.preset(k).fab=fab
    await game.launch()
    var a=game.arena
    if k==2:
        test(a==null and not game.range_mode,"Vintage aircraft must keep regular flight")
        game.to_menu()
        return
    test(a.stock==Plan.STOCK[fab] and a._slots.size()==a.stock and a.centers.size()==20,"loadout")
    test(game.player.store_loss==Plan.LOSS[fab],"full load speed loss")
    test(not a.trigger(),"taxi lock")
    var distances:=[]
    for p:Vector3 in a.centers:
        var d:=INF
        for other:Vector3 in a.centers:
            if other!=p:d=minf(d,p.distance_to(other))
        test(d>50000. and d<100000.,"spacing")
        distances.append(d*.001)
        for i in [-240,0,240]:
            for j in [-240,0,240]:test(absf(game._ground(p+Vector3(i,0,j))-p.y)<.05,"terrain under compound")
    print("[Spacing] ",distances.min()," - ",distances.max()," km")
    var field=game.sortie.field
    for p:Vector3 in [a.centers[0],a.centers[10],a.centers[17],Vector3.ZERO]:
        field.stream(p,true)
        test(field.tiles.size()+field.spare.size()==64,"fixed terrain pool")
    game.phase="flight"
    game.player.air_start(k,Vector3(0,1234,0),0.)
    a.tick(.05)
    test(a.trigger(),"release away from any base")
    test(a.stock==a.capacity-1 and a._falls.size()==1,"detached")
    test(not a.trigger(),"no duplicated touch")
    a.tick(16.)
    test(game.score==0 and a._falls.is_empty(),"miss")
    return_home(a)
    for i in 20:
        for j in int(4/Plan.DAMAGE[fab]):
            if a.stock==0:
                test(game.phase=="flight" and a.homeward,"no game over on empty")
                return_home(a)
            drop(a,i)
        test(a.cleared==i+1 and game.score==2*(i+1),"progress")
        if i==0:drop(a,i)
    a.tick(6.)
    test(game.phase=="end" and game.reward==445 and not game.sortie.data.arena.has(r),"single win")
    if game.phase=="end":wins+=1
    game.to_menu()
    await process_frame

func begin():
    game=load("res://main.gd").new()
    root.add_child(game)
    game.set_physics_process(false)
    for r in 5:
        for k in 2:await play(k,r,(r+k)%3)
    await play(2,0,0)
    game.kind=0
    game.practice_start=1
    game.range_mode=true
    game.sortie.preset(0).fab=0
    await game.launch()
    var a=game.arena
    for i in 20:
        test(a.trigger(),"release number %d"%i)
        a.tick(.33)
    test(a.stock==0 and not a.trigger(),"empty rack")
    for i in 220:a.tick(.1)
    test(game.phase=="flight" and a.homeward and game.score==0,"misses allow return")
    return_home(a)
    drop(a,0)
    game.to_menu()
    await game.launch()
    test(game.arena.hp[0]==3 and game.score==0,"partial progress persists")
    game.action("chart")
    test(game.screen.has_method("_choose"),"campaign chart")
    game.screen._choose(6)
    test(game.arena.nearest==6,"pinned base")
    game.screen._choose(-1)
    test(game.arena.homeward,"return home selection")
    game.screen.back()
    test(not game.paused,"resume")
    game.queue_free()
    await create_timer(.2).timeout
    print("Arena checks: ",checks," failures: ",failed," full rounds: ",wins)
    quit(1 if failed>0 else 0)
