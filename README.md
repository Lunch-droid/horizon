# Horizon

A small, free Mac menu bar app that reminds you to rest your eyes, get up and walk, and fix your posture.

- **Eye breaks**: every 20 minutes the screen fades to a sunset for 20 seconds, so you look at something 20 feet (6 metres) away.
- **Walks**: every 30 minutes, five minutes on your feet. The screen turns to frosted glass until you say you are back.
- **Posture sound**: a sound every 20 minutes, or at the minutes of the hour you pick.
- **Screen health**: today's screen time and the share of breaks you took.

You can change every time and sound, turn off any reminder, and snooze or skip any break.

## The science behind it

- **Eyes, 20 seconds every 20 minutes.** The usual 20-20-20 advice. Evidence is mixed: reminders eased symptoms in [29 computer users](https://doi.org/10.1016/j.clae.2022.101744), but 20-second breaks made no difference in a [40-minute lab task](https://doi.org/10.1097/opx.0000000000001971).
- **Walks, 5 minutes every 30.** In a [real-world study](https://doi.org/10.1136/bjsports-2025-111221) 11,484 people started 5-minute walks every 30, 60 or 120 minutes for two weeks. Fatigue and mood improved in every group, most at 30 minutes; hourly was easier to keep up. It had no group without breaks. A [review of 53 studies](https://doi.org/10.1111/obr.70152) found that breaking up sitting lowers blood sugar and insulin after meals, with walking working best, and a [comparison of 13 trials](https://doi.org/10.1111/sms.14769) favoured breaks at least every 30 minutes for blood sugar. These trials measured short-term effects, so the long-term benefit is less certain.
- **Posture, every 20 minutes.** Short breaks reduced discomfort most at [20-minute rather than 40-minute intervals](https://doi.org/10.1016/s0003-6870(00)00071-5). Moving matters more than holding one position: in a [6-month trial](https://doi.org/10.5271/sjweh.3949), active breaks or shifting in the seat cut new neck and back pain.

These are reminders, not medical advice.

## Screenshots

![The eye break screen: a sun setting over the sea, with the words "Look into the distance"](docs/look-away.png)

<img src="docs/panel.png" alt="The Horizon panel with a countdown, screen health and the settings for walks" width="348">

## Install

Horizon needs a Mac with **macOS 15 (Sequoia) or later**. There is no Windows or Linux version.

### Download

1. Download **Horizon.zip** from the [latest release](https://github.com/Lunch-droid/horizon/releases/latest) and double-click it to unzip.
2. Drag **Horizon** into your **Applications** folder and open it.
3. The first time, macOS says it can't check the app, because it isn't signed with a paid Apple developer account. Click **Done**, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

You only do step 3 once. If you'd rather not, build it yourself.

### Build it yourself

This takes two commands in Terminal and doesn't need the full Xcode. If you have never installed Apple's command line tools, run `xcode-select --install` first.

```bash
git clone https://github.com/Lunch-droid/horizon.git
```

```bash
./horizon/build.sh --install
```

That puts Horizon in Applications and opens it.

## Use

Horizon lives in the menu bar as a small sunset with the minutes left. Click it to change anything. If your menu bar is too full to show it, open Horizon again and the same panel appears as a window.

- Turn on **Open at login** to start it with your Mac.
- With **Hold during calls** on, breaks wait and the posture sound stays silent while any app uses your microphone.
- Press **Esc** to skip a break. At least half a walk counts as taken.
- Step away and Horizon notices. After 2 minutes without the keyboard or mouse the timers pause, and after 5 they start afresh when you return. Calls, dictation and video don't count as being away.
- Locking your Mac or letting the screen sleep pauses the timers, and restarts the eye and posture timers after a minute.

## Privacy

Horizon never goes online and collects nothing. Your settings and today's screen health are stored only on your Mac. For calls, it checks whether the microphone is in use but never listens. To notice when you step away, it checks how long ago the keyboard or mouse was used, never what you typed, and whether an app is keeping the screen on.

## Uninstall

Quit Horizon and move it from Applications to the Trash. To remove its settings as well:

```bash
defaults delete local.horizon.breaks
```

## Develop

It's plain Swift with no dependencies. `./build.sh` builds the app into `build/`, and `./build.sh --release` makes a zip for Apple silicon and Intel. This runs it with minutes as seconds and separate settings, for testing:

```bash
build/Horizon.app/Contents/MacOS/Horizon --fast
```

## License

[MIT](LICENSE)
