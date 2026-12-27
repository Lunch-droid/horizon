# Horizon

A Mac menu bar app with two reminders:

- **Eye breaks**: every 20 minutes the screen fades to a sunset for 20 seconds so you look at something 20 feet away.
- **Posture sound**: a sound every 20 minutes (or any interval you set), or at the minutes of the hour you pick.

## Run

Open **Horizon** from Applications or Spotlight. It lives in the menu bar; opening it again shows its window.

## Change and rebuild

    ./build.sh --install

Needs Xcode. `build/Horizon.app/Contents/MacOS/Horizon --fast` runs it with minutes as seconds and separate settings, for testing.

## Why these defaults

- **Eyes, 20 seconds every 20 minutes.** The usual 20-20-20 advice. Evidence is mixed: reminders eased symptoms in [29 computer users](https://doi.org/10.1016/j.clae.2022.101744), but 20-second breaks made no difference in a [40-minute lab task](https://doi.org/10.1097/opx.0000000000001971).
- **Posture, every 20 minutes.** Short breaks reduced discomfort most at [20-minute rather than 40-minute intervals](https://doi.org/10.1016/s0003-6870(00)00071-5). Moving matters more than holding one position: in a [6-month trial](https://doi.org/10.5271/sjweh.3949), active breaks or shifting in the seat cut new neck and back pain.
