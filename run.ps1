param(
    [switch]$SetupOnly
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = "Stop"

Set-Location -Path $PSScriptRoot

function Pause-BeforeExit {
    if (-not $env:NO_PAUSE) {
        Write-Host ""
        Read-Host "Press Enter to close this window" | Out-Null
    }
}

function Fail {
    param([string]$Message)

    Write-Host ""
    Write-Host "Error: $Message" -ForegroundColor Red
    Pause-BeforeExit
    exit 1
}

function Test-PythonCompatible {
    param([string]$Python)

    if (-not $Python -or -not (Test-Path -Path $Python)) {
        return $false
    }

    & $Python -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)" 2>$null
    return $LASTEXITCODE -eq 0
}

function Get-PythonFromCommand {
    param(
        [string]$Command,
        [string[]]$Arguments = @()
    )

    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        return $null
    }

    $result = & $Command @Arguments -c "import sys; print(sys.executable)" 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $result) {
        return $null
    }

    $python = [string]($result | Select-Object -Last 1)
    $python = $python.Trim()
    if (Test-PythonCompatible $python) {
        return $python
    }

    return $null
}

function Find-CompatiblePython {
    $explicitCandidates = @(
        $env:PYTHON_BIN,
        ".venv\Scripts\python.exe",
        "$env:LocalAppData\Programs\Python\Python313\python.exe",
        "$env:LocalAppData\Programs\Python\Python312\python.exe",
        "$env:LocalAppData\Programs\Python\Python311\python.exe",
        "$env:ProgramFiles\Python313\python.exe",
        "$env:ProgramFiles\Python312\python.exe",
        "$env:ProgramFiles\Python311\python.exe",
        "${env:ProgramFiles(x86)}\Python313\python.exe",
        "${env:ProgramFiles(x86)}\Python312\python.exe",
        "${env:ProgramFiles(x86)}\Python311\python.exe"
    )

    foreach ($candidate in $explicitCandidates) {
        if (Test-PythonCompatible $candidate) {
            return (Resolve-Path -Path $candidate).Path
        }
    }

    foreach ($version in @("3.13", "3.12", "3.11", "3.10", "3.9")) {
        $python = Get-PythonFromCommand "py" @("-$version")
        if ($python) {
            return $python
        }
    }

    foreach ($command in @("python", "python3")) {
        $python = Get-PythonFromCommand $command
        if ($python) {
            return $python
        }
    }

    return $null
}

function Install-Python {
    $version = if ($env:PYTHON_INSTALL_VERSION) { $env:PYTHON_INSTALL_VERSION } else { "3.12.10" }

    Write-Host "No compatible Python was found. Installing Python 3.12 for Windows..."

    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Python.Python.3.12 --exact --source winget --accept-package-agreements --accept-source-agreements --silent
        if ($LASTEXITCODE -eq 0) {
            return
        }
        Write-Host "winget could not install Python 3.12. Trying the python.org installer..."
    }

    $architecture = $env:PROCESSOR_ARCHITECTURE
    $installerArch = switch ($architecture) {
        "ARM64" { "arm64" }
        "AMD64" { "amd64" }
        "x86" { "" }
        default { "amd64" }
    }

    $installerName = if ($installerArch) {
        "python-$version-$installerArch.exe"
    } else {
        "python-$version.exe"
    }
    $installerPath = Join-Path $env:TEMP $installerName
    $installerUrl = "https://www.python.org/ftp/python/$version/$installerName"

    Write-Host "Downloading Python $version from python.org..."
    Invoke-WebRequest -Uri $installerUrl -OutFile $installerPath

    Write-Host "Installing Python $version for the current user..."
    $process = Start-Process -FilePath $installerPath -ArgumentList "/quiet InstallAllUsers=0 PrependPath=1 Include_launcher=1 Include_pip=1 Include_test=0" -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        throw "The Python installer exited with status $($process.ExitCode)."
    }
}

function Test-VenvCompatible {
    return Test-PythonCompatible ".venv\Scripts\python.exe"
}

function Download-File {
    param(
        [string]$Url,
        [string]$Output
    )

    $tempFile = "$Output.tmp"
    Write-Host "Downloading $(Split-Path -Leaf $Output)..."
    Invoke-WebRequest -Uri $Url -OutFile $tempFile
    Move-Item -Force -Path $tempFile -Destination $Output
}

try {
    if (-not $env:GLOG_minloglevel) {
        $env:GLOG_minloglevel = "2"
    }
    if (-not $env:TF_CPP_MIN_LOG_LEVEL) {
        $env:TF_CPP_MIN_LOG_LEVEL = "2"
    }
    if (-not $env:MPLCONFIGDIR) {
        $env:MPLCONFIGDIR = Join-Path $PWD ".cache\matplotlib"
    }

    New-Item -ItemType Directory -Force -Path $env:MPLCONFIGDIR | Out-Null

    $pythonBin = Find-CompatiblePython
    if (-not $pythonBin) {
        Install-Python
        $pythonBin = Find-CompatiblePython
    }
    if (-not $pythonBin) {
        Fail "A compatible Python still was not found after installation. Open a new terminal and run this again."
    }

    if (-not (Test-VenvCompatible)) {
        Write-Host "Creating local Python environment..."
        & $pythonBin -m venv --clear .venv
        if ($LASTEXITCODE -ne 0) {
            Fail "Could not create .venv. Reinstall Python and make sure the venv module is included."
        }
    }

    $venvPython = ".venv\Scripts\python.exe"
    $modelDir = "models"
    $logDir = "logs"
    $logFile = Join-Path $logDir "last-run.log"
    $handModel = Join-Path $modelDir "hand_landmarker.task"
    $faceModel = Join-Path $modelDir "face_landmarker.task"
    $handModelUrl = "https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task"
    $faceModelUrl = "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task"

    & $venvPython -c "import cv2; from mediapipe.tasks.python.vision.face_landmarker import FaceLandmarker; from mediapipe.tasks.python.vision.hand_landmarker import HandLandmarker" 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Installing required packages. This can take a few minutes the first time..."
        & $venvPython -m pip install --upgrade pip
        if ($LASTEXITCODE -ne 0) {
            Fail "Could not update pip."
        }

        & $venvPython -m pip install --upgrade -r requirements.txt
        if ($LASTEXITCODE -ne 0) {
            Fail "Could not install dependencies. Check the internet connection and run this again."
        }
    }

    New-Item -ItemType Directory -Force -Path $modelDir | Out-Null
    if (-not (Test-Path $handModel) -or (Get-Item $handModel).Length -eq 0) {
        Download-File $handModelUrl $handModel
    }
    if (-not (Test-Path $faceModel) -or (Get-Item $faceModel).Length -eq 0) {
        Download-File $faceModelUrl $faceModel
    }

    New-Item -ItemType Directory -Force -Path $logDir | Out-Null

    if ($SetupOnly) {
        Write-Host "Setup complete."
        Pause-BeforeExit
        exit 0
    }

    Write-Host ""
    Write-Host "Starting Face Touch Detector..."
    & $venvPython main.py 2> $logFile
    $status = $LASTEXITCODE

    if ($status -ne 0) {
        Write-Host ""
        Write-Host "Diagnostic log:"
        Get-Content $logFile
        Fail "The app exited with status $status."
    }

    Pause-BeforeExit
} catch {
    Fail $_.Exception.Message
}
