# Network Test Guide (Phase 4)

How to play Operation Frontline over a local network, on one PC or several. Everything below uses the exported build in `build/`. Use a **USB mouse**: with a touchpad, Windows ignores pointer movement while a key is held.

Combat is switched off in network sessions until Phase 6. The screen says "Combat arrives in Phase 6". Offline play ("Play Offline") still has everything from Phases 1 to 3.

## 1. The three ways to start

| Way | How | What it is |
|---|---|---|
| **Dedicated server** | Double-click `build/start_server.bat` | A headless server with no window or player. Close its console window to stop it. |
| **Host** | Start `OperationFrontline.exe`, press **Host** | A server and your own player in one window. Others join you. |
| **Join** | Start `OperationFrontline.exe`, type the IP and port, press **Join**. Or edit `SERVER_IP` in `build/start_client.bat` and double-click it | A client of a server or host. |

The default port is **7777** (UDP).

## 2. Find the server PC's IP address
1. On the PC that runs the server or host, open a Command Prompt (Start, type `cmd`).
2. Run `ipconfig`.
3. Under your Wi-Fi or Ethernet adapter, read **IPv4 Address**, for example `192.168.1.23`.
4. Clients on other PCs join that address. A client on the **same PC** joins `127.0.0.1`.

Both PCs must be on the same Wi-Fi or LAN. Internet play comes in Phase 5.

## 3. The Windows firewall prompt
The first time the server or host starts, Windows asks whether `OperationFrontline` may communicate on networks.
- Tick **Private networks** and press **Allow**.
- Your home Wi-Fi must be set to *Private* (Settings, Network, your network, Network profile type).

If you pressed Cancel by mistake: Control Panel → Windows Defender Firewall → Allow an app → find Operation Frontline → tick *Private*. A client on the same PC as the server (`127.0.0.1`) does not need the firewall.

## 4. Test on one PC (the usual setup here)
1. Double-click `build/start_server.bat`.
2. Double-click `build/start_client.bat` twice. You get two game windows, both joining `127.0.0.1`.
3. Click into one window and move (WASD, Shift run, Ctrl/C crouch, Space jump, right mouse aim). Switch to the other window: the first player moves smoothly there, with a name tag.
4. Press **F3** in a window for the network overlay: role, RTT, snapshots/s, bandwidth, corrections.

## 5. Simulate a bad network (debug)
The client and the server can each delay and drop their own outgoing packets:

```
build\start_server.bat --sim-latency=100 --sim-jitter=30 --sim-loss=5
build\start_client.bat --sim-latency=100
```

- `--sim-latency=MS`: added delay.
- `--sim-jitter=MS`: plus or minus random variation.
- `--sim-loss=PERCENT`: drop that share of movement and snapshot packets. Join, leave and other reliable messages are never dropped.

Running the options on both sides adds the delays up: 100 ms each way gives roughly 200 ms round trip. Your own movement should still feel immediate (prediction), and other players should still move smoothly, about 100 ms behind.

## 6. Bots (a test tool, not players)
Bots are real network clients that follow a scripted route. Use them to fill the server or to watch movement without a second person.
- Double-click `build/start_bots.bat`. It starts 3 bots against `127.0.0.1` for 300 seconds, and they stop early if the server closes.
- Edit the file to change `BOTS`, `ROUTE` (`mixed`, `square`, `runner`, `croucher`, `idle`), `SERVER_IP` and `SECONDS`.
- For a measured load test from the project folder (developers): `powershell -File tools/load_test.ps1 -Bots 10 [-Windowed]`.

## 7. What happens when something goes wrong
- **Wrong game version:** the client goes back to the menu with "Version mismatch: this game and the server are different builds."
- **Server full (20 players):** back to the menu with "Server full."
- **Server closed:** back to the menu with "The server closed the connection." If it stops responding instead (crash, cable pulled), the menu says "Server not responding." after about 5 seconds.
- **A client closes:** the others see that player disappear. The server keeps running.

## 8. One-PC limits (Celeron N4500, 2 cores)
- The server itself is light: about 7 ms of its 33 ms tick with 19 players.
- Each game window or bot is a full game process. Two windows and a few bots are fine. Around 15 or more bots on the same 2 cores saturate the CPU: the bots then send their movement late and get corrected more often, while the server stays fine.
- **Recommended:** the server and bots on one PC, and the human players on other devices.
- Keep the server started through `start_server.bat`. It runs at High priority because Windows 11 slows down windowless programs (measured: a 4 times slower tick and 100 to 300 ms pauses at normal priority).
