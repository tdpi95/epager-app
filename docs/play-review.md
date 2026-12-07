# Google Play review notes

Reviewers do not have an ePager board. What they get instead: the in-app demo board (M10), written
instructions under **App content → App access**, and a video of the app with a real board. Play Console
screens change often: check the current wording before submitting.

## App access (paste into Play Console)

> ePager is the companion app for the ePager Bluetooth notification board (e-paper "Paper" and colour
> "LCD" models). Most features need a board nearby. No account or login is needed.
>
> To try the app without a board:
> 1. Open the app. On the Boards screen, scroll to "Try without a board".
> 2. Tap "Demo board: Paper" or "Demo board: LCD". A banner shows that the board is simulated on the
>    phone; nothing is sent anywhere.
> 3. Status tab: battery and display of the simulated board, and "Received by the demo board".
>    Settings tab: the board's notification filters, quiet hours, clock and display settings.
>    Apps tab: apps the board has seen, with allow/block.
> 4. Notification forwarding (Android): go back to the Boards screen, open "Notification forwarding",
>    grant notification access when asked, then "Send a test notification". Back on the demo board's
>    Status tab, "Received by the demo board" shows whether the board's filters showed it.
>
> Video of the app with a real board: <link>

## Demo video shot list (real board)

1. Scan, pair (passkey), board appears under "Your boards".
2. Status, Settings (change a filter, see it on the board), Apps (block an app).
3. Notification forwarding setup: notification access, companion device association, background
   forwarding on (the persistent notification of the `connectedDevice` foreground service is visible).
4. A real notification arriving on the board with the phone locked; removing it on the phone removes
   it from the board.
5. The demo board, briefly, so reviewers know where it is.

## Foreground service declaration

`connectedDevice` (`EpagerConnectionService`): keeps the Bluetooth connection to the user's board so
notifications are forwarded while the app is in the background. Started only when the user turns on
background forwarding. Use the video above (step 3-4) as the demonstration.

## Notification access and Data safety

Proposed answers, privacy policy and permission reasons: `docs/store-listing.md` and `site/`.

- The Notification forwarding screen shows `forwardingPrivacy` ("Notification content stays on this
  phone and your board…") and, at the access step, "Allow ePager to read notifications so it can
  forward them." Not yet checked against Google's prominent-disclosure rules: they may want a
  separate disclosure dialog, shown before the system Notification access screen opens.
- No notification data goes to any server; the only network use is fetching firmware releases from
  GitHub (M6) with no user data. Declare in Data safety how notification content is handled (read on
  the device, sent to the paired accessory, not collected by the developer); whether Bluetooth transfer
  to the user's own accessory counts as "collection" is Google's definition to check at submission.
