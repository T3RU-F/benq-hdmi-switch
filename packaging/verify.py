from pathlib import Path
import zlib,sys,struct,plistlib,tempfile,subprocess,os
from ds_store import DSStore
from mac_alias import Alias
a=Path('../downloads/BenQSwitch-5.1.dmg').read_bytes()
def num(b,offset,size=4):return int.from_bytes(b[offset:offset+size],'big')
k=a[-512:];pos=num(k,216,8)
blk=plistlib.loads(a[pos:pos+num(k,224,8)])['resource-fork']['blkx'][0]['Data']
buf=bytearray()
for j in range(num(blk,200)-1):
 t,_,sector,cnt,start,size=struct.unpack_from('>IIQQQQ',blk,204+40*j)
 assert sector*512==len(buf)
 buf.extend(zlib.decompress(a[start:start+size]))
 assert (sector+cnt)*512==len(buf)
assert buf==Path('raw.hfs').read_bytes()
vh=buf[1024:1536];assert vh==buf[-1024:-512]
bs=num(vh,40)
cat=num(vh,288)*bs
leaf=num(buf,cat+24)
node=num(buf,cat+32,2)
b=buf[cat+leaf*node:cat+(leaf+1)*node]
N=num(b,10,2);assert N==num(buf,cat+20)
rows={};nodes={};paths={1:Path('.')};metadata={}
for i in range(N):
 start=num(b,len(b)-2*i-2,2)
 base=start+2+num(b,start,2)
 pid=num(b,start+2);fn=b[start+8:base].decode('utf-16be')
 kind=num(b,base,2)
 if kind>2:
  assert (num(b,base+4),b[base+10:base+10+num(b,base+8,2)*2].decode('utf-16be'))==nodes[pid]
  continue
 cnid=num(b,base+8);nodes[cnid]=(pid,fn)
 paths[cnid]=paths[pid]/fn if cnid!=2 else Path('.')
 if kind==2:
  n=num(b,base+88,8);off=num(b,base+104)*bs
  rows[str(paths[cnid])]=bytes(buf[off:off+n])
  metadata[str(paths[cnid])]=num(b,base+42,2)
assert rows['Applications']==b'/Applications' and metadata['Applications']==0o120755
assert rows['.background/installer.png']==Path('installer.png').read_bytes()
with tempfile.TemporaryDirectory() as td:
 for f,body in rows.items():
  if f=='Applications':continue
  p=Path(td)/f;p.parent.mkdir(exist_ok=True,parents=True);p.write_bytes(body);p.chmod(metadata[f]&511)
  if f.startswith('BenQSwitch.app/'):assert body==(Path('../build')/f).read_bytes()
 with DSStore.open(str(Path(td)/'.DS_Store'),'r') as ds:
  print(ds['.']['bwsp']['WindowBounds'],ds['BenQSwitch.app']['Iloc'],ds['Applications']['Iloc'])
  print(Alias.from_bytes(ds['.']['icvp']['backgroundImageAlias']).target.posix_path)
 p=Path(td)/'BenQSwitch.app'
 subprocess.run(['codesign','--verify','--strict','--verbose=2',p],check=True)
 subprocess.run([p/'Contents/MacOS/BenQSwitch','--test'],check=True)
print('Verified',len(rows),'files')
