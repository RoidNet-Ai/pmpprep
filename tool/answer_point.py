#!/usr/bin/env python3
"""Print the tap point of the row holding the bank's correct answer.

The walker used to tap the topmost answer row, which is option A, so whether a
question was answered correctly was a property of the bank rather than a choice:
the stats frame's accuracy was whatever A happens to score. This reads the
question on screen, finds it in the bank, and returns the row that carries the
correct choice's text.

Usage: answer_point.py UI_XML BANK_DIR
Prints "X Y" on success and exits 0. Exits 1 when the question is not in the
bank or the correct choice is not on screen, and says which on stderr, so the
caller can fall back loudly rather than silently.
"""
import glob
import html
import json
import os
import re
import sys

OPTION = re.compile(r'^([A-D])\n(.*)$', re.S)
# Arabic and Hebrew runs carry bidi control characters that the bank's plain
# strings do not, so a straight comparison fails on exactly the languages that
# need the most care.
BIDI = dict.fromkeys(map(ord, '\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069'), None)


def norm(text):
    return re.sub(r'\s+', ' ', text.translate(BIDI)).strip()


def nodes(path):
    text = open(path, encoding='utf-8', errors='replace').read()
    return re.findall(r'<node [^>]*>', text)


def desc_of(node):
    m = re.search(r'content-desc="([^"]*)"', node)
    return html.unescape(m.group(1)) if m else ''


def bounds_of(node):
    m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    return tuple(int(g) for g in m.groups()) if m else None


def main(ui_xml, bank_dir):
    stems, options = [], []
    for node in nodes(ui_xml):
        desc = desc_of(node)
        if not desc:
            continue
        m = OPTION.match(desc)
        if m and bounds_of(node):
            options.append((m.group(1), m.group(2).strip(), bounds_of(node)))
        elif len(desc) > 20 and not desc.startswith('Question '):
            stems.append(desc)
    if not stems:
        print('no question stem in the dump', file=sys.stderr)
        return 1
    stem = norm(max(stems, key=len))
    key = stem[:40]

    match = None
    for path in sorted(glob.glob(os.path.join(bank_dir, '*.json'))):
        if path.endswith('manifest.json'):
            continue
        try:
            data = json.load(open(path, encoding='utf-8'))
        except (ValueError, OSError):
            continue
        for q in data.get('questions', []):
            if norm(q.get('q', ''))[:40] == key:
                match = q
                break
        if match:
            break
    if match is None:
        print('question not in the bank: %r' % stem[:70], file=sys.stderr)
        return 1

    correct = norm(match['choices'][match['answer']])[:40]
    for letter, text, (x1, y1, x2, y2) in options:
        t = norm(text)[:40]
        if t == correct or t in correct or correct in t:
            print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2))
            return 0
    print('correct choice not on screen: %r among %s'
          % (correct, [norm(t)[:30] for _, t, _ in options]), file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2]))
