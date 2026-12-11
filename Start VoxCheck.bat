@echo off
rem Double-click to start the VoxCheck demo. Keep this window open; close it (or press Ctrl+C) to stop.
title VoxCheck
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\start_demo.ps1"
echo.
pause
