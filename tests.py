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
        with patch.dict(driver['main'].__globals__,display_power=lambda wake:'unknown',target=lambda root:('i2c-12','HDMI')), \
             patch('signal.alarm'), patch.object(os,'open',return_value=5), \
             patch.object(os,'close'), patch.object(fcntl,'ioctl'), \
             patch.object(os,'write',return_value=7) as write, patch.object(sys,'argv',['test','check']):
            self.assertEqual(driver['main'](),0)
            write.assert_not_called()
            sys.argv[1]='return'
            self.assertEqual(driver['main'](),0)
            write.assert_called_once_with(5,bytes.fromhex('51 84 03 60 00 12 ca'))
            self.assertEqual(reduce(xor,driver['packet'](),0x6e),0)

    def test_power_modes(self):
        from subprocess import CompletedProcess
        def response(val):
            return CompletedProcess([],0,val)
        def probe(wake,values):
            with patch('subprocess.run',side_effect=list(map(response,values))) as launch, patch('time.sleep'):
                result=driver['display_power'](wake)
                return result,[c.args[0] for c in launch.call_args_list]
        status,commands=probe(False,['i 3'])
        self.assertEqual((status,len(commands)),('mutter-off',1))
        status,commands=probe(True,['i 3','','i 0'])
        self.assertEqual(status,'mutter-awake')
        self.assertIn('set-property',commands[1])
        self.assertEqual(probe(True,['i 0'])[0],'mutter-on')
        self.assertEqual(probe(True,['i -1',''])[0],'unknown')
        self.assertEqual(probe(True,['i 1','','i 2'])[0],'mutter-pending')
        self.assertEqual(probe(True,['','Monitor is Off','','Monitor is On'])[0],'x11-awake')

    def test_prepare_never_sends_input(self):
        with patch('signal.alarm'),patch.object(sys,'argv',['test','wake']),patch.object(os,'open') as device:
            for state,code in [('mutter-off',0),('mutter-pending',3),('mutter-failed',3),('unknown',0)]:
                with patch.dict(driver['main'].__globals__,display_power=lambda wake:state):
                    self.assertEqual(driver['main'](),code)
            device.assert_not_called()

if __name__=='__main__':
    unittest.main()
