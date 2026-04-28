from __future__ import annotations

from dataclasses import dataclass
import os
from pathlib import Path
import time
from typing import Iterable, Optional

os.environ.setdefault("GLOG_minloglevel", "2")
os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
os.environ.setdefault("MPLCONFIGDIR", str(Path(__file__).resolve().parent / ".cache" / "matplotlib"))

import cv2
import numpy as np
from mediapipe.tasks.python.core.base_options import BaseOptions
from mediapipe.tasks.python.vision.core.image import Image, ImageFormat
from mediapipe.tasks.python.vision.core.vision_task_running_mode import VisionTaskRunningMode
from mediapipe.tasks.python.vision.face_landmarker import FaceLandmarker, FaceLandmarkerOptions
from mediapipe.tasks.python.vision.hand_landmarker import (
    HandLandmarker,
    HandLandmarkerOptions,
    HandLandmarksConnections,
)

from config import FACE_LANDMARKER_MODEL, HAND_LANDMARKER_MODEL

FINGERTIP_INDICES = (4, 8, 12, 16, 20)
HAND_CONNECTIONS = tuple(
    (connection.start, connection.end) for connection in HandLandmarksConnections.HAND_CONNECTIONS
)


@dataclass(frozen=True)
class DetectionResult:
    touch_detected: bool
    face_box: Optional[tuple[int, int, int, int]]
    hand_landmarks: list[list[tuple[int, int]]]
    fingertip_positions: list[tuple[int, int]]
    touched_points: list[tuple[int, int]]


class FaceTouchDetector:
    def __init__(
        self,
        face_box_padding: int = 20,
        hand_model_path: str = HAND_LANDMARKER_MODEL,
        face_model_path: str = FACE_LANDMARKER_MODEL,
        min_detection_confidence: float = 0.5,
        min_tracking_confidence: float = 0.5,
    ) -> None:
        self.face_box_padding = face_box_padding
        self._last_timestamp_ms = 0
        self._hand_landmarker = HandLandmarker.create_from_options(
            HandLandmarkerOptions(
                base_options=BaseOptions(model_asset_path=_model_path(hand_model_path)),
                running_mode=VisionTaskRunningMode.VIDEO,
                num_hands=2,
                min_hand_detection_confidence=min_detection_confidence,
                min_hand_presence_confidence=min_detection_confidence,
                min_tracking_confidence=min_tracking_confidence,
            )
        )
        self._face_landmarker = FaceLandmarker.create_from_options(
            FaceLandmarkerOptions(
                base_options=BaseOptions(model_asset_path=_model_path(face_model_path)),
                running_mode=VisionTaskRunningMode.VIDEO,
                num_faces=1,
                min_face_detection_confidence=min_detection_confidence,
                min_face_presence_confidence=min_detection_confidence,
                min_tracking_confidence=min_tracking_confidence,
            )
        )

    def close(self) -> None:
        self._hand_landmarker.close()
        self._face_landmarker.close()

    def process_frame(self, frame_bgr) -> DetectionResult:
        height, width = frame_bgr.shape[:2]
        frame_rgb = cv2.cvtColor(frame_bgr, cv2.COLOR_BGR2RGB)
        image = Image(image_format=ImageFormat.SRGB, data=np.ascontiguousarray(frame_rgb))
        timestamp_ms = self._next_timestamp_ms()

        face_result = self._face_landmarker.detect_for_video(image, timestamp_ms)
        hand_result = self._hand_landmarker.detect_for_video(image, timestamp_ms)

        face_box = self._compute_face_box(face_result.face_landmarks, width, height)
        hand_landmarks = self._collect_hand_landmarks(hand_result.hand_landmarks, width, height)
        fingertip_positions = [
            hand[index]
            for hand in hand_landmarks
            for index in FINGERTIP_INDICES
            if index < len(hand)
        ]
        touched_points = (
            [point for point in fingertip_positions if _point_in_box(point, face_box)]
            if face_box is not None
            else []
        )

        return DetectionResult(
            touch_detected=bool(touched_points),
            face_box=face_box,
            hand_landmarks=hand_landmarks,
            fingertip_positions=fingertip_positions,
            touched_points=touched_points,
        )

    def _next_timestamp_ms(self) -> int:
        timestamp_ms = time.monotonic_ns() // 1_000_000
        if timestamp_ms <= self._last_timestamp_ms:
            timestamp_ms = self._last_timestamp_ms + 1
        self._last_timestamp_ms = timestamp_ms
        return timestamp_ms

    def _compute_face_box(self, faces: Iterable, width: int, height: int) -> Optional[tuple[int, int, int, int]]:
        faces = list(faces)
        if not faces:
            return None

        points = [_normalized_to_pixel(landmark, width, height) for landmark in faces[0]]
        xs = [point[0] for point in points]
        ys = [point[1] for point in points]
        padding = self.face_box_padding

        return (
            max(0, min(xs) - padding),
            max(0, min(ys) - padding),
            min(width - 1, max(xs) + padding),
            min(height - 1, max(ys) + padding),
        )

    @staticmethod
    def _collect_hand_landmarks(hands: Iterable, width: int, height: int) -> list[list[tuple[int, int]]]:
        return [
            [_normalized_to_pixel(landmark, width, height) for landmark in hand]
            for hand in hands
        ]


def _model_path(path: str) -> str:
    model_path = Path(path)
    if not model_path.is_absolute():
        model_path = Path(__file__).resolve().parent / model_path
    if not model_path.exists():
        raise FileNotFoundError(f"Missing MediaPipe model file: {model_path}. Run ./run.command to install it.")
    return str(model_path)


def _normalized_to_pixel(landmark, width: int, height: int) -> tuple[int, int]:
    x = int(landmark.x * width)
    y = int(landmark.y * height)
    return (
        max(0, min(width - 1, x)),
        max(0, min(height - 1, y)),
    )


def _point_in_box(point: tuple[int, int], box: Optional[tuple[int, int, int, int]]) -> bool:
    if box is None:
        return False

    x, y = point
    x_min, y_min, x_max, y_max = box
    return x_min <= x <= x_max and y_min <= y <= y_max
