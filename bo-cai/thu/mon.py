import socket,sys,time,os
s=socket.socket(socket.AF_UNIX); s.connect(os.path.expanduser("~/.cache/penta-thu/mon.sock")); s.settimeout(1)
def cmd(c):
    s.sendall((c+"\n").encode()); time.sleep(.15)
def click(x,y):
    import json
    q=socket.socket(socket.AF_UNIX); q.connect(os.path.expanduser("~/.cache/penta-thu/qmp.sock")); f=q.makefile("rw"); f.readline()
    def g(o): f.write(json.dumps(o)+"\n"); f.flush(); f.readline()
    def e(ev): g({"execute":"input-send-event","arguments":{"events":ev}}); time.sleep(.12)
    g({"execute":"qmp_capabilities"})
    e([{"type":"abs","data":{"axis":"x","value":x*32767//W}},{"type":"abs","data":{"axis":"y","value":y*32767//H}}])
    for d in (True,False): e([{"type":"btn","data":{"down":d,"button":"left"}}])
    q.close()
M={' ':'spc','-':'minus','.':'dot','/':'slash'}
W,H=1366,768
for a in sys.argv[1:]:
    k,_,v=a.partition(':')
    if k=='shot': cmd(f"screendump /tmp/claude-1000/s/974467109220/scratchpad/anh/{v}.png -f png"); time.sleep(1.2)
    elif k=='key': cmd(f"sendkey {v}")
    elif k=='type':
        for c in v: cmd("sendkey "+(M.get(c) or (f"shift-{c.lower()}" if c.isupper() else c)))
    elif k=='click':
        click(*map(int,v.split(',')))
    elif k=='wait': time.sleep(float(v))
    elif k=='cmd': cmd(v)
try: print(s.recv(20000).decode()[-600:] if any(a.startswith('cmd') for a in sys.argv) else '')
except Exception: pass
