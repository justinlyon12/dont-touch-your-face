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

command_exists() {
    command -v "$1" >/dev/null 2>&1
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
            /usr/local/opt/python@3.12/bin/python3.12
            /opt/homebrew/opt/python@3.12/bin/python3.12
            /usr/local/bin/python3.12
            /opt/homebrew/bin/python3.12
            /Library/Frameworks/Python.framework/Versions/3.12/bin/python3
            "$REQUESTED_PYTHON_BIN"
        )
    else
        candidates=(
            "$REQUESTED_PYTHON_BIN"
            python3.13
            python3.12
            python3.11
            python3.10
            python3.9
            python3
            /opt/homebrew/opt/python@3.12/bin/python3.12
            /usr/local/opt/python@3.12/bin/python3.12
            /opt/homebrew/bin/python3
            /usr/local/bin/python3
            /Library/Frameworks/Python.framework/Versions/Current/bin/python3
            /Library/Frameworks/Python.framework/Versions/3.13/bin/python3
            /Library/Frameworks/Python.framework/Versions/3.12/bin/python3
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

run_as_root() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        "$@"
    elif command_exists sudo; then
        sudo "$@"
    else
        return 1
    fi
}

install_python_macos() {
    echo "No compatible Python was found. Installing Python 3.12 for macOS..."

    if command_exists brew; then
        brew install python@3.12 && return 0
        echo "Homebrew could not install Python 3.12. Trying the python.org installer..."
    fi

    command_exists curl || return 1

    local installer_dir installer_path installer_url
    installer_dir="$(mktemp -d)"
    installer_path="$installer_dir/python-$PYTHON_INSTALL_VERSION-macos11.pkg"
    installer_url="https://www.python.org/ftp/python/$PYTHON_INSTALL_VERSION/python-$PYTHON_INSTALL_VERSION-macos11.pkg"

    echo "Downloading Python $PYTHON_INSTALL_VERSION from python.org..."
    curl --fail --location --retry 3 --output "$installer_path" "$installer_url" || return 1

    echo "Installing Python $PYTHON_INSTALL_VERSION. macOS may ask for your password..."
    run_as_root installer -pkg "$installer_path" -target /
}

install_python_linux() {
    echo "No compatible Python was found. Installing Python with the system package manager..."

    if command_exists apt-get; then
        run_as_root apt-get update || return 1
        run_as_root apt-get install -y python3 python3-venv python3-pip curl || return 1
    elif command_exists dnf; then
        run_as_root dnf install -y python3 python3-pip curl || return 1
    elif command_exists yum; then
        run_as_root yum install -y python3 python3-pip curl || return 1
    elif command_exists zypper; then
        run_as_root zypper install -y python3 python3-pip curl || return 1
    elif command_exists pacman; then
        run_as_root pacman -Sy --needed --noconfirm python python-pip curl || return 1
    else
        return 1
    fi
}

install_python() {
    case "$(uname -s)" in
        Darwin)
            install_python_macos
            ;;
        Linux)
            install_python_linux
            ;;
        *)
            return 1
            ;;
    esac
}

REQUESTED_PYTHON_BIN="${PYTHON_BIN:-python3}"
PYTHON_INSTALL_VERSION="${PYTHON_INSTALL_VERSION:-3.12.10}"
IS_MAC_INTEL=0
if [[ "$(uname -s)" == "Darwin" && "$(uname -m)" == "x86_64" ]]; then
    IS_MAC_INTEL=1
fi

export GLOG_minloglevel="${GLOG_minloglevel:-2}"
export TF_CPP_MIN_LOG_LEVEL="${TF_CPP_MIN_LOG_LEVEL:-2}"
export MPLCONFIGDIR="${MPLCONFIGDIR:-$PWD/.cache/matplotlib}"

mkdir -p "$MPLCONFIGDIR" || fail "Could not create the local Matplotlib cache folder."

if ! PYTHON_BIN="$(find_python)"; then
    install_python || fail "Could not install a compatible Python automatically. Install Python 3.12 on Intel macOS, or Python 3.9 or newer on other supported systems, then run this again."
fi

if ! PYTHON_BIN="$(find_python)"; then
    fail "A compatible Python still was not found after installation. Open a new terminal and run this again."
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
    if command_exists curl; then
        curl --fail --location --retry 3 --output "$temp_file" "$url" || return 1
    else
        "$VENV_PY" - "$url" "$temp_file" <<'PY' || return 1
import sys
import urllib.request

url = sys.argv[1]
output = sys.argv[2]
urllib.request.urlretrieve(url, output)
PY
    fi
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
