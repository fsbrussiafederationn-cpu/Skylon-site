extends SceneTree
func _initialize():call_deferred("go")
func go():
 var f=preload("res://forest.gd").new()
 root.add_child(f)
 var xfs={}
 f.village_active=true
 for q in 5:
  f.set_quality(q)
  f.tick(f.SEARCH_START)
  var counts:=[]
  for i in f._pool.size():counts.append(f._pool[i].visible_instance_count)
  print("Q%d counts "%q,counts)
  for k in [0,1,2,3,6,7,8,9]:
   assert(counts[k]>0)
   var mm:MultiMesh=f._pool[k]
   for i in mm.visible_instance_count:
    var p=mm.get_instance_transform(i).origin
    var species=k-2 if k in [2,3,8,9] else k
    if xfs.has(p):assert(species==xfs[p])
    else:xfs[p]=species
 print("PASS stable species ",xfs.size())
 quit()
