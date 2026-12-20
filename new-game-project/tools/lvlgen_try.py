import json, random, sys, time
sys.path.insert(0, "tools")
from lvlgen import fixtures, compose, model, geom as g
name = sys.argv[1]
seed = int(sys.argv[2]) if len(sys.argv) > 2 else 1
spec = fixtures.ALL[name]()
rng = random.Random(seed)
res = None
for i in range(40):
    res = compose.compose(spec, rng, "fx_" + name)
    if res: break
print("compose", "ok" if res else "FAILED", "try", i)
if res:
    lv, routes = res
    for r, rt in zip(spec["ropes"], routes): print(r["color"], round(g.length(rt)), [(round(x), round(y)) for x, y in rt])
    m = model.Model(lv)
    t = time.time()
    mv, ex = m.solve(max_states=30000)
    print("solve", mv, ex, round(time.time() - t, 1), "s")
    print(m.start_report(), "spacing", round(m.spacing()))
    json.dump(lv, open("../scratch_%s.json" % name, "w"))
    t = time.time()
    print(model.metrics(lv), round(time.time() - t, 1), "s")
    print(model.necessity(lv))
