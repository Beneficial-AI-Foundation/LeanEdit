"""Process checks and PNG-to-ICNS packaging for LeanEdit."""
import os
from pathlib import Path
import subprocess


def matching_pids(process_table, executable):
    target = os.path.realpath(executable)
    pids = []
    for line in process_table.splitlines():
        if not line.strip():
            continue
        fields = line.strip().split(None, 1)
        if len(fields) != 2 or not fields[0].isdigit():
            raise RuntimeError('Unrecognized process-list output; refusing to replace the app.')
        if os.path.realpath(fields[1]) == target:
            pids.append(int(fields[0]))
    return pids


def require_stopped(app):
    """Fail closed, never kill editors that may have unsaved documents."""
    try:
        result = subprocess.run(['/bin/ps', '-Aww', '-o', 'pid=', '-o', 'comm='],
                                text=True, capture_output=True)
    except OSError as error:
        raise RuntimeError('Cannot inspect running processes; refusing to replace '
                           f'{app}. {error}\nUse --stage-only to build a separate release, '
                           'or run the normal build in a desktop Terminal.') from error
    if result.returncode != 0 or not result.stdout.strip():
        detail = result.stderr.strip() or 'process list unavailable'
        raise RuntimeError('Cannot inspect running processes; refusing to replace '
                           f'{app}. {detail}\nUse --stage-only to build a separate release, '
                           'or run the normal build in a desktop Terminal.')
    pids = matching_pids(result.stdout, app / 'Contents/MacOS/LeanEdit')
    if pids:
        raise RuntimeError(f'Refusing to replace {app}: running PID(s) '
                           + ', '.join(map(str, pids))
                           + '. Save work and quit those instances first. For a windowless '
                           'process, inspect its version/start time with sample and lsappinfo, '
                           'then terminate only the confirmed stale PID. Re-run the build afterward.')


def create_icon(png, destination):
    """Preserve the supplied artwork; generate standard macOS icon sizes."""
    png = Path(png).resolve()
    destination = Path(destination).resolve()
    if not png.is_file():
        raise FileNotFoundError(f'Icon source missing: {png}')
    destination.parent.mkdir(parents=True, exist_ok=True)
    from PIL import Image
    with Image.open(png) as artwork:
        if artwork.size != (1024, 1024):
            raise ValueError('LeanEdit icon artwork must be a 1024 x 1024 PNG.')
        artwork.convert('RGBA').save(destination, format='ICNS')


def create_icon_without_pillow(png, destination):
    """Byte-for-byte reproducible ICNS for release builds, with no image library:
    the supplied 1024 x 1024 PNG stored unchanged as the 'ic10' (512 pt @2x)
    entry; macOS scales it for the smaller sizes."""
    import struct
    data = Path(png).read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n' or struct.unpack('>II', data[16:24]) != (1024, 1024):
        raise ValueError('LeanEdit icon artwork must be a 1024 x 1024 PNG.')
    entry = b'ic10' + struct.pack('>I', 8 + len(data)) + data
    destination = Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(b'icns' + struct.pack('>I', 8 + len(entry)) + entry)
