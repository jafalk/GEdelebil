@echo off
rem Starter GE Delebil-testprogrammet (kun for denne gang, ændrer ikke Windows' indstillinger)
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0GE-Test.ps1"
