@echo off
rem Double-click to save the GankPlates log as GankPlates-log.txt on your Desktop.
rem /reload in game first so the latest log is written to disk.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Export-Log.ps1"
pause
