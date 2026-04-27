#!/usr/bin/env bash

set -u

cd "$(dirname "$0")" || exit 1

pause_before_exit() {
    if [[ "$(uname -s)" == "Darwin" && -z "${NO_PAUSE:-}" ]]; then
        echo
        read -r -p "Press Return to close this window..." _
    fi
}

fail() {
    echo
    echo "Error: $*" >&2
    pause_before_exit
    exit 1
}

find_python() {
    if command -v "$PYTHON_BIN" >/dev/null 2>&1; then
        command -v "$PYTHON_BIN"
        return 0
    fi

    for candidate in \
        /opt/homebrew/bin/python3 \
        /usr/local/bin/python3 \
        /Library/Frameworks/Python.framework/Versions/Current/bin/python3 \
        /Library/Frameworks/Python.framework/Versions/*/bin/python3
    do
        if [[ -x "$candidate" ]]; then
            echo "$candidate"
            return 0
        fi
    done

    return 1
}

PYTHON_BIN="${PYTHON_BIN:-python3}"
export GLOG_minloglevel="${GLOG_minloglevel:-2}"
export TF_CPP_MIN_LOG_LEVEL="${TF_CPP_MIN_LOG_LEVEL:-2}"

if ! PYTHON_BIN="$(find_python)"; then
    fail "Python 3 is required. Install it from https://www.python.org/downloads/macos/ and run this again."
fi

if ! "$PYTHON_BIN" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
    fail "Python 3.9 or newer is required."
fi

if [[ ! -x ".venv/bin/python" ]]; then
    echo "Creating local Python environment..."
    "$PYTHON_BIN" -m venv .venv || fail "Could not create .venv. Reinstall Python 3 and make sure the venv module is included."
fi

VENV_PY=".venv/bin/python"
MODEL_DIR="models"
LOG_DIR="logs"
LOG_FILE="$LOG_DIR/last-run.log"
HAND_MODEL="$MODEL_DIR/hand_landmarker.task"
FACE_MODEL="$MODEL_DIR/face_landmarker.task"
HAND_MODEL_URL="https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task"
FACE_MODEL_URL="https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task"

download_model() {
    local url="$1"
    local output="$2"
    local temp_file="$output.tmp"

    echo "Downloading $(basename "$output")..."
    curl --fail --location --retry 3 --output "$temp_file" "$url" || return 1
    mv "$temp_file" "$output"
}

if ! "$VENV_PY" -c 'import cv2; from mediapipe.tasks.python.vision.face_landmarker import FaceLandmarker; from mediapipe.tasks.python.vision.hand_landmarker import HandLandmarker' >/dev/null 2>&1; then
    echo "Installing required packages. This can take a few minutes the first time..."
    "$VENV_PY" -m pip install --upgrade pip || fail "Could not update pip."

    if ! "$VENV_PY" -m pip install --upgrade -r requirements.txt; then
        if [[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "x86_64" ]]; then
            fail "Could not install MediaPipe. On Intel Macs, install Python 3.12 from python.org, delete the .venv folder, and run this again."
        fi
        fail "Could not install dependencies. Check the internet connection and run this again."
    fi
fi

mkdir -p "$MODEL_DIR" || fail "Could not create the models folder."
if [[ ! -s "$HAND_MODEL" ]]; then
    download_model "$HAND_MODEL_URL" "$HAND_MODEL" || fail "Could not download the MediaPipe hand model."
fi
if [[ ! -s "$FACE_MODEL" ]]; then
    download_model "$FACE_MODEL_URL" "$FACE_MODEL" || fail "Could not download the MediaPipe face model."
fi
mkdir -p "$LOG_DIR" || fail "Could not create the logs folder."

if [[ "${1:-}" == "--setup-only" ]]; then
    echo "Setup complete."
    pause_before_exit
    exit 0
fi

echo
echo "Starting Face Touch Detector..."
"$VENV_PY" main.py 2> "$LOG_FILE"
status=$?

if [[ $status -ne 0 ]]; then
    echo
    echo "Diagnostic log:"
    cat "$LOG_FILE"
    fail "The app exited with status $status."
fi

pause_before_exit
