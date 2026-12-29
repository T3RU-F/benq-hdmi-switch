import fcntl, os, re, sys, signal
from pathlib import Path
from functools import reduce
from operator import xor

def target(root):
    found=[]
    for p in root.glob("card*-*/edid"):
        try:
            data=p.read_bytes()[:128]
        except OSError:
            continue
        if len(data)!=128 or sum(data)%256 or data[:8]!=bytes.fromhex("00ffffffffffff00"):
            continue
        if data[8:12]==bytes.fromhex("09d11c7f") or (data[8:10]==b"\x09\xd1" and b"RL2455" in data):
            found.append(p.parent)
    if len(found)!=1:
        return None,"BenQ 未検出（接続先・映像端子を確認）" if not found else "BenQ 複数検出・停止"
    port=found[0]
    ddc=port/"ddc"
    links=[ddc.resolve()] if ddc.exists() else list(port.glob("i2c-*"))
    if len(links)!=1 or not re.fullmatch("i2c-[0-9]+",links[0].name):
        return None,"BenQ 検出・DDC 経路不明"
    return links[0].name,port.name

def packet():
    body=bytes.fromhex("51 84 03 60 00 12")
    return body+bytes([reduce(xor,body,0x6e)])

def main():
    signal.alarm(10)
    bus,detail=target(Path("/sys/class/drm"))
    if not bus:
        print(detail)
        return 1
    print(detail,bus,file=sys.stderr)
    dev=Path("/dev")/bus
    try:
        fd=os.open(dev,os.O_RDWR)
        try:
            fcntl.ioctl(fd,0x0703,0x37)
            if sys.argv[1]=="check":
                print("BenQ 検出・制御ポート利用可",bus)
                return 0
            if sys.argv[1]!="return":
                return 2
            msg=packet()
            if os.write(fd,msg)!=len(msg):
                print("HDMI 2 送信不完全")
                return 1
            print("HDMI 2 送信済み（表示は要確認）")
            return 0
        finally:
            os.close(fd)
    except FileNotFoundError:
        print("デバイスなし",dev,"（i2c-dev）")
    except PermissionError:
        print("権限不足",dev)
    except OSError as ex:
        print("DDC 通信エラー",bus,ex.errno)
    return 1
if __name__=="__main__":
    sys.exit(main())
