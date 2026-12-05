import sys, json, numpy as np; sys.path.insert(0,'/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from multiprocessing import Pool
AJ.RES=128
modelo=[("pasta",["ty","sy"],{"ox":512,"oy":753}),("papel1",["tx","ty","rot","sx","sy"],{"ox":512,"oy":480}),
        ("papel2",["tx","ty","rot","sx","sy"],{"ox":512,"oy":480}),("frente",["tx","ty","sx","sy"],{"ox":512,"oy":803})]
enc=[94.1481060831795, 0.6459569942308281, 0.33415752107641483]
x200=np.load('/tmp/b200.npy')
def ida(_):
    return AJ.rastrear('/tmp/cam/arquivos','arquivos',modelo,enc,200,x200,list(range(203,413,3)),log=True)
def volta(_):
    return AJ.rastrear('/tmp/cam/arquivos','arquivos',modelo,enc,200,x200,list(range(197,-1,-3)),log=True)
if __name__=='__main__':
    with Pool(2) as p:
        a=p.apply_async(ida,(0,)); b=p.apply_async(volta,(0,))
        r={**a.get(),**b.get()}
    r[200]=(list(map(float,x200)),0)
    json.dump({"icone":"arquivos","encaixe":enc,"modelo":modelo,"quadros":{str(i):v for i,v in sorted(r.items())}},
              open('/home/claude/systemathena/athenaos/motions/movimentos/arquivos.json','w'))
    print('fim')
