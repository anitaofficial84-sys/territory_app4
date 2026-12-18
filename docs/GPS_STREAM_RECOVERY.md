# GPS foreground stream recovery

## Scope

The foreground recording stream is supervised independently from the GPS distance engine. A stream error or unexpected close is treated as a temporary interruption. The supervisor cancels the failed subscription, invalidates late callbacks from it, and schedules a bounded retry.

## Retry behavior

- Automatic retry delays: 1, 2, 4, 8, and 16 seconds.
- Maximum automatic retries: five after the initial subscription.
- After the fifth retry also fails, recording remains active and the recording screen shows a persistent **GPS signal lost** banner with **Retry GPS**.
- Manual retry resets the retry counter. A successful position fix also resets it.
- Unexpected stream completion (`onDone`) follows the same recovery path as an error.
- Intentional stop, pause, finish, and disposal cancel the stream without scheduling recovery.
- When the app returns to the foreground and the last fix is stale, the current subscription is restarted immediately.

## Data preservation

On interruption, the current GPS engine segment is closed with `breakSegment()`. This preserves accumulated distance and moving time while preventing a straight-line distance bridge across the outage. The route already recorded remains intact; the first fix after recovery becomes a new route segment baseline. GPS smoothing is reset at the same boundary.

The GPS distance formula, smoothing implementation, moving-time rules, background recording configuration, and map UI are not changed by this feature.

## Verification and limitations

`test/gps_stream_recovery_test.dart` covers normal delivery, stream errors, retry subscription replacement, unexpected close, intentional cancellation, bounded backoff, route/total preservation, immediate foreground restart, and duplicate start protection. The timer is injectable so retry tests can advance deterministically.

These automated tests do not prove Android GPS reacquisition. Device checks on the Samsung Galaxy A35 remain required for GPS toggle recovery, airplane-mode behavior where the device actually interrupts GPS, repeated interruptions, and normal foreground stability. Background recording is unchanged by this patch.

No timeout is added for a stream that remains open but stops delivering positions without an error or close event; that is outside this isolated P0 scope.
