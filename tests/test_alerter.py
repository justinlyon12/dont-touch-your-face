import unittest

from alerter import TouchAlerter


class TouchAlerterTest(unittest.TestCase):
    def test_muted_alert_updates_cooldown_without_sound(self):
        alerter = TouchAlerter(cooldown_seconds=3)
        played = []
        alerter._play_sound = lambda: played.append(True)

        self.assertTrue(alerter.alert(now=100.0, audible=False))
        self.assertFalse(played)
        self.assertFalse(alerter.alert(now=101.0, audible=False))

    def test_reset_clears_cooldown(self):
        alerter = TouchAlerter(cooldown_seconds=3)
        played = []
        alerter._play_sound = lambda: played.append(True)

        self.assertTrue(alerter.alert(now=100.0))
        alerter.reset()
        self.assertTrue(alerter.alert(now=101.0))

        self.assertEqual(2, len(played))


if __name__ == "__main__":
    unittest.main()
