@echo off
rem TEST TOOL - starts BOTS headless bot clients (real network clients that walk,
rem run, jump and crouch by script; they are not players). Each bot stops after
rem SECONDS, or when the server closes. Routes: mixed (endless), square, runner,
rem croucher, idle. They run at AboveNormal priority (see start_server.bat).
set SERVER_IP=127.0.0.1
set PORT=7777
set BOTS=3
set ROUTE=mixed
set SECONDS=300
cd /d "%~dp0"
for /l %%i in (1,1,%BOTS%) do (
	start "" /b /abovenormal "%~dp0OperationFrontline.exe" --headless -- --bot --connect=%SERVER_IP%:%PORT% --script=%ROUTE% --name=Bot%%i --seconds=%SECONDS%
	ping -n 2 127.0.0.1 >nul
)
echo Started %BOTS% bots (%ROUTE%) for %SECONDS% s against %SERVER_IP%:%PORT%.
