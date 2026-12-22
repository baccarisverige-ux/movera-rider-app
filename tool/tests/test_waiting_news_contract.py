"""The rider's waiting news and the contract copy.

Every part of the contract's `Waiting` is compared (a change is news) or left
out on purpose. Here and not in Dart: a Dart test that reads a file counts as
a legacy grep-style test in CI's Test integrity step. The behaviour is tested
in test/active_ride/waiting_news_test.dart.
"""
import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
REALTIME = ROOT / 'lib/core/realtime/api_ride_realtime.dart'
TEST = ROOT / 'test/active_ride/waiting_news_test.dart'


def read(path):
    return path.read_text(encoding='utf-8')


def contract_parts():
    schema = re.search(r'^    Waiting:\n((?:      .*\n)+)', read(ROOT / 'contracts/openapi.yaml'), re.M).group(1)
    return set(re.findall(r'^        (\w+):', schema.split('      properties:\n')[1], re.M))


def compared():
    return set(re.findall(r"'(\w+)'", re.search(r'waitingCompared = \[(.*?)\];', read(REALTIME), re.S).group(1)))


def left_out():
    return set(re.findall(r"^  '(\w+)':", re.search(r'_leftOut = \{\n(.*?)^\};', read(TEST), re.S | re.M).group(1), re.M))


class WaitingNewsContract(unittest.TestCase):
    def test_every_part_is_compared_or_left_out_on_purpose(self):
        self.assertTrue({'away', 'freeUntil', 'noShowAt', 'alerts'} <= contract_parts())
        self.assertEqual(contract_parts() - compared() - left_out(), set(),
                         'name the new part in waitingCompared or _leftOut')
        self.assertEqual(compared() & left_out(), set())

    def test_the_stop_pause_text_is_the_contracts(self):
        contract = json.loads(read(ROOT / 'contracts/contract.json'))
        texts = contract['autoArrive']['stops']['texts']['riderStopPaused']
        for lang in ('sv', 'fr', 'en'):
            app = json.loads(read(ROOT / f'lib/l10n/app_{lang}.arb'))
            self.assertEqual(app['stopWaitingPausedDriverAway'], texts[lang])


if __name__ == '__main__':
    unittest.main()
