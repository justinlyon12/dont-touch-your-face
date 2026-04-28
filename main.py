from __future__ import annotations

from collections import deque
from datetime import datetime
import time
from typing import Optional

import cv2

from alerter import TouchAlerter
from config import CAMERA_INDEX, COOLDOWN_SECONDS, FACE_BOX_PADDING, SHOW_LANDMARKS
from controls import ACTION_QUIT, Button, ControlState, action_for_key, hit_test, layout_buttons
from detector import HAND_CONNECTIONS, DetectionResult, FaceTouchDetector

WINDOW_NAME = "Face Touch Detector"


def main() -> None:
    detector = FaceTouchDetector(face_box_padding=FACE_BOX_PADDING)
    alerter = TouchAlerter(cooldown_seconds=COOLDOWN_SECONDS)
    capture = cv2.VideoCapture(CAMERA_INDEX)

    if not capture.isOpened():
        detector.close()
        raise RuntimeError(
            f"Could not open camera index {CAMERA_INDEX}. On macOS, allow Terminal camera access in "
            "System Settings > Privacy & Security > Camera, then run the launcher again."
        )

    touch_count = 0
    last_touch_time: Optional[datetime] = None
    session_started = time.time()
    controls = ControlState()
    pending_actions: deque[str] = deque()
    buttons: list[Button] = []

    def on_mouse(event, x, y, _flags, _param) -> None:
        if event != cv2.EVENT_LBUTTONUP:
            return
        action = hit_test(buttons, x, y)
        if action is not None:
            pending_actions.append(action)

    cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL | cv2.WINDOW_GUI_NORMAL)
    cv2.setMouseCallback(WINDOW_NAME, on_mouse)

    try:
        while True:
            while pending_actions:
                controls.apply_action(pending_actions.popleft())

            reset_at = _consume_reset(controls, alerter)
            if reset_at is not None:
                touch_count = 0
                last_touch_time = None
                session_started = reset_at

            if controls.should_quit:
                break

            ok, frame = capture.read()
            if not ok:
                print("Could not read frame from webcam.")
                break

            if controls.paused:
                detection = DetectionResult(False, None, [], [], [])
            else:
                detection = detector.process_frame(frame)

            if detection.touch_detected and alerter.alert(audible=not controls.muted):
                touch_count += 1
                last_touch_time = datetime.now()
                print(f"Face touch detected at {last_touch_time.strftime('%Y-%m-%d %H:%M:%S')}")

            buttons = layout_buttons(frame.shape[1], frame.shape[0], controls)
            _draw_overlay(frame, detection, touch_count, last_touch_time, controls, buttons)
            cv2.imshow(WINDOW_NAME, frame)

            action = action_for_key(cv2.waitKey(1))
            if action is not None:
                controls.apply_action(action)

            reset_at = _consume_reset(controls, alerter)
            if reset_at is not None:
                touch_count = 0
                last_touch_time = None
                session_started = reset_at

            if controls.should_quit:
                break
    finally:
        elapsed_seconds = max(0.001, time.time() - session_started)
        elapsed_minutes = elapsed_seconds / 60
        average_per_minute = touch_count / elapsed_minutes

        capture.release()
        detector.close()
        cv2.destroyAllWindows()

        print("\nSession summary")
        print(f"Total touches detected: {touch_count}")
        print(f"Average touches per minute: {average_per_minute:.2f}")


def _consume_reset(controls: ControlState, alerter: TouchAlerter) -> Optional[float]:
    if not controls.consume_reset_request():
        return None
    alerter.reset()
    return time.time()


def _draw_overlay(
    frame,
    detection,
    touch_count: int,
    last_touch_time: Optional[datetime],
    controls: ControlState,
    buttons: list[Button],
) -> None:
    if detection.face_box is not None:
        x_min, y_min, x_max, y_max = detection.face_box
        color = (0, 0, 255) if detection.touch_detected else (0, 255, 0)
        cv2.rectangle(frame, (x_min, y_min), (x_max, y_max), color, 2)

    if SHOW_LANDMARKS:
        _draw_hand_landmarks(frame, detection.hand_landmarks)

    for point in detection.touched_points:
        cv2.circle(frame, point, 8, (0, 0, 255), -1)

    last_touch = last_touch_time.strftime("%H:%M:%S") if last_touch_time else "none"
    status = "Paused" if controls.paused else "Running"
    alert_status = "Muted" if controls.muted else "Sound on"
    _draw_text(frame, f"Touches: {touch_count}", (16, 32), scale=0.8)
    _draw_text(frame, f"Last touch: {last_touch}", (16, 64), scale=0.8)
    _draw_text(frame, f"{status} | {alert_status}", (16, 96), scale=0.7)

    if controls.paused:
        _draw_centered_text(frame, "PAUSED", scale=1.2, color=(0, 255, 255))

    _draw_buttons(frame, buttons)


def _draw_hand_landmarks(frame, hands: list[list[tuple[int, int]]]) -> None:
    for hand in hands:
        for start_index, end_index in HAND_CONNECTIONS:
            if start_index < len(hand) and end_index < len(hand):
                cv2.line(frame, hand[start_index], hand[end_index], (255, 200, 0), 2)

        for point in hand:
            cv2.circle(frame, point, 3, (255, 255, 0), -1)


def _draw_buttons(frame, buttons: list[Button]) -> None:
    for button in buttons:
        left, top, right, bottom = button.rect
        fill_color = (54, 66, 78)
        if button.active:
            fill_color = (64, 138, 78)
        elif button.action == ACTION_QUIT:
            fill_color = (60, 60, 170)

        cv2.rectangle(frame, (left, top), (right, bottom), fill_color, -1)
        cv2.rectangle(frame, (left, top), (right, bottom), (235, 235, 235), 1)

        text_size, baseline = cv2.getTextSize(button.label, cv2.FONT_HERSHEY_SIMPLEX, 0.62, 2)
        text_width, text_height = text_size
        text_x = left + ((right - left - text_width) // 2)
        text_y = top + ((bottom - top + text_height) // 2) - baseline
        _draw_text(frame, button.label, (text_x, text_y), scale=0.62, thickness=2)


def _draw_centered_text(frame, text: str, scale: float, color: tuple[int, int, int]) -> None:
    text_size, baseline = cv2.getTextSize(text, cv2.FONT_HERSHEY_SIMPLEX, scale, 3)
    text_width, text_height = text_size
    origin = (
        max(0, (frame.shape[1] - text_width) // 2),
        max(text_height + baseline, (frame.shape[0] + text_height) // 2),
    )
    _draw_text(frame, text, origin, scale=scale, color=color, thickness=3)


def _draw_text(
    frame,
    text: str,
    origin: tuple[int, int],
    scale: float = 0.7,
    color: tuple[int, int, int] = (255, 255, 255),
    thickness: int = 2,
) -> None:
    cv2.putText(frame, text, origin, cv2.FONT_HERSHEY_SIMPLEX, scale, (0, 0, 0), thickness + 2, cv2.LINE_AA)
    cv2.putText(frame, text, origin, cv2.FONT_HERSHEY_SIMPLEX, scale, color, thickness, cv2.LINE_AA)


if __name__ == "__main__":
    main()
