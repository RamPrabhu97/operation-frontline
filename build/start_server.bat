@echo off
rem Operation Frontline - dedicated server (headless, no window).
rem Clients join this PC's IP on PORT. See docs\NETWORK_TEST_GUIDE.md.
rem It runs at High priority: Windows 11 throttles windowless programs at normal
rem priority (measured: a 4x slower server tick and 100-300 ms stalls).
rem Extra options pass through, e.g. the debug network simulator:
rem   start_server.bat --sim-latency=100 --sim-jitter=30 --sim-loss=5
set PORT=7777
cd /d "%~dp0"
echo Starting the dedicated server on port %PORT%. Close this window to stop it.
start "" /b /wait /high "%~dp0OperationFrontline.exe" --headless -- --server --port=%PORT% %*
