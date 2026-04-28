import os
import shlex
import shutil
import sys
import time
from typing import Optional

LINUX_SOUND_PATHS = (
    "/usr/share/sounds/Yaru/stereo/dialog-warning.oga",
    "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
    "/usr/share/sounds/freedesktop/stereo/dialog-warning.oga",
    "/usr/share/sounds/alsa/Noise.wav",
)


class TouchAlerter:
    def __init__(
        self,
        cooldown_seconds: float = 3.0,
        sound_path: str = "/System/Library/Sounds/Basso.aiff",
        send_notification: bool = False,
    ) -> None:
        self.cooldown_seconds = cooldown_seconds
        self.sound_path = sound_path
        self.send_notification = send_notification
        self.last_alert_time: Optional[float] = None

    def alert(self, now: Optional[float] = None, audible: bool = True) -> bool:
        now = time.time() if now is None else now
        if self.last_alert_time is not None and now - self.last_alert_time < self.cooldown_seconds:
            return False

        self.last_alert_time = now
        if audible:
            self._play_sound()
            if self.send_notification:
                self._send_notification()
        return True

    def reset(self) -> None:
        self.last_alert_time = None

    def _play_sound(self) -> None:
        if sys.platform == "darwin" and os.path.exists(self.sound_path):
            os.system(f"afplay {shlex.quote(self.sound_path)} >/dev/null 2>&1 &")
        elif sys.platform.startswith("linux"):
            sound_path = _first_existing_path(LINUX_SOUND_PATHS)
            if sound_path and shutil.which("canberra-gtk-play"):
                os.system(f"canberra-gtk-play -f {shlex.quote(sound_path)} >/dev/null 2>&1 &")
            elif sound_path and shutil.which("paplay"):
                os.system(f"paplay {shlex.quote(sound_path)} >/dev/null 2>&1 &")
            else:
                print("\a", end="", flush=True)
        else:
            print("\a", end="", flush=True)

    @staticmethod
    def _send_notification() -> None:
        if sys.platform == "darwin":
            os.system(
                'osascript -e \'display notification "Face touch detected" with title "Face Touch Detector"\' '
                ">/dev/null 2>&1 &"
            )
        elif sys.platform.startswith("linux") and shutil.which("notify-send"):
            os.system('notify-send "Face Touch Detector" "Face touch detected" >/dev/null 2>&1 &')


def _first_existing_path(paths: tuple[str, ...]) -> Optional[str]:
    for path in paths:
        if os.path.exists(path):
            return path
    return None
