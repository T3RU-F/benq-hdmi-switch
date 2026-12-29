import struct,os,sys,plistlib,zlib,uuid,datetime,stat
from pathlib import Path
from ds_store import DSStore
from mac_alias import Alias,VolumeInfo,TargetInfo
from mac_alias.utils import mac_epoch
P=lambda fmt,*args:struct.pack('>'+fmt,*args)
title='BenQ Switch'
app=Path('../build/BenQSwitch.app')
date=datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
stamp=int((date-mac_epoch).total_seconds())
vol=VolumeInfo(title,date,b'H+',0,0,b'\0\0',posix_path='/Volumes/'+title)
target=TargetInfo(0,'installer.png',16,17,date,bytes(4),b'PNGf',folder_name='.background',cnid_path=[16],carbon_path=(title+':.background:\0installer.png').encode(),posix_path='/.background/installer.png')
alias=Alias(volume=vol,target=target).to_bytes()
with DSStore.open('layout.ds','w+') as d:
 d['.']['vSrn']=('long',1)
 d['.']['icvl']=(b'type','icnv')
 d['.']['bwsp']=dict(ShowStatusBar=False,WindowBounds='{{180, 145}, {640, 380}}',ContainerShowSidebar=False,PreviewPaneVisibility=False,SidebarWidth=0,ShowTabView=False,ShowToolbar=False,ShowPathbar=False,ShowSidebar=False)
 d['.']['icvp']=dict(viewOptionsVersion=1,backgroundType=2,backgroundImageAlias=alias,backgroundColorRed=1.,backgroundColorBlue=1.,backgroundColorGreen=1.,gridOffsetX=0.,gridOffsetY=0.,gridSpacing=100.,arrangeBy='none',showIconPreview=True,showItemInfo=False,labelOnBottom=True,textSize=13.,iconSize=112.,scrollPositionX=0.,scrollPositionY=0.)
 d['BenQSwitch.app']['Iloc']=(156,200)
 d['Applications']['Iloc']=(484,200)
# HFS Plus, one catalog leaf, no fragmentation, read-only UDIF
bs=4096
total=4096
image=bytearray(total*bs)
items={2:(1,title,None,0o40755),16:(2,'.background',None,0o40755),17:(16,'installer.png',Path('installer.png').read_bytes(),0o100644),18:(2,'.DS_Store',Path('layout.ds').read_bytes(),0o100644),19:(2,'Applications',b'/Applications',0o120755)}
def add(p,parent):
 n=max(items)+1
 items[n]=(parent,p.name,None if p.is_dir() else p.read_bytes(),0o40755 if p.is_dir() else 0o100755 if p.name=='BenQSwitch' else 0o100644)
 if p.is_dir():
  for f in sorted(p.iterdir()):
   if f.name!='.DS_Store':add(f,n)
add(app,2)
def fork(start,size):
 blocks=(size+bs-1)//bs
 return P('QIIII',size,0,blocks,start if blocks else 0,blocks)+bytes(56)
