<!-- label: Scripts -->
# An app that walks itself

Give the app a list of steps as it launches, and it opens the pages, presses
the buttons, takes the pictures and says what it sees. A script can check the
app after every change, and so can a coding agent, which has no finger to tap
with.

## Is the basket right?

You changed the basket's page. This opens the grocery app on a Mac, puts
oranges in the basket, and looks:

```sh
"Grocer.app/Contents/MacOS/Grocer" -walk "
  open:/products/blood-oranges; size:1280x820;
  tap:Add to basket; tab:basket;
  shot:/tmp/basket.png; report;
  appearance:dark; wait:1; shot:/tmp/basket-dark.png"
```

It prints what it did, a line at a time:

```
WALK tapped Add to basket
WALK shot /tmp/basket.png
WALK top document=Basket header=Basket url=https://shop.example/basket
WALK window title=Basket sheet=false items=["Sidebar", "Checkout"] frame=(40.0, 40.0, 1280.0, 820.0)
WALK shot /tmp/basket-dark.png
WALK done
```

The pictures show the page and the native bar around it, in light and in dark.

## It waits for the page

`open`, `sheet` and `tab` wait for the page they open, so a slow machine takes
longer and still takes the same picture. A page that never comes is said:
`still loading`. So is a button that isn't there: `nothing to tap`.

## One line in the app

```swift
ShellStack(model: stack)
    .shellWalk(stack)
```

It is for debug builds. The app you ship never reads the steps.

## On an iPhone or iPad

The same steps run in the simulator:

```sh
xcrun simctl launch --console-pty booted com.example.grocer \
  -walk "open:/basket; report; tap:Checkout; wait:2; report"
```

[The verify skill](../../../skills/hyperkit-verify/SKILL.md) lists every step,
and teaches a coding agent to walk your app and look at what comes back.

## What it can't tell you

A press here is a click in the page, not a finger on the glass. Check swipes,
a held link and the keyboard by hand, on a phone.
