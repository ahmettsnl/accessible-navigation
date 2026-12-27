# EngelsizRota · SOS and inactivity check-ins

Campus offers SOS even when the map has no data. Opening SOS during Route check stops tracking. Guests can enter a trusted person's phone number. Signed-in users can request their existing emergency contact. This uses the existing authenticated profile read. Only the contact name and number are passed to the SOS screen. Manual edits here do not update the account.

## Reminder

In Route check, choose Off (default), 1, 3, 5 or 10 minutes before starting GPS. The choice applies to this screen. Moving more than 12 m from the first reading starts a new interval. Reported accuracy worse than 12 m or a gap of 20 seconds resets the timer. A fresh reading at or after the interval is required. A stationary device may provide too few updates. Backgrounding the app stops tracking. GPS cannot reliably detect a fall or distinguish resting from an emergency.

The prompt stops GPS. The user can dismiss it or open SOS. No response leaves it on screen. Nobody is notified automatically. The app cannot dispatch help or confirm delivery.

## Privacy

Location is optional. An explicit request adds a fresh reading to the message preview. No pin is attached to a dialer request. The preview can include coordinates, reported accuracy and UTC time. The pin expires after 60 seconds and is removed when the app is hidden. An external application may retain a draft. Support for phone, SMS and prefilled text depends on the device. Verify the recipient and draft before sending.

## Device checks

1. Open Campus, tap SOS and select Try check-in demo. Cancel before five seconds to test cancellation.
2. Repeat, wait for Are you okay? and choose Preview SOS. No saved contact, GPS or messaging app is used in practice mode.
3. Enter a number you control. Inspect the call and SMS confirmation dialogs and cancel both. Try adding and removing a pin.
4. From Route check choose one minute and start GPS. Keep the screen open. With continuous precise readings, the timer can reach the prompt. Dismissing it leaves GPS off.
5. Start tracking again and background the app. Confirm tracking stops.

Automated tests use synthetic positions and mock app launches. Physical device verification is separate. No database changes or background location permissions are required.