def bitmap(n,bits):
 return bytes([255])*(n//8)+(bytes([(255<<(8-n%8))&255]) if n%8 else b'')+bytes((bits+7)//8-(n+7)//8)
def tree(size,nodes,records,cat):
 # node descriptor, records, and reversed offsets
 def node(kind,height,rows):
  data=P('IIbBHH',0,0,kind,height,len(rows),0)
  offsets=[len(data)]
  for row in rows:
   data+=row;offsets.append(len(data))
  tail=b''.join(P('H',n) for n in reversed(offsets))
  assert len(data)+len(tail)<=size
  return data.ljust(size-len(tail),b'\0')+tail
 used=1+int(bool(records));root=used-1
 header=P('HIIIIHHIIHIBBI',root,root,len(records),root,root,size,516 if cat else 10,nodes,nodes-used,0,size*nodes,0,207 if cat else 0,6 if cat else 2)+bytes(64)
 assert len(header)==106
 result=node(1,0,[header,bytes(128),bitmap(used,(size-256)*8)])
 if records:result+=node(-1,1,records)
 return result.ljust(size*nodes,b'\0')
def put(block,b):
 image[block*bs:block*bs+len(b)]=b
def name(s):
 b=s.encode('utf-16be');return P('H',len(b)//2)+b
def key(n,s):
 b=P('I',n)+name(s);return P('H',len(b))+b
def sortkey(pair):
 return (pair[0],pair[1].lower())
nextblock=26
rows={}
files=dirs=0
for n,(parent,filename,data,mode) in items.items():
 folder=data is None;symlink=stat.S_ISLNK(mode)
 info=bytearray(32)
 if symlink:info[:8]=b'slnkrhap'
 flags=(0x4000 if filename.startswith('.') else 0) | (0x8000 if symlink else 0)
 info[8:10]=P('H',flags)
 if folder and n==2:info[10:14]=P('hh',-1,-1)
 if n==2:info[:8]=P('hhhh',145,180,525,820)
 perm=P('IIBBHI',0,0,0,0,mode,0 if folder else 1)
 count=sum(1 for a in items.values() if a[0]==n)
 payload=P('HHII5I',1 if folder else 2,2,count if folder else 0,n,stamp,stamp,stamp,stamp,0)+perm+info+bytes(8)
 if not folder:
  files+=1
  payload+=fork(nextblock,len(data))+bytes(80)
  put(nextblock,data);nextblock+=(len(data)+bs-1)//bs
 else:dirs+=1
 assert len(payload)==(88 if folder else 248)
 rows[parent,filename]=payload
 rows[n,'']=P('HHI',3 if folder else 4,0,parent)+name(filename)
put(2,tree(bs,8,[],False))
put(10,tree(16384,4,[key(*k)+rows[k] for k in sorted(rows,key=sortkey)],True))
assert nextblock<total-1
alloc=bytearray(bitmap(nextblock,total));alloc[-1]|=1;put(1,alloc)
volheader=P('2sHI4sI',b'H+',4,0x100,b'10.0',0)+P('4I',stamp+int(date.astimezone().utcoffset().total_seconds()),stamp,0,stamp)+P('10I',files,dirs-1,bs,total,total-nextblock-1,nextblock,bs,bs,max(items)+1,1)+bytes(8)+bytes(24)+os.urandom(8)
volheader+=fork(1,bs)+fork(2,8*bs)+fork(10,16*bs)+bytes(160)
assert len(volheader)==512
image[1024:1536]=volheader;image[-1024:-512]=volheader
Path('raw.hfs').write_bytes(image)
crc=zlib.crc32
def checksum(x):return P('III',2,32,x)+bytes(124)
data=b'';runs=[]
for pos in range(0,len(image),0x100000):
 part=image[pos:pos+0x100000];chunk=zlib.compress(part,9)
 runs.append(P('IIQQQQ',0x80000005,0,pos//512,len(part)//512,len(data),len(chunk)))
 data+=chunk
sectors=len(image)//512
runs.append(P('IIQQQQ',0xffffffff,0,sectors,0,len(data),0))
blk=P('4sIQQQII',b'mish',1,0,sectors,0,0x1008,0)+bytes(24)+checksum(crc(image))+P('I',len(runs))+b''.join(runs)
assert len(blk)==204+40*len(runs)
desc='Apple_HFS : '+title+' (Apple_HFS : 0)'
xml=plistlib.dumps({'resource-fork':{'blkx':[{'Attributes':'0x0050','ID':'0','Name':desc,'CFName':desc,'Data':blk}]}})
tail=P('4sIII5QII',b'koly',4,512,1,0,0,len(data),0,0,1,1)+uuid.uuid4().bytes+checksum(crc(data))+P('QQ',len(data),len(xml))+bytes(120)+checksum(crc(P('I',crc(image))))+P('IQIII',2,sectors,0,0,0)
assert len(tail)==512
Path('../downloads/BenQSwitch-5.1.dmg').write_bytes(data+xml+tail)
print(files,dirs,len(data),nextblock)
