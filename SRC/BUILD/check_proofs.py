#!/usr/bin/env python3
"""Check layer boundaries, all specifications, their proofs and axiom dependencies."""
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'SRC'
LEAN_SOURCE = SOURCE / 'LEAN'
LEAN = Path(os.environ.get('LEANEDIT_LEAN', str(Path.home() / '.elan/toolchains/leanprover--lean4---v4.35.0-rc3/bin/lean')))


def inspect_layers():
    modules = {}
    specs, proofs = {}, {}
    # Sort by POSIX path text: Windows path objects compare case-insensitively.
    for path in sorted(LEAN_SOURCE.rglob('*.lean'), key=lambda path: path.as_posix()):
        if '.lake' in path.parts:
            continue
        relative = path.relative_to(LEAN_SOURCE)
        assert relative.parts[0] in {'CODE', 'SPEC', 'PROOF'}, relative
        module = '.'.join(relative.with_suffix('').parts)
        source = path.read_text(encoding='utf-8')
        imports = re.findall(r'^import\s+(\S+)\s*$', source, re.M)
        layer = relative.parts[0]
        for dependency in imports:
            if layer == 'CODE':
                assert not dependency.startswith(('SPEC.', 'PROOF.')), (module, dependency)
            elif layer == 'SPEC':
                assert not dependency.startswith('PROOF.'), (module, dependency)
        if layer == 'SPEC':
            assert not re.search(r'^(?:private\s+)?(?:theorem|axiom)\b', source, re.M), module
            declarations = re.findall(r'^def (\w+)\b', source, re.M)
            if declarations:
                assert len(relative.parts) == 3 and relative.parts[1] in {
                    'SPECS_FOR_HUMANS', 'SECONDARY_SPECS'}, (module, 'specification folder')
                marker = ('PRIMARY SPEC' if relative.parts[1] == 'SPECS_FOR_HUMANS'
                          else 'SECONDARY SPEC')
                for name in declarations:
                    assert re.search(r'/--' + marker + r'\n(?:(?!-/).)*-/\s*\ndef '
                                     + name + r'\b', source, re.S), (module, name, marker)
            for name in re.findall(r'^def (\w+) : Prop :=', source, re.M):
                assert name not in specs, name
                specs[name] = module
        if layer == 'PROOF':
            for name, stated_spec in re.findall(r'^theorem (\w+) : LeanEditSpec\.(\w+) :=', source, re.M):
                assert name == stated_spec and name not in proofs, name
                proofs[name] = module
        modules[module] = (path, imports)
    assert set(specs) == set(proofs), 'Every specification must have exactly one matching theorem'
    assert len(specs) >= 51, 'The existing 51 specifications must be preserved'
    return modules, specs, proofs


def main():
    modules, specs, proofs = inspect_layers()
    temporary = ROOT / 'tmp/build'
    temporary.mkdir(parents=True, exist_ok=True)
    cache = ROOT / '.leanedit-build/proofs'
    cache.mkdir(parents=True, exist_ok=True)
    # A fresh import path prevents old proof artifacts from hiding missing dependencies.
    build = Path(tempfile.mkdtemp(prefix='layers-', dir=cache))
    env = dict(os.environ, LEAN_PATH=str(build), TMPDIR=str(temporary))
    def run(*args):
        result = subprocess.run([str(LEAN), *map(str, args)], cwd=ROOT, env=env,
                                text=True, capture_output=True)
        if result.returncode:
            raise SystemExit(result.stdout + result.stderr)
        return result.stdout + result.stderr
    version = run('--version').strip()
    # Proof checking is platform-independent; omit the host triple so macOS, Linux and
    # Windows runs of the same toolchain produce an identical record.
    toolchain = re.sub(r'^(Lean \(version [^,]+), [^,]+, (commit )', r'\1, \2', version)
    compiled, visiting, outputs = set(), set(), []
    def compile_module(name):
        if name in compiled:
            return
        assert name not in visiting, 'Cyclic project imports: ' + name
        visiting.add(name)
        path, imports = modules[name]
        for dependency in imports:
            if dependency in modules:
                compile_module(dependency)
        target = build / Path(*name.split('.')).with_suffix('.olean')
        target.parent.mkdir(parents=True, exist_ok=True)
        outputs.append(run('-DwarningAsError=true', '-R', LEAN_SOURCE, '-o', target, path))
        visiting.remove(name)
        compiled.add(name)
    # Compile implementation and statements before any project proof artifacts exist.
    compile_module('CODE.LeanEdit')
    assert all(name.startswith('CODE.') for name in compiled)
    compile_module('SPEC.All')
    assert all(not name.startswith('PROOF.') for name in compiled)
    print('PASS: CODE builds alone; SPEC builds without PROOF.', flush=True)
    compile_module('PROOF.All')
    compile_module('PROOF.Counterexamples')
    audit = '\n'.join(outputs)
    entries = re.findall(r"'LeanEditProofs\.(\w+)' depends on axioms: \[([^\]]*)\]", audit)
    entries += [(name, '') for name in re.findall(r"'LeanEditProofs\.(\w+)' does not depend on any axioms", audit)]
    assert len(entries) == len(specs) and {name for name, _ in entries} == set(specs), 'Missing theorem audit'
    permitted = {'propext', 'Classical.choice', 'Quot.sound'}
    for name, axioms in entries:
        found = {a.strip() for a in axioms.split(',') if a.strip()}
        assert found <= permitted, (name, found - permitted)
    dependencies = [path for path, _ in modules.values()]
    dependencies += [SOURCE / p for p in ['NATIVE/bridge.c', 'TCL/resource_guard.tcl', 'TCL/resource_guard_tests.tcl', 'LEAN/lakefile.toml', 'LEAN/lean-toolchain']]
    evidence = {
        'toolchain': toolchain, 'specification_count': len(specs), 'theorem_count': len(proofs),
        'primary_specification_count': sum('.SPECS_FOR_HUMANS.' in m for m in specs.values()),
        'secondary_specification_count': sum('.SECONDARY_SPECS.' in m for m in specs.values()),
        'theorems': sorted(proofs), 'axioms': sorted(permitted),
        'layers_checked': ['CODE imports neither SPEC nor PROOF', 'SPEC imports no PROOF',
                           'each stated specification has its named proof',
                           'primary and secondary descriptions match their folders'],
        'specifications': {name: {'statement': specs[name], 'proof': proofs[name],
                                  'kind': 'primary' if '.SPECS_FOR_HUMANS.' in specs[name] else 'secondary'} for name in specs},
        'sha256': {path.relative_to(ROOT).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
                   for path in sorted(dependencies, key=lambda path: path.as_posix())}}
    # LF on every platform (Windows text mode would write CRLF), so all records compare equal.
    with open(ROOT / 'verification.json', 'w', encoding='utf-8', newline='\n') as record:
        record.write(json.dumps(evidence, indent=2) + '\n')
    (cache / 'verification.log').write_text(version + '\n' + audit, encoding='utf-8')
    print(f'PASS: {len(specs)} specifications, {len(proofs)} universal theorems; standard-axiom audit passed.')


if __name__ == '__main__':
    main()
