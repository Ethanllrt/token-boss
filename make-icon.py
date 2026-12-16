from pathlib import Path
import struct,subprocess
data=b''
for code,n in [('icp4',16),('icp5',32),('icp6',64),('ic07',128),('ic08',256),('ic09',512),('ic10',1024)]:
 subprocess.run(['sips','-z',str(n),str(n),'Icon.png','--out','Boss.iconset/'+str(n)+'.png'],check=True,stdout=subprocess.DEVNULL)
 a=Path('Boss.iconset/'+str(n)+'.png').read_bytes()
 data+=code.encode()+struct.pack('>I',len(a)+8)+a
Path('Boss.icns').write_bytes(b'icns'+struct.pack('>I',len(data)+8)+data)
