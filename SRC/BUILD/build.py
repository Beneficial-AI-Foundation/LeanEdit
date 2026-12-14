#!/usr/bin/env python3
"""Compile Lean -> C -> native macOS app or Linux install tree; Python is only a build tool.

    python3 SRC/BUILD/build.py [--tk-bundle vendor/tcltk-9.0.4]
    python3 SRC/BUILD/build.py --tcltk-prefix PREFIX --compat-libs DIR   (release build)
    python3 SRC/BUILD/build.py --toolchain LEAN --tk-bundle PREFIX       (Linux)

--tk-bundle is the prebuilt Tcl/Tk runtime in vendor/tcltk-9.0.4 and GMP/libuv come from
Homebrew. The release build (SRC/BUILD/release_macos.sh, which VeriLib runs) instead passes
--tcltk-prefix, a Tcl/Tk 9.0.4 Aqua install prefix (lib/libtcl9.0.dylib,
lib/libtcl9tk9.0.dylib, lib/tcl9.0, lib/tk9.0, lib/tcl9) whose dylibs have @rpath/ install
names, and --compat-libs, a directory with static libgmp.a and libuv.a built for macOS 14
plus their license texts in licenses/; release_macos.sh builds both from pinned sources.

On Linux --tk-bundle (or --tcltk-prefix) is a Tcl/Tk 9.0.4 install prefix (lib/libtcl9.0.so,
lib/libtcl9tk9.0.so, lib/tcl9.0, lib/tk9.0) and the result is dist/LeanEdit, an install tree
(bin/LeanEdit, lib/, share/); veriapps-build.toml builds that prefix from pinned sources.
"""
import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tarfile
import tempfile

# Python's isolated mode (-I, used by the release build) leaves the script's folder off sys.path.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_support import create_icon, create_icon_without_pillow, require_stopped

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'SRC'
BUILD = ROOT / '.leanedit-build'
APP = ROOT / 'dist/LeanEdit.app'
TREE = ROOT / 'dist/LeanEdit'
VERSION = 'leanprover--lean4---v4.35.0-rc3'


def run(*args):
    print('+', ' '.join(map(str, args)), flush=True)
    subprocess.run(list(map(str, args)), cwd=ROOT, check=True)


