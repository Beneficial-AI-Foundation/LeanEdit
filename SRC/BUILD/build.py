#!/usr/bin/env python3
"""Compile Lean -> C -> native macOS app, Linux or Windows install tree; Python is only a build tool.

    python3 SRC/BUILD/build.py [--tk-bundle vendor/tcltk-9.0.4]
    python3 SRC/BUILD/build.py --tcltk-prefix PREFIX --compat-libs DIR   (release build)
    python3 SRC/BUILD/build.py --toolchain LEAN --tk-bundle PREFIX       (Linux)
    python SRC/BUILD/build.py --toolchain LEAN --tk-bundle PREFIX --mingw-sysroot CLANG64   (Windows)

--tk-bundle is the prebuilt Tcl/Tk runtime in vendor/tcltk-9.0.4 and GMP/libuv come from
Homebrew. The release build (SRC/BUILD/release_macos.sh, which VeriLib runs) instead passes
--tcltk-prefix, a Tcl/Tk 9.0.4 Aqua install prefix (lib/libtcl9.0.dylib,
lib/libtcl9tk9.0.dylib, lib/tcl9.0, lib/tk9.0, lib/tcl9) whose dylibs have @rpath/ install
names, and --compat-libs, a directory with static libgmp.a and libuv.a built for macOS 14
plus their license texts in licenses/; release_macos.sh builds both from pinned sources.

On Linux --tk-bundle (or --tcltk-prefix) is a Tcl/Tk 9.0.4 install prefix (lib/libtcl9.0.so,
lib/libtcl9tk9.0.so, lib/tcl9.0, lib/tk9.0) and the result is dist/LeanEdit, an install tree
(bin/LeanEdit, lib/, share/); veriapps-build.toml builds that prefix from pinned sources.

On Windows --tk-bundle is a MinGW Tcl/Tk 9.0.4 install prefix (bin/tcl90.dll, bin/tcl9tk90.dll,
lib/libtcl90.dll.a, lib/libtcl9tk90.dll.a, lib/tcl9.0, lib/tk9.0), --mingw-sysroot the MSYS2
CLANG64 folder with the C headers, and the result is dist/LeanEdit (LeanEdit.exe, the DLLs,
lib/, licenses/) packed as dist/LeanEdit-windows-x86_64.zip; SRC/BUILD/release_windows.ps1
builds all of it from pinned sources.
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
    parser.add_argument('--mingw-sysroot', type=Path,
                        help='Windows: MinGW-w64 (MSYS2 CLANG64) folder whose include/ has the C headers')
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
    if sys.platform == 'win32':
        return build_windows(parser, options, toolchain, runtime)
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
        'CFBundlePackageType': 'APPL', 'CFBundleShortVersionString': '1.4.3', 'CFBundleVersion': '16',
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
    if (ROOT / 'LICENSE').is_file():
        shutil.copy2(ROOT / 'LICENSE', licenses / 'LeanEdit-LICENSE')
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
    # A short README for Linux at the top of the archive (STORE-6), and LeanEdit's own license.
    shutil.copy2(SOURCE / 'DOC/README-Linux.txt', tree / 'README.txt')
    if (ROOT / 'LICENSE').is_file():
        shutil.copy2(ROOT / 'LICENSE', licenses / 'LeanEdit-LICENSE')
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


WINDOWS_ZIP = ROOT / 'dist/LeanEdit-windows-x86_64.zip'
WINDOWS_DLLS = ('tcl90.dll', 'tcl9tk90.dll')
# DLLs Windows 10 1903+ / Server 2022 itself provides (icu.dll is the system ICU
# Lean links against); anything else LeanEdit.exe or the Tcl/Tk DLLs import
# must ship in the tree (and so must be listed in WINDOWS_DLLS).
WINDOWS_SYSTEM_DLLS = {'kernel32.dll', 'user32.dll', 'gdi32.dll', 'advapi32.dll', 'shell32.dll',
                       'ole32.dll', 'oleaut32.dll', 'comdlg32.dll', 'comctl32.dll', 'imm32.dll',
                       'winspool.drv', 'netapi32.dll', 'userenv.dll', 'ws2_32.dll', 'psapi.dll',
                       'iphlpapi.dll', 'dbghelp.dll', 'crypt32.dll', 'bcrypt.dll', 'ucrtbase.dll',
                       'icu.dll'}


def pe_imports(path):
    """Names of the DLLs a PE image imports (import directory only)."""
    import struct
    data = Path(path).read_bytes()
    pe = struct.unpack_from('<I', data, 0x3C)[0]
    sections = struct.unpack_from('<H', data, pe + 6)[0]
    optional = pe + 24
    size = struct.unpack_from('<H', data, pe + 20)[0]
    magic = struct.unpack_from('<H', data, optional)[0]
    directories = optional + (112 if magic == 0x20B else 96)
    rva = struct.unpack_from('<I', data, directories + 8)[0]
    table = [struct.unpack_from('<IIII', data, pe + 24 + size + 40 * i + 8) for i in range(sections)]

    def offset(address):
        for virtual_size, virtual, raw_size, raw in table:
            if virtual <= address < virtual + max(virtual_size, raw_size):
                return raw + address - virtual
        raise ValueError(f'{path}: RVA {address:#x} outside sections')
    names, entry = [], offset(rva)
    while True:
        fields = struct.unpack_from('<IIIII', data, entry)
        if not any(fields):
            return names
        start = offset(fields[3])
        names.append(data[start:data.index(b'\0', start)].decode('ascii'))
        entry += 20


def deterministic_zip(tree, archive, epoch):
    """Zip `tree` as `<tree name>/...` with sorted entries, one fixed timestamp
    (SOURCE_DATE_EPOCH, UTC, clamped to the zip epoch 1980) and fixed attributes,
    so the same files always give the same bytes."""
    import time
    import zipfile
    stamp = time.gmtime(max(epoch, 315532800))[:6]
    entries = sorted(tree.rglob('*'), key=lambda p: p.relative_to(tree).as_posix())
    if archive.exists():
        archive.unlink()
    with zipfile.ZipFile(archive, 'w') as stream:
        for path in [tree] + entries:
            name = tree.name + '/' + path.relative_to(tree).as_posix() if path != tree else tree.name
            if path.is_dir():
                info = zipfile.ZipInfo(name + '/', stamp)
                info.external_attr = (0o40755 << 16) | 0x10
                info.create_system = 3
                stream.writestr(info, b'')
            else:
                info = zipfile.ZipInfo(name, stamp)
                info.external_attr = (0o100644 << 16) | 0x20
                info.create_system = 3
                info.compress_type = zipfile.ZIP_DEFLATED
                stream.writestr(info, path.read_bytes(), compresslevel=9)


def remove_tree(path):
    """shutil.rmtree that also removes read-only files (Tcl installs its scripts read-only;
    Windows refuses to delete those)."""
    import stat

    def writable(function, name, _):
        os.chmod(name, stat.S_IWRITE)
        function(name)
    shutil.rmtree(path, onerror=writable)


def build_windows(parser, options, toolchain, prefix):
    """Windows layout: dist/LeanEdit/{LeanEdit.exe, Tcl/Tk DLLs, lib/, licenses/}.

    Lean's Windows toolchain (clang targeting x86_64-w64-windows-gnu, UCRT)
    compiles and links everything; it ships import libraries but no C library
    headers, so bridge.c takes the MinGW-w64 headers from --mingw-sysroot (the
    MSYS2 CLANG64 environment that also built Tcl/Tk). The executable uses the
    GUI subsystem; Lean's own manifest (UTF-8 active code page) is linked in."""
    if not (toolchain / 'bin/lean.exe').exists():
        parser.error('Supply --toolchain with the Lean 4.35.0-rc3 Windows release (bin/lean.exe).')
    sysroot = options.mingw_sysroot
    if sysroot is None or not (sysroot / 'include/windows.h').exists():
        parser.error('Supply --mingw-sysroot with a MinGW-w64 root containing include/windows.h '
                     '(e.g. C:/msys64/clang64).')
    sysroot = sysroot.resolve()
    for name in WINDOWS_DLLS:
        if not (prefix / 'bin' / name).exists():
            parser.error(f'--tk-bundle must be a Tcl/Tk 9.0.4 MinGW prefix containing bin/{name}.')
    for name in ('libtcl90.dll.a', 'libtcl9tk90.dll.a'):
        if not (prefix / 'lib' / name).exists():
            parser.error(f'Tcl/Tk prefix lacks the import library lib/{name}.')
    for name in ('tcl9.0', 'tk9.0'):
        if not (prefix / 'lib' / name / ('init.tcl' if name == 'tcl9.0' else 'tk.tcl')).exists():
            parser.error(f'Tcl/Tk prefix lacks lib/{name} script library.')
    BUILD.mkdir(exist_ok=True)
    generated = BUILD / 'native'
    generated.mkdir(exist_ok=True)
    run(toolchain / 'bin/lean.exe', '-R', SOURCE / 'LEAN', '-c', generated / 'LeanEdit.c', SOURCE / 'LEAN/CODE/LeanEdit.lean')
    tree = TREE
    if tree.exists():
        remove_tree(tree)
    resources, licenses = tree / 'lib', tree / 'licenses'
    for folder in (resources, licenses):
        folder.mkdir(parents=True, exist_ok=True)
    for name in WINDOWS_DLLS:
        shutil.copy2(prefix / 'bin' / name, tree / name)
    # Script libraries and the Tcl 9 module path (tcl9/9.0/*.tm); the bridge
    # points TCL_LIBRARY/TK_LIBRARY at lib\tcl9.0 and lib\tk9.0.
    for name in ('tcl9.0', 'tk9.0', 'tcl9'):
        if (prefix / 'lib' / name).exists():
            shutil.copytree(prefix / 'lib' / name, resources / name, symlinks=False)
    (resources / 'native-startup.tcl').write_bytes(
        b'# LeanEdit has a native Lean entry point.\n'
        b'# This startup marker prevents Tk from creating an interactive Wish console.\n')
    # bridge.c needs the full C library and Win32 headers. leanc's include path
    # holds only a reduced set of compiler headers (and a two-function windows.h
    # stub), so compile the bridge with the same Lean clang but the sysroot's
    # compiler and MinGW-w64 headers, then let leanc compile the generated C
    # and link everything with its usual flags.
    clang_headers = sorted((sysroot / 'lib/clang').glob('*/include'))
    if not clang_headers:
        parser.error('--mingw-sysroot lacks lib/clang/<version>/include (install its clang).')
    # Source and Lean header paths (lean.h's __FILE__) must not depend on where
    # the tree or the toolchain lives; leanc spells its include dir with a
    # lower-case drive letter.
    lean_dir = str(toolchain)
    prefix_map = ['-ffile-prefix-map=' + str(ROOT) + '=.',
                  '-ffile-prefix-map=' + lean_dir + '=lean',
                  '-ffile-prefix-map=' + lean_dir[:1].lower() + lean_dir[1:] + '=lean']
    bridge = BUILD / 'bridge-windows.o'
    run(toolchain / 'bin/clang.exe', '--target=x86_64-w64-windows-gnu', '-O2', *prefix_map,
        '-nostdinc', '-isystem', clang_headers[-1], '-isystem', sysroot / 'include',
        '-I', toolchain / 'include', '-I', SOURCE / 'NATIVE/vendor/tcl9.0.4',
        '-c', SOURCE / 'NATIVE/bridge.c', '-o', bridge)
    # The program's icon (SRC/ASSETS/LeanEdit.ico, from the same artwork as the macOS
    # and Linux icon) as a resource object; relative paths keep it independent of ROOT.
    windres = sysroot / 'bin/windres.exe'
    if not windres.exists():
        parser.error('--mingw-sysroot lacks bin/windres.exe (install its llvm-tools).')
    icon = BUILD / 'LeanEdit-icon.o'
    run(windres, '-i', (SOURCE / 'NATIVE/LeanEdit.rc').relative_to(ROOT), '-O', 'coff', '-o', icon)
    # No timestamps or build paths in the image: the same inputs give the same bytes.
    # Programs start through bridge.c's editor_process_spawn (cmd.exe, default browser).
    run(toolchain / 'bin/leanc.exe', '-O2', *prefix_map, '-Dlean_io_process_spawn=editor_process_spawn',
        '-o', tree / 'LeanEdit.exe', generated / 'LeanEdit.c', bridge, icon,
        '-L', prefix / 'lib', '-ltcl90', '-ltcl9tk90',
        '-Wl,--subsystem,windows', '-Wl,--no-insert-timestamp', '-Wl,--build-id=none')
    imports = {tree / name: pe_imports(tree / name) for name in ('LeanEdit.exe',) + WINDOWS_DLLS}
    for image, names in imports.items():
        foreign = [n for n in names if n.lower() not in WINDOWS_SYSTEM_DLLS | set(WINDOWS_DLLS)
                   and not n.lower().startswith('api-ms-win-crt-')]
        print(image.name, 'imports', ', '.join(names))
        if foreign:
            parser.error(f'{image.name} needs DLLs that are not shipped: {", ".join(foreign)}')
    shutil.copy2(toolchain / 'LICENSE', licenses / 'Lean-LICENSE')
    # Lean's LICENSES also covers the GMP, libuv, LLVM libc++/libunwind and MinGW-w64
    # runtime code linked from its toolchain.
    shutil.copy2(toolchain / 'LICENSES', licenses / 'Lean-dependencies.txt')
    for name in ('Tcl-license.terms', 'Tk-license.terms'):
        shutil.copy2(SOURCE / 'NATIVE/vendor' / name, licenses / name)
    # The Tcl/Tk DLLs contain MinGW-w64 CRT startup code from the sysroot.
    crt = sysroot / 'share/licenses/crt'
    if crt.is_dir():
        for item in sorted(crt.iterdir()):
            if item.is_file():
                shutil.copy2(item, licenses / ('mingw-w64-' + item.name))
    # A short README for Windows (STORE-6), and LeanEdit's own license.
    shutil.copy2(SOURCE / 'DOC/README-Windows.txt', tree / 'README.txt')
    if (ROOT / 'LICENSE').is_file():
        shutil.copy2(ROOT / 'LICENSE', licenses / 'LeanEdit-LICENSE')
    # A GUI-subsystem program: collect its output through pipes.
    for flag in ['--self-test'] + (['--gui-self-test'] if options.gui_test else []):
        print('+', tree / 'LeanEdit.exe', flag, flush=True)
        test = subprocess.run([str(tree / 'LeanEdit.exe'), flag], cwd=ROOT, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        sys.stdout.flush()
        sys.stdout.buffer.write(test.stdout)
        sys.stdout.buffer.flush()
        if test.returncode:
            raise SystemExit(f'LeanEdit.exe {flag} failed with exit status {test.returncode}')
    epoch = int(os.environ.get('SOURCE_DATE_EPOCH', '315532800'))
    deterministic_zip(tree, WINDOWS_ZIP, epoch)
    print('Built:', tree)
    print('Archive:', WINDOWS_ZIP)
    print('Generated C:', generated / 'LeanEdit.c')


if __name__ == '__main__':
    try:
        main()
    except RuntimeError as error:
        raise SystemExit(str(error))
