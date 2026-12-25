import sys, time; sys.path.insert(0,'/tmp/rosim')
import sim2
t=time.time()
srcs=[('counts/wikisource.pkl',1.0),('counts/europarl.pkl',1.0),('counts/tatoeba-tune.pkl',1.0)]
if len(sys.argv)>1: srcs=[('counts/wiki.pkl',1.0)]+srcs
m=sim2.Model(srcs)
print(len(m.fam),'families',len(m.ambiguous),'ambiguous', len(m.side)//2,'class pairs', m.class_base, f'{time.time()-t:.0f}s')
m.prune()
D='set/dev2.txt'
def run(name,cfg):
    st,_=sim2.evaluate(m,cfg,D); print(f'{name:34s}',sim2.report(st)); sys.stdout.flush()
run('base',{})
run('start',{'start':True})
for cw in (3,10,30):
    run(f'class w{cw}',{'klass':True,'class_weight':cw})
run('class missing-only',{'klass':True,'class_when':'missing'})
run('class+start',{'klass':True,'start':True})
run('class+start missing-only',{'klass':True,'start':True,'class_when':'missing'})
run('class+start+joint20',{'klass':True,'start':True,'joint':True})
run('class+start+end',{'klass':True,'start':True,'end':True})
run('class+start+skip.5',{'klass':True,'start':True,'lam':{'<':1,'>':1,'<<':.5,'>>':.5}})
run('start+skip.5',{'start':True,'lam':{'<':1,'>':1,'<<':.5,'>>':.5}})
for mg in (0.3,0.7,1.0):
    run(f'class+start margin {mg}',{'klass':True,'start':True,'margin':mg})
