#!/usr/bin/env python3
"""Check layer boundaries, all specifications, their proofs and axiom dependencies."""
from pathlib import Path
import csv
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
CATEGORIES = ('Security', 'Privacy', 'Stability', 'Correctness')
AUDIENCES = ('SPECS_FOR_HUMANS', 'SECONDARY_SPECS')


def inspect_consolidation(modules, specs):
    """Reject dropped/weakened contracts, incomplete merges and stale human rows."""
    catalogue = json.loads((LEAN_SOURCE / 'SPEC/catalogue.json').read_text(encoding='utf-8'))
    bodies, descriptions = {}, {}
    for module, (path, _) in modules.items():
        if not module.startswith('SPEC.'):
            continue
        source = path.read_text(encoding='utf-8')
        for name, body in re.findall(r'^def (\w+) : Prop :=\s*(.*?)(?=\n/--|\nend LeanEditSpec)', source, re.M | re.S):
            bodies[name] = ' '.join(body.split())
        if '.SPECS_FOR_HUMANS.' in module:
            for description, name in re.findall(r'/--PRIMARY SPEC\n(.*?)-/\s*def (\w+) : Prop :=', source, re.S):
                descriptions[name] = ' '.join(description.split())
    original = catalogue['original_specifications']
    additional = catalogue['additional_specifications']
    merged = catalogue['merged_primary_specifications']
    assert not (set(original) & set(additional)), 'Additional contracts must have new names'
    contracts = original | additional
    assert not (set(contracts) & set(merged)), 'Merged guarantees must have distinct names'
    assert set(specs) == set(contracts) | set(merged), 'Specification inventory differs from the preservation catalogue'
    for name, digest in contracts.items():
        assert hashlib.sha256(bodies[name].encode()).hexdigest() == digest, ('Contract body changed', name)
    members = [member for group in merged.values() for member in group]
    assert len(members) == len(set(members)), 'A component was merged more than once'
    original_primary = set(catalogue['original_primary_specifications'])
    assert set(members) <= original_primary | set(additional), 'Unknown primary merge component'
    primary = {name for name, module in specs.items() if '.SPECS_FOR_HUMANS.' in module}
    assert primary == (original_primary - set(members)) | set(merged), 'Lost or duplicated human guarantee'
    for name, group in merged.items():
        assert len(group) >= 2 and bodies[name] == ' ∧ '.join(group), ('Merge must be an exact conjunction', name)
        assert all('.SECONDARY_SPECS.' in specs[member] for member in group), (name, 'Components must be internal')
    # The CSV is an optional local deliverable; when present it must match source.
    csv_path = ROOT / 'specs.csv'
    if csv_path.exists():
        with csv_path.open(newline='', encoding='utf-8') as stream:
            rows = list(csv.reader(stream))
        assert rows[0] == ['Folder', 'Topic', 'Spec description', 'Lean spec name']
        category, seen = '', set()
        for row in rows[1:]:
            assert len(row) == 4, row
            if row[0]:
                category = row[0]
            if row[2]:
                name = row[3]
                assert name in primary and name not in seen, ('Missing or duplicate CSV name', name)
                assert row[2] == descriptions[name], ('Stale CSV description', name)
                assert specs[name].split('.')[2] == category, ('Wrong CSV category', name)
                seen.add(name)
            else:
                assert not row[3], row
        assert seen == primary, 'CSV must contain every primary guarantee exactly once'
    return catalogue


