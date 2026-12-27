<img src="Icon/AppIcon.png" width="128" alt="QHold app icon">

# QHold

Hold ⌘Q to quit an app. A short press does nothing, so you cannot quit by accident.

QHold is a free menu bar app for macOS 14 and later, for Macs with Apple silicon or Intel. It has been tested on macOS 15, 26 and 27, but not on macOS 14, and on Intel only with macOS 15.

## Install

1. Download [QHold.dmg](../../releases/latest/download/QHold.dmg) and open it. In its window, drag QHold to Applications.
2. Open QHold in your Applications folder. macOS refuses the first time, because QHold is not registered with Apple. Click **Done** (on macOS 14 **Cancel**), not **Move to Trash**. Then open System Settings › Privacy & Security, scroll down to Security, and click **Open Anyway** next to “QHold”. The button stays there for about an hour. The warning comes back: this time click **Open Anyway** (on macOS 14 **Open**), and enter an administrator's password. If macOS does not ask for it, do this step once in an administrator's account.
3. QHold explains why it needs a permission, shows the steps, and opens the right place in System Settings. On macOS 27.3 choose **Override System Protections**, not **Choose Apps**: with the second one, macOS sends QHold no key presses.

QHold starts by itself once the permission is on. Its icon, a key with a ⌘ on it, is in the menu bar.

To update, quit QHold from the menu bar (if you hid the icon, open QHold again first), because macOS does not replace an app that is running. Then install the new version in the same way, and choose **Replace** when macOS asks. If QHold asks for its permission again, follow the steps in its window. If a version needs anything else, its [notes](../../releases/latest) say so. If other people are logged in on the same Mac, they have to quit QHold too before you replace it.

To remove QHold, quit it in the same way and move it from Applications to the Trash.

## Use

Hold ⌘Q until the panel in the middle of the screen has run its course: with the Dial, that is when every mark around the icon is lit. While you hold, the app's windows fade behind frosted glass. Then QHold asks the app to quit, as its own Quit command does, so it can still offer to save. Let go of either key or switch apps before that, and the windows are clear again; nothing else happens.

| Menu bar item | What it does |
| --- | --- |
| Disable QHold / Enable QHold | While disabled, ⌘Q works as if QHold were not there. |
| Hold Duration | 0.5, 1, 1.5 or 2 seconds. |
| Panel Style | Eleven ways to show how far the hold is. It starts as Dial. Choose another, and it plays once without quitting anything. The styles need macOS 26 or later; before that, the panel is always a card with a ring. |
| Excluded Apps | ⌘Q quits the checked apps immediately. The list shows the apps that are running, so open an app first to add it. An app without a Dock icon is listed while it is in front. |
| Show in Menu Bar | Click it to hide the icon. QHold keeps working. To bring the icon back, open QHold again (twice if it was not running). |
| Launch at Login | Starts QHold when you log in. |
| Quit QHold | |

QHold does nothing in Finder, and it leaves ⌘Q alone in the ⌘Tab app switcher.

## Good to know

- **Quit QHold before you take its permission away.** On some versions of macOS, an app that filters keys and loses its permission while running blocks the keyboard and the mouse. QHold watches for this and lets go within 10 seconds, but quitting it first avoids the problem. If input ever stays blocked, run `pkill QHold` over SSH from another computer, or restart the Mac with its power button.
- **The mark in the menu bar.** macOS 27.3 shows which apps use this permission. QHold waits for ⌘Q all the time, so its mark stays on, also when you hide the icon. To make it less noticeable, click ⓘ next to QHold in the list where you gave the permission, and turn off Live Activity.
- **Password fields.** While one has the keyboard, macOS hides all key presses from apps like QHold, so ⌘Q quits immediately. Terminal's Secure Keyboard Entry has the same effect.
- **Keyboard layouts.** QHold goes by the position of the Q key on a US keyboard, so it works with a Thai layout. It does not work with layouts that put another letter there: on French AZERTY, holding ⌘A would quit the app, and ⌘Q would still quit at once.
- **Remote desktops and virtual machines.** QHold also holds back ⌘Q meant for the remote computer. Add such an app to Excluded Apps to send ⌘Q through.

QHold never stores, logs or sends key presses. The only things it saves are the settings in its menu. After a full hold it asks the app in front whether you may be typing, but never what, and may then choose Quit in its menu.

## Build it yourself

QHold is written in Swift without third-party code.

```sh
./build.sh
open /Applications/QHold.app
```

The script installs QHold on your Mac. It needs a Mac with Apple silicon, macOS 26.6 or later, and the macOS 27.3 SDK from Xcode or the Command Line Tools, and it tells you how to get the SDK if it is missing.

To make a disk image for others instead, run `./build.sh dmg`; you find it at `build/QHold.dmg`. If the script signed with a certificate, anybody can read the name or e-mail address in it.

`swift test` runs the tests. The rules for holding are in `Sources/QHoldCore`, apart from the event tap, and are tested without a keyboard or a clock.

### Keep the permission when QHold changes

macOS ties the permission to the signature of the app. Without a signing certificate the script signs *ad hoc*, and then every changed build counts as a new app that has to be given the permission again.

A free certificate of your own avoids that:

1. Open Keychain Access (search for it in Spotlight) and choose Keychain Access › Certificate Assistant › Create a Certificate.
2. Name it `QHold Signing`, choose **Self Signed Root** and **Code Signing**, and tick **Let me override defaults**.
3. Set a long validity period, such as 3650 days. On the next page, delete the e-mail address: macOS has filled in yours, and anybody can read it in an app signed with this certificate. Accept the rest. An expired certificate cannot sign, and a new one means giving the permission again.
4. Run `QHOLD_IDENTITY="QHold Signing" ./build.sh`. Without the name, the script prefers a certificate from Apple if you have one. When macOS asks whether `codesign` may use the key, choose **Always Allow**.

The script remembers the certificate in `.signing-identity` and uses it for every later build. The first build with it asks for the permission one last time.

If QHold is on the list in System Settings but gets no permission, quit it, run `tccutil reset All local.qhold`, and open it again.

## License

[MIT](LICENSE)
