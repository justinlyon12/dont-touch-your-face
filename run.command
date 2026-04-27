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

resolve_python() {
    local candidate="$1"
    if [[ "$candidate" == */* ]]; then
        if [[ -x "$candidate" ]]; then
            echo "$candidate"
            return 0
        fi
    elif command -v "$candidate" >/dev/null 2>&1; then
        command -v "$candidate"
        return 0
    fi

    return 1
}

python_is_compatible() {
    local python="$1"
    if [[ "$IS_MAC_INTEL" == "1" ]]; then
        "$python" -c 'import sys; raise SystemExit(0 if sys.version_info[:2] == (3, 12) else 1)' >/dev/null 2>&1
    else
        "$python" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1
    fi
}

find_python() {
    local candidates=()
    local candidate
    local resolved

    if [[ "$IS_MAC_INTEL" == "1" ]]; then
        candidates=(
            python3.12
            /usr/local/bin/python3.12
            /opt/homebrew/bin/python3.12
            /Library/Frameworks/Python.framework/Versions/3.12/bin/python3
            "$REQUESTED_PYTHON_BIN"
        )
    else
        candidates=(
            "$REQUESTED_PYTHON_BIN"
            python3
            /opt/homebrew/bin/python3
            /usr/local/bin/python3
            /Library/Frameworks/Python.framework/Versions/Current/bin/python3
            /Library/Frameworks/Python.framework/Versions/*/bin/python3
        )
    fi

    for candidate in "${candidates[@]}"; do
        if resolved="$(resolve_python "$candidate")" && python_is_compatible "$resolved"; then
            echo "$resolved"
            return 0
        fi
    done

    return 1
}

venv_is_compatible() {
    [[ -x ".venv/bin/python" ]] && python_is_compatible ".venv/bin/python"
}

REQUESTED_PYTHON_BIN="${PYTHON_BIN:-python3}"
IS_MAC_INTEL=0
if [[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "x86_64" ]]; then
    IS_MAC_INTEL=1
fi

export GLOG_minloglevel="${GLOG_minloglevel:-2}"
export TF_CPP_MIN_LOG_LEVEL="${TF_CPP_MIN_LOG_LEVEL:-2}"

if ! PYTHON_BIN="$(find_python)"; then
    if [[ "$IS_MAC_INTEL" == "1" ]]; then
        fail "This Intel Mac needs Python 3.12 for MediaPipe. Install Python 3.12 from https://www.python.org/downloads/macos/ and run this again."
    fi
    fail "Python 3.9 or newer is required. Install it from https://www.python.org/downloads/macos/ and run this again."
fi

if ! venv_is_compatible; then
    echo "Creating local Python environment..."
    "$PYTHON_BIN" -m venv --clear .venv || fail "Could not create .venv. Reinstall Python 3 and make sure the venv module is included."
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
        if [[ "$IS_MAC_INTEL" == "1" ]]; then
            fail "Could not install MediaPipe. This Intel Mac must use Python 3.12 from python.org."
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
