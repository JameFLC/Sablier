<p align="center">
  <img alt="Sablier Logo" src="./brand_assets/Sablier_Big.png" width="100px" />
  <h1 align="center">Sablier</h1>
</p>

**Sablier** is a lightweight countdown timer application. Its only purpose is to set timers quickly and efficiently.

Just launch the app, enter the timer you want to wait and press `enter` or `space` and you are good to go.

I hope this app will be as usefull for somebody as it is for me.

# Screenshots

![Sablier pretty screenshots](./brand_assets/Acrylic%20Light%20and%20Dark.webp)

**Sablier** is an immediate mode GUI application written in **Odin** and using DirectX 11. Though it doesn't use WinUI or the Windows App SDK under the hood, it tries to follow the Fluent 2 design language from Windows 11.

![Sablier different themes and backdrops](./brand_assets/Theme%20and%20backdrops.webp)

Above are the different appearances of the app, it supports dark and light themes as well as 4 different native window backdrops: Mica, Acrylic, Mica Alt and Opaque.

![Sablier workflow steps](./brand_assets/Workflow.webp)

When using **Sablier** you go from the edit mode to the countdown and finally the end of the countdown which shows an animated sandy gradient in the background of the app.

# Installing Sablier

**Sablier** is a single executable app with no built in installer. I recommend putting the `Sablier.exe` somewhere where you can find it again. Then create a shortcut to the app and move the shortcut to `C:\ProgramData\Microsoft\Windows\Start Menu\Programs\` to have it integrated in the windows search menu.

# Using Sablier

The following user manual is bundled with the app. After the first launch you can read it by going to `<user>\AppData\Roaming\SablierTimer\` (`%appdata%/SablierTimer`) or by pressing `H` which will open a directory containing `using_sablier.md` with the same information.

## App start

When you launch **Sablier**, you will see four elements in the window.

1. **The timer duration**
2. **The timer end time**
3. **The timer edit field**
4. **The start button**

**The timer duration** corresponds to the time you input in the **edit field**. It lets you know how long the timer was set for.

**The timer end time** corresponds to the expected time the timer will end. When the timer is paused, the **end time** goes up each second.

**The timer edit field** lets you input time. You can use it as a regular text box and input numbers using your keyboard. When you launch the app, the leftmost digit is already selected, so you can start typing right away. You can navigate to the right using the `right arrow` or `tab` and navigate to the left using the `left arrow` or `shift + tab`. You can increase or decrease the selected digit by using the `up arrow` and `down arrow`, respectively. You can clear the selected digit to zero by pressing `backspace`, which will then navigate to the previous digit.

**The start button** starts the countdown when pressed.

You can also start the countdown at any time by pressing `space` or by pressing `enter` in the **edit field**.

## Countdown started

When you start the timer, the interface switches to countdown mode. There are now six elements in the window.

1. **The timer duration**
2. **The timer end time**
3. **The timer countdown**
4. **The timer progress bar**
5. **The play/pause button**
6. **The reset button**

**The timer countdown** displays the time remaining before the end of the countdown. At the end of the countdown, it shows a negative duration, indicating how long ago the countdown finished.

**The timer progress bar** starts filled and progressively gets smaller as the time runs down.

**The play/pause button** toggles the countdown.

**The reset button** resets the timer to zero and puts the application back in edit mode.

## Countdown finished

At the end of the countdown, **Sablier** comes to the top of every other window, starts showing a sandy gradient, and plays a sand tune to get your attention.

You can then reset the timer by pressing the **reset button** or by pressing `R`.

## Navigation

**Sablier** supports both mouse and keyboard navigation. You can navigate forward using the `right arrow` or `tab` and navigate backward using the `left arrow` or `shift + tab`. The selection will loop around when getting to the last focusable element. When navigating with the keyboard, the selected element is highlighted. If the selected element is a button, pressing `enter` will press the button.

You can start the countdown at any time by pressing `space` or by pressing `enter` in the **edit field**. You can press `R` to reset the timer and go back to edit mode.

To access the **settings** file, **presets** file, and **help** document, you can press `H`. This will launch your file explorer in the directory where **Sablier** stores its data for later use: `<user>\AppData\Roaming\SablierTimer\` (`%appdata%/SablierTimer`).

## Settings

All settings are stored in `<user>\AppData\Roaming\SablierTimer\settings.ini`.

### Appearance

**Sablier** supports **theming**. You can choose between **System**, **Light**, and **Dark** themes. The **System theme** follows the Windows settings and updates itself if the **system theme** changes. It is the default.

To change the current **theme**, press `T`. It will cycle between the **themes** and show the theme symbol:

- **Light**: Sun
- **Dark**: Moon
- **System**: Half-filled circle

**Sablier** also supports **backdrops** to change the appearance of the window background. This is a native Windows 11 desktop feature that lets windows integrate with the OS design system. There are four supported **backdrops** in **Sablier**.

1. **Mica**: When focused, the window tints itself with the desktop wallpaper.
2. **Acrylic**: When focused, the window becomes translucent and shows a blurred version of the windows underneath it.
3. **Tabbed Mica**: Same as Mica, but with more tinting.
4. **Opaque**: Displays a light or dark gray background.

To change the current **backdrop**, press `B`. It will cycle through all available **backdrops**.

### Performance

To preserve resources, **Sablier** throttles its update rate to **30 FPS** when the window is not focused (by default). You can change the update rate to a higher or lower value depending on your system resources by going into `settings.ini` and editing `max_fps_when_unfocused` to your desired update rate.

### Audio

You can change the volume of the countdown's end tune by going to `settings.ini` and editing `volume`. It is set to 100% by default and can be set between 0 and 100.

## Presets

To avoid having to retype the same duration over and over, you can save up to eight different durations. To do this, you can type a timer duration and press `shift + [F1-F8]` (from `F1` to `F8`). When saving a preset time, a save icon will be displayed in the app.

Then you can press `F1` to `F8` to load the saved duration.

Note that saving and loading presets only works in edit mode, not while the countdown is running.

## Keyboard shortcuts

- `right arrow` / `tab`: navigate forward / right
- `left arrow` / `shift + tab`: navigate backward / left
- `up arrow`: increase selected digit
- `down arrow`: decrease selected digit
- `enter`: click / press / validate
- `space`: toggle countdown
- `R`: reset timer
- `H`: open help / settings directory
- `T`: cycle theme
- `B`: cycle backdrop
- `0-9`: input digit (regular or numpad)
- `F1-F8`: load preset duration
- `shift + F1-F8`: save preset duration

# Building from source

This project has been written in the [Odin](https://odin-lang.org/) programming language (compiler version `dev-2026-12`).
It is a Windows-only project and only tested on Windows 11.

All builds are using a single build script written in PowerShell `build.ps1`.
This build script is set up by default as a debug build so you'll have to uncomment `-o:speed` and comment `-debug` if you want to change from a debug build to the release build.

# Licence, open source and trademarks

The code from this project is licensed under MIT, any library used can have its own licence that takes precedence over the custom code in this project. For example the modified [Tracy Profiler bindings for Odin](https://github.com/oskarnp/odin-tracy) which is under BSD-3 licence.

This is a personal project that is mainly a learning exercise and a way for me to have an app that I like to use. **I don't expect contributions** nor do I want to handle a community open source project. Don't expect me to merge any pull request or handle issues quickly or at all if it does not go in the direction I want to take the project in (though if you find bugs or others I am open to getting feedback in GH issues).

On the branding side (logo, project name, etc) I just ask for a small distinction when **redistributing** or creating a derivative project **that is intended to be redistributed**:

- Forks and derivative projects should use their own names rather than presenting themselves as the original project.
- Please don't reuse the original project's logo, icon, or visual identity in a way that could make your version appear official.
- If your project is largely based on this one, a mention of the original project and a link to this repository would be greatly appreciated.
- Please make it clear that your version is a fork or modified derivative, rather than an official release.

More info in `BRANDING`

# Thanks

Jame FLC