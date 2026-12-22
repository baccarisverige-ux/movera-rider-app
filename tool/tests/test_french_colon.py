"""L-SMALL-WORDS: French writes a no-break space before ":".

So the colon never starts a line of its own. Eight texts keep the plain space:
their own tests pin them letter by letter, six as the contract writes them.
Here and not in Dart: a Dart test that reads a file counts as a legacy
grep-style test in CI's Test integrity step (see test_waiting_news_contract.py).
"""
import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
ARB = ROOT / 'lib/l10n/app_fr.arb'
PLAIN = {
    'waitingPausedDriverAway',
    'stopWaitingPausedDriverAway',
    'termsBookedNoShow',
    'termsBookedCancelAfterArrived',
    'cancelledNoShowFee',
    'g7StopPrice',
    'phoneCountryCode',
    'tipCustomAmountLabel',
}


def plain_colons(texts):
    return {k for k, v in texts.items() if not k.startswith('@') and ' :' in str(v)}


class FrenchColonTest(unittest.TestCase):
    def test_no_french_text_has_a_plain_space_before_the_colon(self):
        texts = json.loads(ARB.read_text(encoding='utf-8'))
        self.assertEqual(plain_colons(texts), PLAIN)

    def test_the_check_sees_a_plain_space(self):
        self.assertEqual(plain_colons({'a': 'Prix : 5', 'b': 'Prix\u00a0: 5', '@a': 'x : y'}), {'a'})


if __name__ == '__main__':
    unittest.main()
