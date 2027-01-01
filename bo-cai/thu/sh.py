# chạy lệnh root trong máy ảo qua cổng nối tiếp: sh.py "<lệnh>" [giây]
import socket,sys,os,time,re
s=socket.socket(socket.AF_UNIX); s.connect(os.path.expanduser("~/.cache/penta-thu/ser.sock")); s.settimeout(1)
t=float(sys.argv[2]) if len(sys.argv)>2 else 20
s.sendall(("\n stty -echo cols 250; { "+sys.argv[1]+"\n}; echo XO\"\"NG=$?\n").encode()); b=b""; h=time.time()+t
while time.time()<h and b"XONG=" not in b:
    try: b+=s.recv(65536)
    except Exception: pass
print(re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\r","",b.decode(errors="replace")))
