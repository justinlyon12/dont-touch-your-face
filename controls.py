from __future__ import annotations

from dataclasses import dataclass
from typing import Optional

ACTION_TOGGLE_PAUSE = "toggle_pause"
ACTION_RESET = "reset"
ACTION_TOGGLE_MUTE = "toggle_mute"
ACTION_QUIT = "quit"

BUTTON_HEIGHT = 38
BUTTON_WIDTH = 132
BUTTON_GAP = 8
BUTTON_MARGIN = 12


@dataclass
class ControlState:
    paused: bool = False
    muted: bool = False
    should_quit: bool = False
    _reset_requested: bool = False

    def apply_action(self, action: str) -> None:
        if action == ACTION_TOGGLE_PAUSE:
            self.paused = not self.paused
        elif action == ACTION_RESET:
            self._reset_requested = True
        elif action == ACTION_TOGGLE_MUTE:
            self.muted = not self.muted
        elif action == ACTION_QUIT:
            self.should_quit = True

    def consume_reset_request(self) -> bool:
        if not self._reset_requested:
            return False
        self._reset_requested = False
        return True


@dataclass(frozen=True)
class Button:
    action: str
    label: str
    shortcut: str
    rect: tuple[int, int, int, int]
    active: bool = False

    def contains(self, x: int, y: int) -> bool:
        left, top, right, bottom = self.rect
        return left <= x <= right and top <= y <= bottom


def layout_buttons(frame_width: int, frame_height: int, state: ControlState) -> list[Button]:
    labels = (
        (ACTION_TOGGLE_PAUSE, "Resume" if state.paused else "Pause", "Space", state.paused),
        (ACTION_RESET, "Reset", "R", False),
        (ACTION_TOGGLE_MUTE, "Unmute" if state.muted else "Mute", "M", state.muted),
        (ACTION_QUIT, "Quit", "Q", False),
    )

    row_width = len(labels) * BUTTON_WIDTH + (len(labels) - 1) * BUTTON_GAP
    if row_width + (2 * BUTTON_MARGIN) <= frame_width:
        left = frame_width - BUTTON_MARGIN - row_width
        top = frame_height - BUTTON_MARGIN - BUTTON_HEIGHT
        return [
            Button(
                action=action,
                label=label,
                shortcut=shortcut,
                rect=(
                    left + index * (BUTTON_WIDTH + BUTTON_GAP),
                    top,
                    left + index * (BUTTON_WIDTH + BUTTON_GAP) + BUTTON_WIDTH,
                    top + BUTTON_HEIGHT,
                ),
                active=active,
            )
            for index, (action, label, shortcut, active) in enumerate(labels)
        ]

    left = max(BUTTON_MARGIN, frame_width - BUTTON_MARGIN - BUTTON_WIDTH)
    bottom = frame_height - BUTTON_MARGIN
    return [
        Button(
            action=action,
            label=label,
            shortcut=shortcut,
            rect=(
                left,
                bottom - ((len(labels) - index) * BUTTON_HEIGHT) - ((len(labels) - index - 1) * BUTTON_GAP),
                left + BUTTON_WIDTH,
                bottom - ((len(labels) - index - 1) * (BUTTON_HEIGHT + BUTTON_GAP)),
            ),
            active=active,
        )
        for index, (action, label, shortcut, active) in enumerate(labels)
    ]


def hit_test(buttons: list[Button], x: int, y: int) -> Optional[str]:
    for button in buttons:
        if button.contains(x, y):
            return button.action
    return None


def action_for_key(key_code: int) -> Optional[str]:
    key = key_code & 0xFF
    if key in (ord("p"), ord(" "), ord("P")):
        return ACTION_TOGGLE_PAUSE
    if key in (ord("r"), ord("R")):
        return ACTION_RESET
    if key in (ord("m"), ord("M")):
        return ACTION_TOGGLE_MUTE
    if key in (ord("q"), ord("Q"), 27):
        return ACTION_QUIT
    return None
