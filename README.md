# Golf Game

[繁體中文使用說明](README-zh.md) · [期末書面報告](REPORT.md)

## Run on Windows

After extracting the files, keep `golf.exe` beside the `sounds/` folder. Double-click `golf.exe` in File Explorer to start the game.

You can also open PowerShell in that folder and run the following command.

```powershell
.\golf.exe
```

The game resolves all five WAV paths from the working directory. If the background music is silent, the current MCI command can fail to open `sounds/bgm.wav` on Windows. The game and short sound effects can still run.

## Build from source

From the project directory, run `cmd /c make.bat` to build `golf.asm` into `golf.exe` using MASM 6.11, LINK 5.10 and the bundled Irvine32 files. The Windows GDI32 and WinMM DLLs are loaded at runtime.

`golf_test.py` is the Python/Pygame reference. With Pygame installed for the chosen Python interpreter, run `python golf_test.py`.

## About the Game

This is a single-hole golf game. Read the terrain and wind, adjust your aim and shot power, and try to land the ball in the hole on the right side of the screen. You have five shots per round. Sink the ball to win; the round ends if you run out of shots.

The wind and terrain change each time you start or restart a round. After each shot, gravity, ground bounces, and wind affect the ball's movement.

## Controls

| Key | Action |
| --- | --- |
| ↑ / ← | Increase the aiming angle while aiming |
| ↓ / → | Decrease the aiming angle while aiming |
| Hold Space | Charge your shot; the power meter cycles between low and high power |
| Release Space | Hit the ball using the current aim and power |
| R | Restart the round at any time |
| Space | Restart from the win or game-over screen |

The wind indicator at the upper left shows wind direction and strength. The yellow dots at the upper right show how many shots remain. Check the wind and terrain before choosing your angle and power.
