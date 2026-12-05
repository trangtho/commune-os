#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""Compare Tesseract segmentation modes on synthetic Vietnamese text; never read real documents."""
import argparse
import json
import platform
import subprocess
import tempfile
import time
import unicodedata
from pathlib import Path

TEXT = 'Họ và tên: Nguyễn Văn Mẫu\nNgày sinh: 01/01/2000\nĐịa chỉ: Xã Minh Họa\nMã hồ sơ: DEMO-001'


def normalize(s):
    return ' '.join(unicodedata.normalize('NFC', s).split())


def distance(a, b):
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(cur[-1] + 1, prev[j] + 1, prev[j-1] + (x != y)))
        prev = cur
    return prev[-1]


def metrics(expected, actual):
    a, b = normalize(expected), normalize(actual)
    return {'character_errors': distance(a, b), 'characters': len(a),
            'word_errors': distance(a.split(), b.split()), 'words': len(a.split())}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--font', default='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--psm', nargs='+', choices=['3', '6', '11'], default=['3', '6', '11'])
    args = parser.parse_args()
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    version = subprocess.check_output(['tesseract', '--version'], text=True).splitlines()[0]
    rows = []
    with tempfile.TemporaryDirectory() as directory:
        img = Image.new('RGB', (1300, 420), 'white')
        ImageDraw.Draw(img).multiline_text((45, 45), TEXT, font=ImageFont.truetype(args.font, 45), fill='black', spacing=15)
        variants = {'clean': img, 'blur': img.filter(ImageFilter.GaussianBlur(2)), 'rotated': img.rotate(4, expand=True, fillcolor='white'), 'small': img.resize((650,210))}
        for label, variant in variants.items():
            path = Path(directory) / f'{label}.png'
            variant.save(path)
            for mode in args.psm:
                start = time.perf_counter()
                r = subprocess.run(['tesseract', str(path), 'stdout', '-l', 'vie+eng', '--psm', mode], capture_output=True, text=True, timeout=30, check=True)
                rows.append({'sample': label, 'psm': mode, 'ms': round((time.perf_counter()-start)*1000, 1), **metrics(TEXT, r.stdout)})
    summaries = []
    for mode in args.psm:
        selected = [r for r in rows if r['psm'] == mode]
        summaries.append({'psm': mode, 'cer': sum(r['character_errors'] for r in selected)/sum(r['characters'] for r in selected),
                          'wer': sum(r['word_errors'] for r in selected)/sum(r['words'] for r in selected),
                          'mean_ms': round(sum(r['ms'] for r in selected)/len(selected),1)})
    args.out.write_text(json.dumps({'engine':version,'environment':platform.platform(),'dataset':'4 synthetic variants of one sample; not representative of real documents','summary':summaries,'runs':rows},ensure_ascii=False,indent=2)+'\n')


if __name__ == '__main__':
    main()
