"""Offline regression tests. No Windows task is registered or executed."""
import unittest
from pathlib import Path
from types import SimpleNamespace

from verify import RAM_POPUP_TASKS, ram_script, verify_ram_popup, manifest


class RamPopupTests(unittest.TestCase):
    script = "    if ($Action -eq 'Setup') {" + RAM_POPUP_TASKS + "    }"

    def test_checkout(self):
        gui = Path(__file__).resolve().parents[2] / 'gui'
        script = (gui / 'ram/RamCache.ps1').read_text(encoding='utf-8-sig')
        if 'CN-cn-popup' in (gui / 'native/resources.rc').read_text(encoding='utf-8'):
            verify_ram_popup(script)
        else:
            self.assertIn('Install-RamTaskHost', script)
            with self.assertRaises(ValueError):
                verify_ram_popup(script)

    def test_unsafe_manifest(self):
        for path in ('../x', 'x/../a', 'c:/x', '/root', 'CON.txt', 'a.', 'x:y', '.azur-mirror-state'):
            with self.subTest(path=path), self.assertRaises(ValueError):
                manifest(('a'*64+'  '+path).encode())
        with self.assertRaises(ValueError):
            manifest((('a'*64+'  Optimizer.exe\n')+('b'*64+'  optimizer.exe')).encode())

    def test_mirror_setup(self):
        verify_ram_popup(self.script)
        verify_ram_popup(self.script.replace('\n', '\r\n'))

    def reject_change(self, old, new):
        self.assertEqual(self.script.count(old), 1, old)
        with self.assertRaises(ValueError):
            verify_ram_popup(self.script.replace(old, new))

    def test_each_action_and_registration(self):
        for task, verb, other in [('mount', 'Rebuild', 'clean'), ('clean', 'Clean', 'mount')]:
            action = f'${task}Action = New-ScheduledTaskAction -Execute $exe'
            register = f'Register-ScheduledTask -TaskName ${task}Task -Action ${task}Action'
            with self.subTest(task=task):
                self.reject_change(action, action.replace('$exe', '$taskHost'))
                self.reject_change(action, action.replace('$exe', '$otherExe'))
                self.reject_change(f"-Action {verb}' -f $installedScript", "-Action Status' -f $installedScript")
                self.reject_change(action, '# ' + action)
                self.reject_change(register, register.replace(f'${task}Action', f'${other}Action'))
                self.reject_change(register, '# ' + register)
                self.reject_change(register, '')

    def test_ambiguous_or_inactive_registration(self):
        self.reject_change('-LogonType Interactive', '-LogonType ServiceAccount')
        self.reject_change("$exe = Join-Path $PSHOME 'powershell.exe'", "$exe = 'RamTask.exe'")
        self.reject_change("if ($Action -eq 'Setup') {", "if ($Action -eq 'Status') {")
        for extra in ('Register-ScheduledTask', 'Set-ScheduledTask', 'New-ScheduledTaskAction'):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                verify_ram_popup(self.script + '\n' + extra)
        with self.assertRaises(ValueError):
            verify_ram_popup('<#\n' + self.script + '\n#>')
        with self.assertRaises(ValueError):
            verify_ram_popup("@'\n" + self.script + "\n'@")

    def test_resource_path_and_language(self):
        def directory(rid, *children):
            return SimpleNamespace(id=rid, has_name=False, is_directory=True, childs=children)

        data = SimpleNamespace(is_data=True, has_name=False, content=b'\xef\xbb\xbfscript')
        leaf = directory(212, data)
        rc = directory(10, leaf)

        def extract(*types):
            return ram_script(SimpleNamespace(resources=directory(0, *types)))

        self.assertEqual(extract(rc), 'script')
        with self.assertRaises(ValueError):
            ram_script(SimpleNamespace(resources=None))
        for tree in [(), (directory(11, leaf),), (directory(10, directory(213, data)),),
                     (rc, rc), (directory(10, leaf, leaf),), (directory(10, directory(212)),),
                     (directory(10, directory(212, data, data)),)]:
            with self.subTest(tree=tree), self.assertRaises(ValueError):
                extract(*tree)


if __name__ == '__main__':
    unittest.main()
