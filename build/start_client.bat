@echo off
rem Operation Frontline - join a server. Edit SERVER_IP to the host PC's IPv4
rem address (on the host PC: run "ipconfig", see docs\NETWORK_TEST_GUIDE.md).
rem 127.0.0.1 joins a server on this same PC. Extra options pass through, e.g.
rem   start_client.bat --sim-latency=100
set SERVER_IP=127.0.0.1
set PORT=7777
set NAME=Player
cd /d "%~dp0"
start "" "%~dp0OperationFrontline.exe" -- --connect=%SERVER_IP%:%PORT% --name=%NAME% %*