def inspect_layers():
    modules = {}
    specs, proofs = {}, {}
    # Sort by POSIX path text: Windows path objects compare case-insensitively.
    for path in sorted(LEAN_SOURCE.rglob('*.lean'), key=lambda path: path.as_posix()):
        if '.lake' in path.parts:
            continue
        relative = path.relative_to(LEAN_SOURCE)
        # SPEC/Challenge.lean and SPEC/Challenge/ are the VeriApps Challenge (claims stated with
        # `:= sorry`, checked by VeriLib's Lean Comparator), not part of the SPEC layer.
        if relative.parts[:2] in {('SPEC', 'Challenge.lean'), ('SPEC', 'Challenge')}:
            continue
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
            if relative != Path('SPEC/All.lean'):
                assert relative.parts[1] in AUDIENCES, (module, 'specification audience')
                if len(relative.parts) == 3:
                    assert relative.name == 'All.lean', (module, 'audience entry point')
                else:
                    assert len(relative.parts) == 4 and relative.parts[2] in CATEGORIES, (module, 'specification category')
            assert not re.search(r'^(?:private\s+)?(?:theorem|axiom)\b', source, re.M), module
            declarations = re.findall(r'^def (\w+)\b', source, re.M)
            if declarations:
                assert len(relative.parts) == 4 and relative.parts[1] in AUDIENCES, (module, 'specification folder')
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
    for audience in AUDIENCES:
        assert {module.split('.')[2] for module in specs.values()
                if module.split('.')[1] == audience} == set(CATEGORIES), ('Every audience must contain all four categories', audience)
    inspect_consolidation(modules, specs)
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
    assert compiled == set(modules), 'Unreachable modules: ' + ', '.join(sorted(set(modules) - compiled))
    audit = '\n'.join(outputs)
    entries = re.findall(r"'LeanEditProofs\.(\w+)' depends on axioms: \[([^\]]*)\]", audit)
    entries += [(name, '') for name in re.findall(r"'LeanEditProofs\.(\w+)' does not depend on any axioms", audit)]
    assert len(entries) == len(specs) and {name for name, _ in entries} == set(specs), 'Missing theorem audit'
    permitted = {'propext', 'Classical.choice', 'Quot.sound'}
    for name, axioms in entries:
        found = {a.strip() for a in axioms.split(',') if a.strip()}
        assert found <= permitted, (name, found - permitted)
    dependencies = [path for path, _ in modules.values()]
    dependencies += [SOURCE / p for p in ['NATIVE/bridge.c', 'LEAN/TCL/resource_guard.tcl', 'LEAN/TCL/resource_guard_tests.tcl', 'LEAN/lakefile.toml', 'LEAN/lean-toolchain', 'LEAN/SPEC/catalogue.json', 'BUILD/check_proofs.py']]
    catalogue = json.loads((LEAN_SOURCE / 'SPEC/catalogue.json').read_text(encoding='utf-8'))
    evidence = {
        'toolchain': toolchain, 'specification_count': len(specs), 'theorem_count': len(proofs),
        'primary_specification_count': sum('.SPECS_FOR_HUMANS.' in m for m in specs.values()),
        'secondary_specification_count': sum('.SECONDARY_SPECS.' in m for m in specs.values()),
        'preserved_original_specification_count': len(catalogue['original_specifications']),
        'additional_specification_count': len(catalogue['additional_specifications']),
        'merged_primary_specifications': catalogue['merged_primary_specifications'],
        'category_counts': {category: {
            'primary': sum(m.startswith('SPEC.SPECS_FOR_HUMANS.' + category + '.') for m in specs.values()),
            'secondary': sum(m.startswith('SPEC.SECONDARY_SPECS.' + category + '.') for m in specs.values())
        } for category in CATEGORIES},
        'theorems': sorted(proofs), 'axioms': sorted(permitted),
        'layers_checked': ['CODE imports neither SPEC nor PROOF', 'SPEC imports no PROOF',
                           'each stated specification has its named proof',
                           'primary and secondary descriptions match their folders',
                           'every specification belongs to one of the four categories',
                           'all project modules are reachable from the audit roots',
                           'all original and additional contract bodies match their fingerprints',
                           'merged primary guarantees are exact conjunctions of their components',
                           'the local CSV, when present, matches every primary guarantee'],
        'specifications': {name: {'statement': specs[name], 'proof': proofs[name],
                                  'category': specs[name].split('.')[2],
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
