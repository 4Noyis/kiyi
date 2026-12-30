"""Offline checks for README artwork, links and release downloads."""

from hashlib import sha256
from html.parser import HTMLParser
from pathlib import Path
import plistlib
import re
import runpy
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


class Markup(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.ids, self.targets, self.files = [], [], []
        self.feed(path.read_text(encoding='utf-8'))
        self.close()

    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key == 'id':
                self.ids.append(value)
            elif key == 'aria-controls':
                self.targets.append(value)
            elif key in ('src', 'srcset', 'href'):
                if value.startswith('#'):
                    self.targets.append(value[1:])
                elif tag != 'a' or not value.startswith('https://'):
                    self.files.append(value)


class Readme(unittest.TestCase):
    def test_readme_links(self):
        path = ROOT / 'README.md'
        markup = Markup(path)
        text = path.read_text()
        headings = [h.lower().replace(' ', '-') for h in re.findall(r'^## (.+)$', text, re.M)]
        for target in markup.targets:
            self.assertIn(target, headings)
        for name in markup.files + re.findall(r'\]\(([^)]+)\)', text):
            if not name.startswith('https://'):
                self.assertTrue((path.parent / name.split('#')[0]).exists(), name)

    def test_public_site_links(self):
        text = (ROOT / 'README.md').read_text()
        for target in ('https://kiyi.dev/', 'https://kiyi.dev/docs', 'https://kiyi.dev/#demo'):
            self.assertIn(target, text)
        self.assertNotIn('github.com/4Noyis/kiyi-web', text)

    def test_homebrew_install(self):
        commands = ('brew tap 4noyis/tap\n'
                    'brew trust --cask 4noyis/tap/kiyi\n'
                    'brew install --cask 4noyis/tap/kiyi')
        for name in ('README.md', 'docs/homebrew.md'):
            text = (ROOT / name).read_text()
            self.assertIn('https://github.com/4Noyis/homebrew-tap/blob/main/Casks/kiyi.rb', text)
            self.assertIn(commands, text)
            self.assertNotIn('brew trust --tap', text)

    def test_release_documentation(self):
        info = plistlib.loads((ROOT / 'Info.plist').read_bytes())
        if 'KiyiChannel' in info or 'KiyiUpdateTrack' in info:
            self.skipTest('Only stable channel candidates use the release ZIP')
        version, build = info['CFBundleShortVersionString'], info['CFBundleVersion']
        for page in ('README.md', 'docs/install.md', 'PRIVACY.md'):
            self.assertIn(f'{version} (build {build})', (ROOT / page).read_text())
        guide = (ROOT / 'docs/install.md').read_text()
        self.assertIn(f'shasum -a 256 Kiyi-{version}-arm64.zip', guide)
        digest, = re.findall(r'`([0-9a-f]{64})`', guide)
        notes = (ROOT / f'docs/releases/{version}.md').read_text()
        self.assertIn(f'{version} (build {build})', notes)
        self.assertIn(f'shasum -a 256 Kiyi-{version}-arm64.zip', notes)
        self.assertIn(digest, notes)

        url = f'https://github.com/4Noyis/kiyi/releases/download/v{version}/Kiyi-{version}-arm64.zip'
        for text in (guide, notes, (ROOT / 'README.md').read_text()):
            self.assertIn(url, text)
            self.assertNotIn('beta.kiyi.dev', text)
        self.assertIn('Optional', guide.split('<details>')[1].split('</details>')[0])

    def test_public_release_comparison(self):
        check = runpy.run_path(str(ROOT / 'Tools' / 'verify-staged-release.py'))['check_public']
        with TemporaryDirectory() as directory:
            folder = Path(directory)
            names = ['Kiyi-1.5.4-arm64.zip', 'Kiyi-1.5.4-arm64.zip.sha256', 'appcast.xml']
            files = [folder / name for name in names]
            base = 'https://github.com/4Noyis/kiyi/releases/'
            expected = {base + 'download/v1.5.4/' + path.name: path.name.encode() for path in files}
            latest = base + 'latest/download/appcast.xml'
            expected[latest] = b'appcast.xml'
            for path in files:
                path.write_bytes(path.name.encode())
            for changed in [None, *expected]:
                seen = []

                def fetch(url, dest, size):
                    seen.append(url)
                    self.assertEqual(size, len(expected[url]))
                    dest.write_bytes(b'X' * size if url == changed else expected[url])

                if changed:
                    with self.assertRaisesRegex(SystemExit, 'Public file mismatch'):
                        check('1.5.4', *files, fetch=fetch)
                else:
                    check('1.5.4', *files, fetch=fetch)
                    self.assertCountEqual(seen, expected.keys())

    def test_offline_preview_keeps_the_archive_private(self):
        tool = runpy.run_path(str(ROOT / 'Tools' / 'link_preview.py'))
        build = tool['link_preview']
        info = plistlib.loads((ROOT / 'Info.plist').read_bytes())
        with TemporaryDirectory() as temporary:
            folder = Path(temporary)
            home = folder / tool['HOME']
            shared = '<a class="pill cta" href="#download">Download</a>'
            site = folder / 'Kiyi-Site.zip'
            with ZipFile(site, 'w') as preview:
                preview.writestr(tool['HOME'], shared)
                preview.writestr('Kiyi-Docs.html', 'Docs')
            original = site.read_bytes()
            build(folder)
            self.assertEqual(home.read_text(), shared)
            if info.get('KiyiChannel') != 'Preview':
                with self.assertRaises(ValueError):
                    build(folder, '0' * 64)
                return

            archive = folder / f"Kiyi-{info['CFBundleShortVersionString']}-Preview-{info['CFBundleVersion']}-arm64.zip"

            def sample(metadata):
                with ZipFile(archive, 'w') as package:
                    package.writestr('Kiyi.app/Contents/Info.plist', plistlib.dumps(metadata))
                return sha256(archive.read_bytes()).hexdigest()

            with self.assertRaises(FileNotFoundError):
                build(folder, '0' * 64)
            with self.assertRaisesRegex(ValueError, 'CFBundleIdentifier'):
                build(folder, sample(dict(info, CFBundleIdentifier='invalid.app')))
            digest = sample(info)
            with self.assertRaisesRegex(ValueError, 'checksum'):
                build(folder, '0' * 64)
            self.assertEqual(home.read_text(), shared)
            build(folder, digest)
            self.assertIn(f'href="{archive.name}" download="{archive.name}"', home.read_text())
            self.assertEqual(site.read_bytes(), original)
            build(folder)
            self.assertEqual(home.read_text(), shared)
            with ZipFile(site, 'a') as preview:
                preview.writestr('extra.dmg', 'invalid')
            with self.assertRaisesRegex(ValueError, 'Unexpected site'):
                build(folder)
            self.assertEqual(home.read_text(), shared)

    def test_network_diagram(self):
        render = runpy.run_path(str(ROOT / 'Tools' / 'generate-covers.py'))['network']
        readme = (ROOT / 'README.md').read_text()
        for theme in ('light', 'dark'):
            name = f'docs/images/network-{theme}.svg'
            self.assertIn(name, readme)
            svg = (ROOT / name).read_text()
            self.assertEqual(svg, render(theme == 'dark'), 'Regenerate the network diagrams')
            root = ET.fromstring(svg)
            self.assertTrue(root.findtext('{*}desc'))
            self.assertNotIn('href=', svg)

    def test_covers(self):
        render = runpy.run_path(str(ROOT / 'Tools' / 'generate-covers.py'))['cover']
        for theme in ('light', 'dark'):
            name = f'docs/images/kiyi-{theme}.svg'
            svg = (ROOT / name).read_text()
            self.assertEqual(svg, render(theme == 'dark'), 'Regenerate the README covers')
            root = ET.fromstring(svg)
            ids = [node.attrib['id'] for node in root.iter() if 'id' in node.attrib]
            self.assertEqual(len(ids), len(set(ids)))
            for node in root.iter():
                if 'href' in node.attrib:
                    self.assertIn(node.attrib['href'], ['#' + key for key in ids])


if __name__ == '__main__':
    unittest.main()