def main():
    global APP
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--toolchain', type=Path, default=Path.home() / '.elan/toolchains' / VERSION)
    parser.add_argument('--tk-bundle', type=Path, default=ROOT / 'vendor/tcltk-9.0.4')
    parser.add_argument('--tcltk-prefix', type=Path,
                        help='Tcl/Tk 9.0.4 install prefix (Aqua dylibs with @rpath install names)')
    parser.add_argument('--compat-libs', type=Path,
                        help='directory with static libgmp.a, libuv.a and licenses/ (default: Homebrew /opt/homebrew)')
    parser.add_argument('--gui-test', action='store_true')
    parser.add_argument('--icon', type=Path, default=SOURCE / 'ASSETS/4-graphite.png')
    parser.add_argument('--stage-only', action='store_true',
                        help='Build into a new release folder without replacing the installed app.')
    options = parser.parse_args()
    temporary = ROOT / 'tmp/build'
    temporary.mkdir(parents=True, exist_ok=True)
    os.environ['TMPDIR'] = str(temporary)
    toolchain = options.toolchain.resolve()
    runtime = (options.tcltk_prefix or options.tk_bundle).resolve()
    if not (toolchain / 'bin/lean').exists():
        parser.error('Install Lean 4.35.0-rc3 or supply --toolchain.')
    if sys.platform.startswith('linux'):
        return build_linux(parser, options, toolchain, runtime)
    if options.tcltk_prefix:
        # Tcl/Tk install prefix built from source (release_macos.sh).
        tk_libraries = runtime / 'lib'
        tk_data = (('tcl9.0', 'tcl9.0'), ('tk9.0', 'tk9.0'), ('tcl9', 'tcl9'))
        for name in ('libtcl9.0.dylib', 'libtcl9tk9.0.dylib', 'tcl9.0/init.tcl', 'tk9.0/tk.tcl'):
            if not (tk_libraries / name).exists():
                parser.error(f'--tcltk-prefix must be a Tcl/Tk 9.0.4 prefix containing lib/{name}.')
    else:
        # Prebuilt runtime bundle (vendor/tcltk-9.0.4).
        tk_libraries = runtime
        tk_data = (('_tcl_data', 'tcl9.0'), ('_tk_data', 'tk9.0'), ('tcl9', 'tcl9'))
        required_runtime = ('libtcl9.0.dylib', 'libtcl9tk9.0.dylib',
                            '_tcl_data', '_tk_data', 'tcl9')
        missing = [name for name in required_runtime if not (runtime / name).exists()]
        if missing:
            parser.error(f'Incomplete Tcl/Tk runtime at {runtime}: missing {", ".join(missing)}. '
                         'Restore vendor/tcltk-9.0.4 or supply --tk-bundle (or --tcltk-prefix).')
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
        shutil.copy2(tk_libraries / name, libraries / name)
    for src, dst in tk_data:
        shutil.copytree(tk_libraries / src, resources / dst, symlinks=False)
    (resources / 'native-startup.tcl').write_text(
        '# LeanEdit has a native Lean entry point.\n'
        '# This startup marker prevents Tk from creating an interactive Wish console.\n')
    os.environ['LEAN_CC'] = '/usr/bin/clang'
    os.environ['MACOSX_DEPLOYMENT_TARGET'] = '14.0'
    # Use macOS 14-compatible static GMP/libuv; the toolchain copies target macOS 15.
    compat = BUILD / 'compat-libs'
    compat.mkdir(exist_ok=True)
    compat_source = options.compat_libs.resolve() if options.compat_libs else Path('/opt/homebrew/lib')
    for name in ('libgmp.a', 'libuv.a'):
        dependency = compat_source / name
        if not dependency.exists():
            parser.error(f'--compat-libs lacks {name}.' if options.compat_libs else
                         'Install Homebrew gmp and libuv (static libraries required), or supply --compat-libs.')
        if (compat / name).exists():
            (compat / name).unlink()
        shutil.copy2(dependency, compat / name)
    sdk = subprocess.check_output(['/usr/bin/xcrun', '--show-sdk-path'], text=True).strip()
    # Reproducibility: no build-directory paths in the binary (-ffile-prefix-map) and no
    # debug map naming temporary object files (-Wl,-S).
    run(toolchain / 'bin/leanc', '-O2', '-isysroot', sdk, '-ffile-prefix-map=' + str(ROOT) + '=.',
        '-ffile-prefix-map=' + str(toolchain) + '=/lean',
        '-I', SOURCE / 'NATIVE/vendor/tcl9.0.4', '-o', binaries / 'LeanEdit',
        generated / 'LeanEdit.c', SOURCE / 'NATIVE/bridge.c', '-L', compat, '-L', toolchain / 'lib', '-L', libraries,
        '-ltcl9.0', '-ltcl9tk9.0', '-Wl,-rpath,@executable_path/../Frameworks', '-Wl,-S')
    # The release build needs no image library and gives the same icon bytes every time.
    (create_icon_without_pillow if options.tcltk_prefix else create_icon)(
        options.icon, resources / 'LeanEdit-graphite.icns')
    info = {
        'CFBundleExecutable': 'LeanEdit', 'CFBundleName': 'LeanEdit',
        'CFBundleDisplayName': 'LeanEdit', 'CFBundleIdentifier': 'org.baif.leanedit',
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
    if options.compat_libs:
        texts = sorted((compat_source / 'licenses').glob('*'))
        if not any(text.name.startswith('gmp-') for text in texts) or \
                not any(text.name.startswith('libuv-') for text in texts):
            parser.error('--compat-libs lacks licenses/gmp-* and licenses/libuv-*.')
        for text in texts:
            shutil.copy2(text, licenses / text.name)
    else:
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

LINUX_LIBS = ('libtcl9.0.so', 'libtcl9tk9.0.so')


def build_linux(parser, options, toolchain, prefix):
    """Linux layout: dist/LeanEdit/{bin,lib,share/leanedit,share/licenses,share/applications,share/icons}."""
    for name in LINUX_LIBS:
        if not (prefix / 'lib' / name).exists():
            parser.error(f'--tk-bundle must be a Tcl/Tk 9.0.4 prefix containing lib/{name} '
                         '(build Tcl/Tk 9.0.4 from source with --prefix=<dir>).')
    for name in ('tcl9.0', 'tk9.0'):
        if not (prefix / 'lib' / name / ('init.tcl' if name == 'tcl9.0' else 'tk.tcl')).exists():
            parser.error(f'Tcl/Tk prefix lacks lib/{name} script library.')
    for name in ('libgmp.a', 'libuv.a'):
        if not (toolchain / 'lib' / name).exists():
            parser.error(f'Toolchain lacks lib/{name}.')
    if not options.icon.is_file():
        parser.error('Icon source missing: ' + str(options.icon))
    BUILD.mkdir(exist_ok=True)
    generated = BUILD / 'native'
    generated.mkdir(exist_ok=True)
    run(toolchain / 'bin/lean', '-R', SOURCE / 'LEAN', '-c', generated / 'LeanEdit.c', SOURCE / 'LEAN/CODE/LeanEdit.lean')
    tree = TREE
    if tree.exists():
        shutil.rmtree(tree)
    binaries, libraries = tree / 'bin', tree / 'lib'
    resources, licenses = tree / 'share/leanedit', tree / 'share/licenses/leanedit'
    for folder in (binaries, libraries, resources, licenses):
        folder.mkdir(parents=True, exist_ok=True)
    for name in LINUX_LIBS:
        shutil.copy2(prefix / 'lib' / name, libraries / name)
    for name in ('tcl9.0', 'tk9.0'):
        shutil.copytree(prefix / 'lib' / name, resources / name, symlinks=False)
    # Tcl 9 module path (tcl9/9.0/*.tm: msgcat, tcltest, ...) beside the script library.
    if (prefix / 'lib/tcl9').exists():
        shutil.copytree(prefix / 'lib/tcl9', resources / 'tcl9', symlinks=False)
    (resources / 'native-startup.tcl').write_text(
        '# LeanEdit has a native Lean entry point.\n'
        '# This startup marker prevents Tk from creating an interactive Wish console.\n')
    # The toolchain's clang has no libc headers on Linux (bridge.c needs them),
    # so leanc drives the system compiler; gmp/libuv still link statically
    # from the toolchain's lib directory.
    os.environ.setdefault('LEAN_CC', shutil.which('cc') or shutil.which('gcc') or 'cc')
    run(toolchain / 'bin/leanc', '-O2', '-ffile-prefix-map=' + str(ROOT) + '=.',
        '-I', SOURCE / 'NATIVE/vendor/tcl9.0.4', '-o', binaries / 'LeanEdit',
        generated / 'LeanEdit.c', SOURCE / 'NATIVE/bridge.c', '-L', toolchain / 'lib', '-L', libraries,
        '-ltcl9.0', '-ltcl9tk9.0', '-Wl,-rpath,$ORIGIN/../lib')
    (tree / 'share/applications').mkdir(parents=True)
    (tree / 'share/applications/leanedit.desktop').write_text(
        '[Desktop Entry]\nType=Application\nName=LeanEdit\n'
        'Comment=NEdit-style text editor written in Lean\n'
        'Exec=LeanEdit %F\nTryExec=LeanEdit\nIcon=leanedit\nTerminal=false\n'
        'Categories=Utility;TextEditor;\nMimeType=text/plain;\nStartupNotify=false\n')
    icons = tree / 'share/icons/hicolor/1024x1024/apps'
    icons.mkdir(parents=True)
    shutil.copy2(options.icon, icons / 'leanedit.png')
    shutil.copy2(toolchain / 'LICENSE', licenses / 'Lean-LICENSE')
    # Lean's LICENSES also covers the GMP and libuv code linked from its toolchain.
    shutil.copy2(toolchain / 'LICENSES', licenses / 'Lean-dependencies.txt')
    for name in ('Tcl-license.terms', 'Tk-license.terms'):
        shutil.copy2(SOURCE / 'NATIVE/vendor' / name, licenses / name)
    shutil.copy2(SOURCE / 'DOC/README.txt', resources / 'README.txt')
    run(binaries / 'LeanEdit', '--self-test')
    if options.gui_test:
        run(binaries / 'LeanEdit', '--gui-self-test')
    archive = ROOT / 'dist/LeanEdit-linux-x86_64.tar.gz'
    if archive.exists():
        archive.unlink()
    with tarfile.open(archive, 'w:gz') as stream:
        stream.add(tree, arcname='LeanEdit')
    print('Built:', tree)
    print('Archive:', archive)
    print('Generated C:', generated / 'LeanEdit.c')


if __name__ == '__main__':
    try:
        main()
    except RuntimeError as error:
        raise SystemExit(str(error))
