"""Render self-contained GitHub covers from local SVG artwork."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'docs' / 'images' / 'source'


def drawing(name):
    svg = (ASSETS / f'{name}.svg').read_text(encoding='utf-8')
    return svg.split('>', 1)[1].rsplit('</svg>', 1)[0]


def cover(dark):
    background, text, muted, accent, glass, edge = (
        ('#0a0b0e', '#f7f8fa', '#b6bdc7', '#35c9ba', '#0e2934', '#ffffff')
        if dark else
        ('#fafbfc', '#10151b', '#545d68', '#008679', '#f3ffff', '#152931')
    )
    wave = drawing('wave').replace('#21bfb4', accent)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="640" viewBox="0 0 1120 640"
    fill="{text}" font-family="-apple-system, BlinkMacSystemFont, Helvetica Neue, Arial, sans-serif">
<title>Kıyı — Open Discord as usual.</title>
<desc>A simulated Mac menu bar over a lighthouse at sunset. Kıyı is running with Auto selected.</desc>
<defs>
  <g id="brand">{wave}</g>
  <clipPath id="frame"><rect x="36" y="218" width="1048" height="388" rx="19"/></clipPath>
</defs>
<rect width="1120" height="640" rx="24" fill="{background}"/>
<svg width="1120" height="325" viewBox="0 0 1500 520" preserveAspectRatio="none"
    stroke="#66aca9" fill="none" opacity=".17">{drawing('contours')}</svg>
<use href="#brand" transform="translate(504 32) scale(.43)"/>
<text x="555" y="65" font-size="32" letter-spacing="-1" font-weight="650">Kıyı</text>
<g text-anchor="middle">
  <text x="560" y="139" font-size="64" font-weight="700" letter-spacing="-3">Open Discord as usual.</text>
  <text x="560" y="181" fill="{muted}" font-size="22">A local proxy for Discord in your Mac’s menu bar.</text>
</g>
<g clip-path="url(#frame)">
  <svg x="36" y="178" width="1048" height="459" viewBox="0 0 1440 630">{drawing('coast')}</svg>
  <rect x="36" y="218" width="1048" height="39" fill="#062231" opacity=".60"/>
  <g fill="white" font-size="16">
    <text x="58" y="243" font-weight="650">Finder</text>
    <text x="135" y="243" word-spacing="12">File Edit View Go Window Help</text>
    <rect x="735" y="220" width="46" height="35" rx="8" opacity=".22"/>
    <g transform="translate(744 223) scale(.28)">{wave.replace(accent, '#ffffff')}</g>
    <path d="M878 235q10-9 20 0m-17 4q7-7 14 0m-10 4q3-3 6 0" fill="none" stroke="white" stroke-width="2"/>
    <rect x="915" y="232" width="22" height="11" rx="3" stroke="white" fill="none"/>
    <rect x="917" y="234" width="15" height="7" rx="1"/>
    <text x="1061" y="243" text-anchor="end">Mon 9:41 AM</text>
  </g>
</g>
<g transform="translate(570 272)" font-size="16">
  <rect y="6" width="376" height="270" fill="#001124" opacity=".12" rx="27"/>
  <rect width="376" height="270" fill="{glass}" fill-opacity=".93" stroke="#ffffff" stroke-opacity=".42" rx="27"/>
  <use href="#brand" transform="translate(20 17) scale(.42)"/>
  <text x="74" y="48" font-size="25" font-weight="650">Kıyı</text>
  <circle cx="266" cy="40" r="5" fill="#31c974"/>
  <text x="280" y="46">Proxy on</text>
  <text x="22" y="106">Profile</text>
  <rect x="133" y="79" width="221" height="42" rx="21" fill="{edge}" fill-opacity=".09" stroke="{edge}" stroke-opacity=".15"/>
  <rect x="137" y="83" width="70" height="34" rx="17" fill="{edge}" fill-opacity=".18"/>
  <g text-anchor="middle">
    <text x="172" y="106">Auto</text><text x="244" y="106">Light</text><text x="314" y="106">Power</text>
    <rect x="22" y="139" width="332" height="48" rx="24" fill="#cf3638"/>
    <rect x="153" y="157" width="12" height="12" rx="2" fill="white"/>
    <text x="197" y="169" fill="white" font-size="18" font-weight="600">Stop</text>
  </g>
  <g fill="{edge}" fill-opacity=".08" stroke="{edge}" stroke-opacity=".19">
    <rect x="22" y="207" width="110" height="39" rx="20"/>
    <circle cx="284" cy="227" r="20"/><circle cx="334" cy="227" r="20"/>
  </g>
  <text x="39" y="232">Details</text>
  <g stroke="{text}" stroke-width="2" fill="none" stroke-linecap="round">
    <path d="M100 224l6 6 6-6M334 217v10m-5-7a9 9 0 1 0 10 0"/>
    <circle cx="284" cy="227" r="4"/><circle cx="284" cy="227" r="8"/>
    <path d="M284 217v2m0 16v2m-10-10h2m16 0h2m-17-7 1 1m12 12 1 1m-14 0 1-1m12-12 1-1"/>
  </g>
</g>
</svg>
'''


def network(dark):
    background, text, muted, accent = (
        ('#0a0b0e', '#f7f8fa', '#b6bdc7', '#35c9ba') if dark else
        ('#fafbfc', '#10151b', '#545d68', '#00776d')
    )
    wave = drawing('wave').replace('#21bfb4', accent)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="900" height="238" viewBox="0 0 900 238"
    font-family="-apple-system, BlinkMacSystemFont, Helvetica Neue, Arial, sans-serif"
    text-anchor="middle" fill="{text}" font-weight="600" font-size="25">
<title>How Discord connects with Kıyı</title>
<desc>Supported connections go through the local ByeDPI proxy. Voice uses a separate direct UDP path.</desc>
<rect width="900" height="238" rx="20" fill="{background}"/>
<g fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="3">
  <path d="M202 83H335m-10-8 10 8-10 8M566 83H699m-10-8 10 8-10 8" stroke="{accent}"/>
  <path d="M122 130v35q0 20 20 20h173m270 0h173q20 0 20-20v-35"
        stroke="{muted}" stroke-width="2.5" stroke-dasharray="6 8"/>
  <path d="M770 139l8-10 8 10" stroke="{muted}"/>
  <g stroke="{text}">
    <rect x="95" y="36" width="54" height="36" rx="6"/>
    <path d="M122 72v10m-11 0h22M106 48h31m-31 10h16"/>
    <rect x="755" y="36" width="46" height="19" rx="5"/>
    <rect x="755" y="62" width="46" height="19" rx="5"/>
    <path d="M764 45h2m6 0h2m-10 26h2m6 0h2"/>
  </g>
</g>
<g transform="translate(413 8) scale(.74)">{wave}</g>
<text x="122" y="114">Discord app</text>
<text x="450" y="93" font-size="31">Kıyı</text>
<text x="450" y="123" font-size="21" font-weight="450" fill="{muted}">Local ByeDPI proxy</text>
<text x="778" y="114">Discord servers</text>
<text x="450" y="193" font-weight="500" font-size="23" fill="{muted}">Voice · Direct UDP</text>
</svg>
'''


if __name__ == '__main__':
    out = ROOT / 'docs' / 'images'
    out.mkdir(exist_ok=True)
    for theme in ('dark', 'light'):
        (out / f'kiyi-{theme}.svg').write_text(cover(theme == 'dark'), encoding='utf-8')
        (out / f'network-{theme}.svg').write_text(network(theme == 'dark'), encoding='utf-8')
