# The Microsoft Store screenshots of Slipcase Viewer, as recipes.
#
# `take-shots.ps1` beside this takes a set given the recipes for it, and
# `screenshot.ps1` under that is the driver; both are the same in every
# repository with a window to photograph. This file is the viewer's part:
# which build, which documents, and what happens in the window before each
# shutter. `shots-winstore` runs it once per listing language, and running it
# by hand on the Windows machine is the same command:
#
#     powershell -ExecutionPolicy Bypass -File packaging\windows\shots.ps1 -Lang de
#
# The documents are the ones the phone sets photograph, from
# app\integration_test\samples, in the language of the set. The coordinates are measured from the frame's
# top-left corner at the size declared here, off a reference frame of each
# language. Retake the reference when the window changes:
#
#     powershell -ExecutionPolicy Bypass -File packaging\windows\shots.ps1 -Reference -Lang en
#
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

[CmdletBinding()]
param(
    [switch] $Reference,
    [string] $OutDir,
    [ValidateSet('en', 'de')]
    [string] $Lang = 'en'
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\take-shots.ps1"

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

$WIDTH = 1366
$HEIGHT = 768

$EXE = Join-Path $root 'app\build\windows\x64\runner\Release\slipcase-viewer.exe'
$PROCESS = 'slipcase-viewer'
$SAMPLES = Join-Path $root 'app\integration_test\samples'

if (-not $OutDir) { $OutDir = Join-Path $root 'dist\screenshots' }

$HIDE_METADATA = '1344,57'      # the info button, top right
$SOURCE = '1256,157'           # the Source segment of the flyleaf panel

function Open([string] $name) { @('exe', $EXE, (Join-Path $SAMPLES $name)) }

$TEXT, $SHEET, $CONTAINER = if ($Lang -eq 'de') {
    'hafen-gutachten.odt', 'messwerte.ods', 'hafen-gutachten.slpc'
} else {
    'harbour-survey.odt', 'readings.ods', 'harbour-survey.slpc'
}

function Get-Shots {
    Shot '01-text' @() -Launch (Open $TEXT)
    Shot '02-sheet' @("click $HIDE_METADATA") -Launch (Open $SHEET)
    Shot '03-flyleaf' @() -Launch (Open $CONTAINER)
    Shot '04-source' @("click $SOURCE") -Launch (Open $CONTAINER)
}

try {
    Take-Shots -Launch (Open $CONTAINER) -Process $PROCESS `
        -Width $WIDTH -Height $HEIGHT -OutDir $OutDir -Lang $Lang -Reference:$Reference
} finally {
    Get-Process $PROCESS -ErrorAction SilentlyContinue | Stop-Process -Force
}
