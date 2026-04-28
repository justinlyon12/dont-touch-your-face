# Don't Touch Your Face

A local webcam app that uses MediaPipe and OpenCV to detect when your fingertips enter a padded face bounding box. When a touch is detected, the app counts it and plays a local alert sound.

The app runs on your machine. It does not upload camera frames or write video/image data to disk.

## Features

- Real-time face and hand landmark detection with MediaPipe Tasks.
- Clickable in-window controls for pause, reset, mute, and quit.
- Keyboard shortcuts for the same controls.
- Local sound alerts with a cooldown to avoid repeated alerts from one continuous touch.
- Session summary with total touches and touches per minute.

## Quick Start

### macOS

```bash
./run.command
```

You can also double-click `run.command` in Finder. The launcher installs a compatible Python if needed, creates `.venv`, installs Python dependencies, downloads the MediaPipe model files into `models/`, and starts the webcam app.

On Intel Macs, the launcher uses Python 3.12 because current MediaPipe releases no longer publish newer Intel macOS wheels. On Apple Silicon Macs, it uses an installed Python 3.9 or newer, or installs Python 3.12.

### Windows

Double-click:

```text
run.bat
```

Or run from PowerShell:

```powershell
.\run.ps1
```

The Windows launcher installs Python 3.12 if needed, creates `.venv`, installs dependencies, downloads the MediaPipe models, and starts the webcam app.

### Linux

```bash
./run.command
```

The Linux launcher installs Python through the system package manager if needed, creates `.venv`, installs dependencies, downloads the MediaPipe models, and starts the webcam app.

The first run needs an internet connection for dependencies and model downloads. Later runs use the local virtual environment and downloaded models.

## Controls

Use the buttons at the bottom of the camera window, or use the matching keyboard shortcuts:

| Control | Shortcut | Behavior |
| --- | --- | --- |
| Pause / Resume | `Space` or `P` | Keeps the preview open while stopping detection, alerts, and count updates. |
| Reset | `R` | Clears the touch count, last-touch time, and alert cooldown. |
| Mute / Unmute | `M` | Keeps detection and counting active while suppressing alert sounds. |
| Quit | `Q` or `Esc` | Closes the app and prints the session summary. |

## Requirements

- Python 3.9 or newer on most systems.
- Python 3.12 on Intel macOS, because current MediaPipe releases no longer publish newer Intel macOS wheels.
- A webcam available to OpenCV.
- macOS, Windows, or Linux.

## Manual Setup

Use the launcher when possible. For manual setup on macOS or Linux:

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
mkdir -p models
curl -L -o models/hand_landmarker.task https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task
curl -L -o models/face_landmarker.task https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task
python main.py
```

On Debian or Ubuntu, install the virtual environment package first if it is missing:

```bash
sudo apt install python3-venv
```

Manual setup on Windows:

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install --upgrade pip
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
New-Item -ItemType Directory -Force models
Invoke-WebRequest -Uri https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task -OutFile models\hand_landmarker.task
Invoke-WebRequest -Uri https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task -OutFile models\face_landmarker.task
.\.venv\Scripts\python.exe main.py
```

## What the Launchers Install

- macOS Intel: Python 3.12 through Homebrew if available, otherwise the python.org installer.
- macOS Apple Silicon: an existing Python 3.9 or newer, or Python 3.12 through Homebrew/python.org if needed.
- Windows: Python 3.12 through `winget` if available, otherwise the python.org installer.
- Linux: Python, pip, venv support, and curl through `apt`, `dnf`, `yum`, `zypper`, or `pacman`.
- All platforms: packages from `requirements.txt` inside `.venv` and the MediaPipe model files in `models/`.

## Configuration

Edit `config.py`:

- `FACE_BOX_PADDING`: pixels added around the detected face box.
- `COOLDOWN_SECONDS`: minimum seconds between counted alerts.
- `CAMERA_INDEX`: webcam index, usually `0` for the built-in webcam.
- `SHOW_LANDMARKS`: toggles hand landmark drawing.
- `HAND_LANDMARKER_MODEL`: local MediaPipe hand model path.
- `FACE_LANDMARKER_MODEL`: local MediaPipe face model path.

## Troubleshooting

- `Could not open camera index 0`: allow camera access for Terminal or your shell app, then run the launcher again.
- `Missing MediaPipe model file`: run `./run.command`; it downloads the required model files.
- `pip` cannot install MediaPipe on Intel macOS: install Python 3.12 from python.org, then run `./run.command` again.
- Windows blocks PowerShell scripts: use `run.bat`; it starts `run.ps1` with a process-local execution policy bypass.
- Linux package install fails: install Python 3, pip, venv support, and curl with your distribution package manager, then run `./run.command` again.
- Wrong camera opens: change `CAMERA_INDEX` in `config.py` to `1`, `2`, or another available device index.
- No sound on Linux: install or configure `canberra-gtk-play` or `paplay`; otherwise the app falls back to the terminal bell.

## Privacy

Camera frames are processed locally in memory. The app does not save frames, record video, or send camera data to a server. `run.command` uses the network only for first-time dependency and MediaPipe model downloads.

## Development

Run the lightweight checks:

```bash
.venv/bin/python -m unittest discover
.venv/bin/python -m py_compile main.py detector.py alerter.py config.py controls.py
bash -n run.command
NO_PAUSE=1 ./run.command --setup-only
```

On Windows, the setup-only check is:

```powershell
$env:NO_PAUSE = "1"
.\run.ps1 -SetupOnly
```

Generated local files are ignored by Git, including `.venv/`, `.cache/`, `logs/`, and downloaded `models/*.task` files.

## License

MIT. See `LICENSE`.
