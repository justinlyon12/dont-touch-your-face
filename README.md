# Local Face Touch Detector

A local webcam app that uses MediaPipe Tasks face and hand landmarkers with OpenCV to alert when a fingertip enters the padded face bounding box.

## Setup

For the intended Mac user, use the one-command launcher:

```bash
./run.command
```

They can also double-click `run.command` in Finder. It creates `.venv`, installs dependencies and MediaPipe model files if needed, then starts the webcam app.

Intel Macs need Python 3.12 because current MediaPipe releases no longer publish Intel macOS wheels. If Python 3.12 is installed, `run.command` finds it automatically and rebuilds `.venv` with the right interpreter.

### macOS

Manual setup:

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
mkdir -p models
curl -L -o models/hand_landmarker.task https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task
curl -L -o models/face_landmarker.task https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task
```

The alert uses the built-in macOS `Basso.aiff` sound through `afplay`.

If `pip` cannot find a compatible `mediapipe` wheel on an Intel Mac, install Python 3.12 from python.org and run `run.command` again. The launcher will recreate `.venv` automatically.

### Debian/Ubuntu Test Machine

Debian and Ubuntu protect system Python from direct `pip install` usage. Use a virtual environment:

```bash
sudo apt install python3.13-venv
python3 -m venv --clear .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
```

Linux is supported for testing with `canberra-gtk-play`, `paplay`, or the terminal bell as the alert fallback.

## Run

```bash
./run.command
```

Press `q` in the OpenCV window to quit. The app prints a session summary with total touches and average touches per minute.

## Configuration

Edit `config.py`:

- `FACE_BOX_PADDING`: pixels added around the detected face box.
- `COOLDOWN_SECONDS`: minimum seconds between alerts.
- `CAMERA_INDEX`: webcam index, usually `0` for the built-in webcam.
- `SHOW_LANDMARKS`: toggles hand landmark drawing.
- `HAND_LANDMARKER_MODEL`: local MediaPipe hand model path.
- `FACE_LANDMARKER_MODEL`: local MediaPipe face model path.

## Privacy

No frame data is written to disk. `run.command` uses the network only for first-time dependency and model downloads. After setup, `main.py` only reads frames from the configured webcam, processes them locally with MediaPipe, and displays the annotated frame in an OpenCV window.

Built from the requested Codex implementation plan.
