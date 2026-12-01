#!/usr/bin/env python3
"""Compile Lean -> C -> native macOS app; Python is only a build tool."""
import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

from build_support import create_icon, require_stopped

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'SRC'
BUILD = ROOT / '.leanedit-build'
APP = ROOT / 'dist/LeanEdit.app'
VERSION = 'leanprover--lean4---v4.35.0-rc3'


def run(*args):
    print('+', ' '.join(map(str, args)), flush=True)
    subprocess.run(list(map(str, args)), cwd=ROOT, check=True)


def main():
    global APP
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--toolchain', type=Path, default=Path.home() / '.elan/toolchains' / VERSION)
    parser.add_argument('--tk-bundle', type=Path, default=ROOT / 'vendor/tcltk-9.0.4')
    parser.add_argument('--gui-test', action='store_true')
    parser.add_argument('--icon', type=Path, default=SOURCE / 'ASSETS/4-graphite.png')
    parser.add_argument('--stage-only', action='store_true',
                        help='Build into a new release folder without replacing the installed app.')
    options = parser.parse_args()
    temporary = ROOT / 'tmp/build'
    temporary.mkdir(parents=True, exist_ok=True)
    os.environ['TMPDIR'] = str(temporary)
    toolchain = options.toolchain.resolve()
    runtime = options.tk_bundle.resolve()
    if not (toolchain / 'bin/lean').exists():
        parser.error('Install Lean 4.35.0-rc3 or supply --toolchain.')
    required_runtime = ('libtcl9.0.dylib', 'libtcl9tk9.0.dylib',
                        '_tcl_data', '_tk_data', 'tcl9')
    missing = [name for name in required_runtime if not (runtime / name).exists()]
    if missing:
        parser.error(f'Incomplete Tcl/Tk runtime at {runtime}: missing {", ".join(missing)}. '
                     'Restore vendor/tcltk-9.0.4 or supply --tk-bundle.')
    if not options.icon.is_file():
        parser.error('Icon source missing: ' + str(options.icon))
    BUILD.mkdir(exist_ok=True)
    if options.stage_only:
        (ROOT / 'dist').mkdir(exist_ok=True)
        release = Path(tempfile.mkdtemp(prefix='LeanEdit-Graphite-', dir=ROOT / 'dist'))
        APP = release / 'LeanEdit.app'
    else:
        release = ROOT / 'dist'
        require_stopped(APP)
    generated = BUILD / 'native'
    generated.mkdir(exist_ok=True)
    run(toolchain / 'bin/lean', '-R', SOURCE / 'LEAN', '-c', generated / 'LeanEdit.c', SOURCE / 'LEAN/CODE/LeanEdit.lean')
    # Check again immediately before replacement; the user may have launched
    # an instance while Lean was compiling. Never infer "not running" on error.
    if not options.stage_only:
        require_stopped(APP)
    # Only replace our own build artifact after successful Lean compilation.
    if APP.exists():
        shutil.rmtree(APP)
    contents = APP / 'Contents'
    binaries = contents / 'MacOS'
    libraries = contents / 'Frameworks'
    resources = contents / 'Resources'
    for folder in (binaries, libraries, resources):
        folder.mkdir(parents=True, exist_ok=True)
    for name in ('libtcl9.0.dylib', 'libtcl9tk9.0.dylib'):
        shutil.copy2(runtime / name, libraries / name)
    for src, dst in (('_tcl_data', 'tcl9.0'), ('_tk_data', 'tk9.0'), ('tcl9', 'tcl9')):
        shutil.copytree(runtime / src, resources / dst, symlinks=False)
    (resources / 'native-startup.tcl').write_text(
        '# LeanEdit has a native Lean entry point.\n'
        '# This startup marker prevents Tk from creating an interactive Wish console.\n')
    os.environ['LEAN_CC'] = '/usr/bin/clang'
    os.environ['MACOSX_DEPLOYMENT_TARGET'] = '14.0'
    # Use macOS 14-compatible static GMP/libuv; the toolchain copies target macOS 15.
    compat = BUILD / 'compat-libs'
    compat.mkdir(exist_ok=True)
    for name in ('libgmp.a', 'libuv.a'):
        dependency = Path('/opt/homebrew/lib') / name
        if not dependency.exists():
            parser.error('Install Homebrew gmp and libuv (static libraries required).')
        if (compat / name).exists():
            (compat / name).unlink()
        shutil.copy2(dependency, compat / name)
    sdk = subprocess.check_output(['/usr/bin/xcrun', '--show-sdk-path'], text=True).strip()
    run(toolchain / 'bin/leanc', '-O2', '-isysroot', sdk, '-I', SOURCE / 'NATIVE/vendor/tcl9.0.4', '-o', binaries / 'LeanEdit',
        generated / 'LeanEdit.c', SOURCE / 'NATIVE/bridge.c', '-L', compat, '-L', toolchain / 'lib', '-L', libraries, '-ltcl9.0', '-ltcl9tk9.0',
        '-Wl,-rpath,@executable_path/../Frameworks')
    create_icon(options.icon, resources / 'LeanEdit-graphite.icns')
    info = {
        'CFBundleExecutable': 'LeanEdit', 'CFBundleName': 'LeanEdit',
        'CFBundleDisplayName': 'LeanEdit', 'CFBundleIdentifier': 'local.productivity.LeanEdit',
        'CFBundleInfoDictionaryVersion': '6.0',
        'CFBundlePackageType': 'APPL', 'CFBundleShortVersionString': '1.3.0', 'CFBundleVersion': '10',
        'CFBundleIconFile': 'LeanEdit-graphite.icns', 'LSMinimumSystemVersion': '14.0',
        'NSHighResolutionCapable': True,
        'CFBundleDocumentTypes': [{'CFBundleTypeName': 'UTF-8 Text', 'CFBundleTypeRole': 'Editor',
                                  'LSHandlerRank': 'Alternate', 'LSItemContentTypes': ['public.text']}],
    }
    with (contents / 'Info.plist').open('wb') as stream:
        plistlib.dump(info, stream)
    licenses = resources / 'Licenses'
    licenses.mkdir()
    shutil.copy2(toolchain / 'LICENSE', licenses / 'Lean-LICENSE')
    shutil.copy2(toolchain / 'LICENSES', licenses / 'Lean-dependencies.txt')
    for package, names in [('gmp', ['COPYING', 'COPYING.LESSERv3']), ('libuv', ['LICENSE', 'LICENSE-extra'])]:
        package_root = (Path('/opt/homebrew/opt') / package).resolve()
        for name in names:
            shutil.copy2(package_root / name, licenses / (package + '-' + name))
    for name in ('Tcl-license.terms', 'Tk-license.terms'):
        shutil.copy2(SOURCE / 'NATIVE/vendor' / name, licenses / name)
    run(binaries / 'LeanEdit', '--self-test')
    if options.gui_test:
        run(binaries / 'LeanEdit', '--gui-self-test')
    for library in libraries.glob('*.dylib'):
        run('/usr/bin/codesign', '--force', '--sign', '-', library)
    run('/usr/bin/codesign', '--force', '--sign', '-', APP)
    run('/usr/bin/codesign', '--verify', '--deep', '--strict', APP)
    zip_path = release / 'LeanEdit-AppleSilicon.zip'
    if zip_path.exists():
        zip_path.unlink()
    run('/usr/bin/ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', APP, zip_path)
    diagnostic = release / 'Diagnose LeanEdit.command'
    shutil.copy2(SOURCE / 'LAUNCH/Diagnose LeanEdit.command', diagnostic)
    diagnostic.chmod(0o755)
    fresh = release / 'Open LeanEdit.command'
    shutil.copy2(SOURCE / 'LAUNCH/Open LeanEdit.command', fresh)
    fresh.chmod(0o755)
    if options.stage_only:
        (BUILD / 'last-staged-release.txt').write_text(str(release) + '\n')
        print('Staged release; existing app was not replaced:', release)
    print('Fresh Finder-style launcher:', fresh)
    print('Diagnostic launcher:', diagnostic)
    print('Built:', APP)
    print('Generated C:', generated / 'LeanEdit.c')

if __name__ == '__main__':
    try:
        main()
    except RuntimeError as error:
        raise SystemExit(str(error))
