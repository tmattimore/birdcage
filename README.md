# Birdcage

A macOS menu bar app that cages Twitter / `x.com` with one click and forces you through an unskippable, humiliating 5-stage Walk of Shame to unblock it.

## Origin

Built from this prompt with [Amp](https://ampcode.com) using Gemini 4 Neon:

> dude, I need a fucking tool that stops me from opening twitter/x.com when I have it activated. I need a button in the menu bar that lets me block it. and then when I unblock it, it needs to make fun of me and it needs to be a fucking unskippable hassle. Like, I dont' want to block it for all eternity, but I need to stop cmd-tabbing to it. I need to focus on what my goals are for the day and get to those and not cmd-tab to twitter everytime I wait for an agent.

## What it does

- **1-click blocking from the menu bar:** Blocks `x.com`, `twitter.com`, and their web/media subdomains (`www`, `mobile`, `pro`, `tweetdeck`, `syndication`, `abs.twimg.com`, `pbs.twimg.com`) in `/etc/hosts` (IPv4 + IPv6) and flushes the macOS DNS cache. Leaves `api.x.com` and `api.twitter.com` unblocked so CLI/API clients (`x-cli`, crons, etc.) keep working while web browsing is caged.
- **Active browser tab watchdog:** Watches running browsers (Chrome, Brave, Arc, Safari) and immediately redirects any open or newly opened X/Twitter tab to a local focus page (`http://127.0.0.1:48912/blocked`) displaying your goals for the day (with working checkboxes) and a roast.
- **No sneaky exit:** While caged, `Quit` and `⌘Q` are disabled. Even if you force-kill the app, `/etc/hosts` stays blocked and Birdcage resumes in caged mode on relaunch.
- **Optional 1-click root helper:** Installs a tiny hardcoded root script at `/usr/local/libexec/birdcage-hosts` with a narrow `/etc/sudoers.d/birdcage` rule (`block`, `unblock`, `status` only) so locking never asks for your password again.
- **Daily goals & scoreboard:** Track today's goals right in the menu bar popover. They stare back at you on the blocked browser page and inside the unblock gauntlet.

<p align="center">
  <img src="screenshots/popover-open.png" alt="Birdcage menu bar popover unlocked" width="320" />
  <img src="screenshots/popover-caged.png" alt="Birdcage menu bar popover caged" width="320" />
</p>

![Blocked browser tab focus page](screenshots/blocked-page.png)

## The 5-Stage Walk of Shame

Every step has a big, inviting green **Never Mind — Back To Work** escape hatch. To actually unblock X, you have to survive all five stages:

### Step 1: Confront Your Goals
Shows how long you lasted, how many times you were caught peeking, your unfinished goals for the day, a roast, 4 pathetic excuses to pick from, and a 10-second mandatory timer that pauses if you switch away from the window.

![Step 1 — Confront Your Goals](screenshots/gauntlet-stage1.png)

### Step 2: Type Your Confession
Character-for-character humiliating confession. `⌘V`, Edit → Paste, right-click Paste, and drag-and-drop are all blocked and roast you if you try.

![Step 2 — Type Your Confession](screenshots/gauntlet-stage2.png)

### Step 3: Chase Your Dignity
Catch a tiny red target button 5 times inside a box while it dodges your cursor.

![Step 3 — Chase Your Dignity](screenshots/gauntlet-stage3.png)

### Step 4: Wake Up Your Prefrontal Cortex
Solve 3 two-step mental arithmetic problems in a row. Wrong answers roast you and replace the problem with a fresh one.

![Step 4 — Wake Up Your Prefrontal Cortex](screenshots/gauntlet-stage4.png)

### Step 5: The 15-Second Hold of Shame
Press and hold for 15 unbroken seconds while staring at your unfinished goals and live roasts. Letting go or switching windows resets the bar to `0.0s`. Surviving unlocks either a **15-Minute Pass (auto-relocks)** with a live menu bar countdown or a **Full Unblock**.

![Step 5 — The 15-Second Hold of Shame](screenshots/gauntlet-stage5.png)

## Build & Install

Requires macOS 14+ and Swift (Command Line Tools are enough — no full Xcode required).

```sh
# Run unit tests
make test

# Build, ad-hoc sign, install to /Applications/Birdcage.app, and launch
make install
```

To remove the app:

```sh
make uninstall
```

If you installed the 1-click helper and want to remove it too:

```sh
sudo /usr/local/libexec/birdcage-hosts unblock
sudo rm -f /usr/local/libexec/birdcage-hosts /etc/sudoers.d/birdcage
```
