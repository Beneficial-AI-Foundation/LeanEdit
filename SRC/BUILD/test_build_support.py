"""Regressions for the guard that prevents replacing a running app."""
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch
from build_support import matching_pids, require_stopped

APP = Path('/tmp/Lean Edit.app')
EXE = APP / 'Contents/MacOS/LeanEdit'

class ProcessGuardTests(unittest.TestCase):
    def test_exact_executable_with_spaces(self):
        self.assertEqual(matching_pids(f' 42 {EXE}\n', EXE), [42])

    def test_multiple_instances(self):
        self.assertEqual(matching_pids(f'42 {EXE}\n73 {EXE}\n', EXE), [42, 73])

    def test_other_bundle_and_command_arguments_do_not_match(self):
        table = f'42 /tmp/other/LeanEdit.app/Contents/MacOS/LeanEdit\n73 /bin/sh {EXE}\n'
        self.assertEqual(matching_pids(table, EXE), [])

    def test_running_instance_blocks_replacement(self):
        with patch('build_support.subprocess.run', return_value=subprocess.CompletedProcess([], 0, f'42 {EXE}\n', '')):
            with self.assertRaisesRegex(RuntimeError, 'running PID.*42'):
                require_stopped(APP)

    def test_no_matching_instance_allows_build(self):
        with patch('build_support.subprocess.run', return_value=subprocess.CompletedProcess([], 0, '1 /sbin/launchd\n', '')):
            require_stopped(APP)

    def test_unavailable_process_list_blocks_replacement(self):
        with patch('build_support.subprocess.run', return_value=subprocess.CompletedProcess([], 1, '', 'Operation not permitted')):
            with self.assertRaisesRegex(RuntimeError, 'Cannot inspect running processes'):
                require_stopped(APP)

    def test_empty_process_list_is_not_proof_of_no_instances(self):
        with patch('build_support.subprocess.run', return_value=subprocess.CompletedProcess([], 0, '', '')):
            with self.assertRaises(RuntimeError):
                require_stopped(APP)

    def test_process_command_cannot_start(self):
        with patch('build_support.subprocess.run', side_effect=PermissionError('Operation not permitted')):
            with self.assertRaisesRegex(RuntimeError, 'Cannot inspect running processes'):
                require_stopped(APP)

    def test_malformed_process_list_blocks_replacement(self):
        with self.assertRaises(RuntimeError):
            matching_pids('unavailable\n', EXE)

if __name__ == '__main__':
    unittest.main()
