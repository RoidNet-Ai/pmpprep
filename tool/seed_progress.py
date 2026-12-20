#!/usr/bin/env python3
"""The progress_v1 document a returning user would have.

The emulator walk seeds this so a store frame is not drawn from a first-run
state. Question ids are read from the app's own bank: the app maps question id
to category, so an invented id would count as answered while belonging to no
category, and the weakest-area card would come out empty.

Usage: tool/seed_progress.py <locale> <theme>
"""
import datetime
import glob
import json
import sys

locale = sys.argv[1] if len(sys.argv) > 1 else 'en'
theme = sys.argv[2] if len(sys.argv) > 2 else 'light'

# How many questions answered per section, and how often one is missed. The
# numbers are a person three weeks into studying, not a demo: they put the
# board at roughly 6% of the bank, readiness in the sixties, and leave People
# the weakest section so that card has something to say.
# A free user can reach 400 questions, so 370 answered is the most a frame of
# the free experience can honestly show - 700 was a state nobody on the free
# tier can be in, and it also drove the To-do column to zero while the card
# beside it still said 400 free questions open.
PER_CATEGORY = {'people': 105, 'process': 130, 'business': 73, 'agile': 62}
WRONG_EVERY = {'people': 4, 'process': 6, 'business': 5, 'agile': 5}

attempts, correct, bookmarks = {}, {}, []
for path in sorted(glob.glob('assets/questions/*.json')):
    with open(path, encoding='utf-8') as fh:
        doc = json.load(fh)
    cat = doc.get('category')
    if cat not in PER_CATEGORY:
        continue
    ids = [q['id'] for q in doc['questions']][:PER_CATEGORY[cat]]
    for i, qid in enumerate(ids):
        attempts[qid] = 1
        if i % WRONG_EVERY[cat] != 0:
            correct[qid] = 1
    bookmarks.extend(ids[:2])

# The daily history has to add up to the number of answers: a person who has
# answered 117 questions cannot have 200 answers in their last two weeks. The
# shape below is spread over fourteen days with two rest days, and the last
# entry takes the remainder so the total is exact.
today = datetime.date.today()
total = len(attempts)
shape = [0.09, 0.16, 0.0, 0.12, 0.15, 0.07, 0.11, 0.14, 0.10, 0.13, 0.0, 0.11,
         0.12, 0.10]
daily = {}
left = total
for i, frac in enumerate(shape[:-1]):
    n = int(round(total * frac))
    n = min(n, left)
    if n:
        daily[(today - datetime.timedelta(days=i)).isoformat()] = n
    left -= n
daily[(today - datetime.timedelta(days=len(shape) - 1)).isoformat()] = left

print(json.dumps({
    'attempts': attempts,
    'correct': correct,
    'missedStreak': {},
    'bookmarks': bookmarks,
    'exams': [{
        'categoryId': 'all',
        'correct': 131,
        'total': 180,
        'passed': True,
        'secondsUsed': 9180,
        'dateIso': (today - datetime.timedelta(days=6)).isoformat(),
    }],
    'daily': daily,
    'themeCode': theme,
    'dailyGoal': 20,
    'onboarded': True,
    'disclaimerAccepted': True,
    'welcomeShown': True,
    'firstPaywallShown': True,
    'localeCode': locale,
    'targetClass': 'A',
    'lastCategory': 'process',
    'testWindow': 'month',
}, ensure_ascii=False))
