import unittest

from controls import (
    ACTION_QUIT,
    ACTION_RESET,
    ACTION_TOGGLE_MUTE,
    ACTION_TOGGLE_PAUSE,
    ControlState,
    action_for_key,
    hit_test,
    layout_buttons,
)


class ControlStateTest(unittest.TestCase):
    def test_pause_mute_quit_transitions(self):
        state = ControlState()

        state.apply_action(ACTION_TOGGLE_PAUSE)
        state.apply_action(ACTION_TOGGLE_MUTE)
        state.apply_action(ACTION_QUIT)

        self.assertTrue(state.paused)
        self.assertTrue(state.muted)
        self.assertTrue(state.should_quit)

        state.apply_action(ACTION_TOGGLE_PAUSE)
        state.apply_action(ACTION_TOGGLE_MUTE)

        self.assertFalse(state.paused)
        self.assertFalse(state.muted)

    def test_reset_request_is_consumed_once(self):
        state = ControlState()

        self.assertFalse(state.consume_reset_request())
        state.apply_action(ACTION_RESET)

        self.assertTrue(state.consume_reset_request())
        self.assertFalse(state.consume_reset_request())


class ButtonLayoutTest(unittest.TestCase):
    def test_hit_test_finds_row_button_action(self):
        buttons = layout_buttons(640, 480, ControlState())
        reset_button = next(button for button in buttons if button.action == ACTION_RESET)
        left, top, right, bottom = reset_button.rect

        self.assertEqual(ACTION_RESET, hit_test(buttons, (left + right) // 2, (top + bottom) // 2))
        self.assertIsNone(hit_test(buttons, 1, 1))

    def test_labels_reflect_active_state(self):
        buttons = layout_buttons(640, 480, ControlState(paused=True, muted=True))
        labels = {button.action: button.label for button in buttons}
        active = {button.action: button.active for button in buttons}

        self.assertEqual("Resume", labels[ACTION_TOGGLE_PAUSE])
        self.assertEqual("Unmute", labels[ACTION_TOGGLE_MUTE])
        self.assertTrue(active[ACTION_TOGGLE_PAUSE])
        self.assertTrue(active[ACTION_TOGGLE_MUTE])

    def test_small_frames_use_vertical_layout(self):
        buttons = layout_buttons(320, 480, ControlState())

        self.assertEqual(4, len(buttons))
        self.assertLess(buttons[0].rect[1], buttons[-1].rect[1])
        self.assertTrue(all(button.rect[2] <= 320 for button in buttons))


class KeyboardActionTest(unittest.TestCase):
    def test_shortcuts_map_to_actions(self):
        self.assertEqual(ACTION_TOGGLE_PAUSE, action_for_key(ord(" ")))
        self.assertEqual(ACTION_TOGGLE_PAUSE, action_for_key(ord("p")))
        self.assertEqual(ACTION_RESET, action_for_key(ord("R")))
        self.assertEqual(ACTION_TOGGLE_MUTE, action_for_key(ord("m")))
        self.assertEqual(ACTION_QUIT, action_for_key(27))
        self.assertIsNone(action_for_key(ord("x")))


if __name__ == "__main__":
    unittest.main()
