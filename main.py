from __future__ import annotations

from datetime import datetime
import time
from typing import Optional

import cv2

from alerter import TouchAlerter
from config import CAMERA_INDEX, COOLDOWN_SECONDS, FACE_BOX_PADDING, SHOW_LANDMARKS
from detector import HAND_CONNECTIONS, FaceTouchDetector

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

    try:
        while True:
            ok, frame = capture.read()
            if not ok:
                print("Could not read frame from webcam.")
                break

            detection = detector.process_frame(frame)
            if detection.touch_detected and alerter.alert():
                touch_count += 1
                last_touch_time = datetime.now()
                print(f"Face touch detected at {last_touch_time.strftime('%Y-%m-%d %H:%M:%S')}")

            _draw_overlay(frame, detection, touch_count, last_touch_time)
            cv2.imshow(WINDOW_NAME, frame)

            if cv2.waitKey(1) & 0xFF == ord("q"):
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


def _draw_overlay(frame, detection, touch_count: int, last_touch_time: Optional[datetime]) -> None:
    if detection.face_box is not None:
        x_min, y_min, x_max, y_max = detection.face_box
        color = (0, 0, 255) if detection.touch_detected else (0, 255, 0)
        cv2.rectangle(frame, (x_min, y_min), (x_max, y_max), color, 2)

    if SHOW_LANDMARKS:
        _draw_hand_landmarks(frame, detection.hand_landmarks)

    for point in detection.touched_points:
        cv2.circle(frame, point, 8, (0, 0, 255), -1)

    last_touch = last_touch_time.strftime("%H:%M:%S") if last_touch_time else "none"
    cv2.putText(frame, f"Touches: {touch_count}", (16, 32), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (255, 255, 255), 2)
    cv2.putText(frame, f"Last touch: {last_touch}", (16, 64), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (255, 255, 255), 2)
    cv2.putText(frame, "Press q to quit", (16, frame.shape[0] - 16), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)


def _draw_hand_landmarks(frame, hands: list[list[tuple[int, int]]]) -> None:
    for hand in hands:
        for start_index, end_index in HAND_CONNECTIONS:
            if start_index < len(hand) and end_index < len(hand):
                cv2.line(frame, hand[start_index], hand[end_index], (255, 200, 0), 2)

        for point in hand:
            cv2.circle(frame, point, 3, (255, 255, 0), -1)


if __name__ == "__main__":
    main()
