"""Link a verified private package in a local copy of the site preview."""

import argparse
from hashlib import sha256
from pathlib import Path
import plistlib
import re
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
HOME = 'Kiyi-Website.html'


def checked_download(folder, digest):
    with (ROOT / 'Info.plist').open('rb') as info:
        app = plistlib.load(info)
    version = app['CFBundleShortVersionString']
    build = app['CFBundleVersion']
    if app.get('KiyiChannel') != 'Preview' or not re.fullmatch(r'[0-9.]+', version) or not build.isdigit():
        raise ValueError('Only numbered preview builds can be linked')
    filename = f'Kiyi-{version}-Preview-{build}-arm64.zip'
    archive = folder / filename
    if sha256(archive.read_bytes()).hexdigest() != digest.lower():
        raise ValueError('Preview checksum mismatch')
    with ZipFile(archive) as package:
        bundle = plistlib.loads(package.read('Kiyi.app/Contents/Info.plist'))
        for key in ('CFBundleIdentifier', 'CFBundleShortVersionString', 'CFBundleVersion', 'KiyiChannel'):
            if bundle.get(key) != app[key]:
                raise ValueError(f'Unexpected {key} in preview')
    return filename


def link_preview(folder, digest=None, *, dmg_digest=None):
    # Rebuild from the unmodified design ZIP so a private link never enters it.
    home = folder / HOME
    if home.is_symlink():
        raise ValueError('Refusing to replace a symlink')
    with ZipFile(folder / 'Kiyi-Site.zip') as archive:
        if sorted(archive.namelist()) != ['Kiyi-Docs.html', HOME]:
            raise ValueError('Unexpected site preview contents')
        local_home = archive.read(HOME).decode('utf-8')
    if dmg_digest is not None:
        from preview_cask import verify_image
        filename = verify_image(folder.resolve(), dmg_digest)[0].name
    elif digest is not None:
        filename = checked_download(folder, digest)
    else:
        filename = None
    if filename:
        target = 'class="pill cta" href="#download"'
        if local_home.count(target) != 1:
            raise ValueError('Missing or ambiguous download button')
        local_home = local_home.replace(target, f'class="pill cta" href="{filename}" download="{filename}"')
    home.write_text(local_home, encoding='utf-8')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--output', type=Path, default=ROOT / 'dist' / 'web')
    package = cli.add_mutually_exclusive_group()
    package.add_argument('--notarized-dmg-sha256', help='Trusted checksum of the private notarized DMG')
    package.add_argument('--sha256', help='Trusted SHA-256 of the private preview ZIP already in the output folder')
    options = cli.parse_args()
    link_preview(options.output, options.sha256, dmg_digest=options.notarized_dmg_sha256)
