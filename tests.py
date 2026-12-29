"""Offline checks. No SSH, no display traffic."""
import runpy, tempfile, unittest
from pathlib import Path
from functools import reduce
from operator import xor
from unittest.mock import patch
import sys, os, fcntl
driver=runpy.run_path('linux/ddc.py')

class SwitchTest(unittest.TestCase):
    def test_target(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            target=driver['target']
            self.assertIsNone(target(root)[0])
            data=bytearray(128)
            data[:12]=bytes.fromhex('00ffffffffffff0009d11c7f')
            data[-1]=-sum(data)%256
            for n in (1,2):
                p=root/f'card{n}-HDMI-A-1'
                p.mkdir()
                (p/'edid').write_bytes(data)
                (p/'i2c-12').mkdir()
                self.assertEqual(target(root)[0],'i2c-12' if n==1 else None)
            (p/'edid').write_bytes(b'bad')
            self.assertEqual(target(root)[0],'i2c-12')

    def test_check_does_not_switch(self):
        with patch.dict(driver['main'].__globals__,target=lambda root:('i2c-12','HDMI')), \
             patch('signal.alarm'), patch.object(os,'open',return_value=5), \
             patch.object(os,'close'), patch.object(fcntl,'ioctl'), \
             patch.object(os,'write',return_value=7) as write, patch.object(sys,'argv',['test','check']):
            self.assertEqual(driver['main'](),0)
            write.assert_not_called()
            sys.argv[1]='return'
            self.assertEqual(driver['main'](),0)
            write.assert_called_once_with(5,bytes.fromhex('51 84 03 60 00 12 ca'))
            self.assertEqual(reduce(xor,driver['packet'](),0x6e),0)

if __name__=='__main__':
    unittest.main()
