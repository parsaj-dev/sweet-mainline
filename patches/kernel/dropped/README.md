# Dropped: tried on the phone, did not fix what they were written for

Kept for the record, not in `series`. Both were built into a kernel and run on sweet.

- `0048` (panel dimming off, runtime knobs): the brightness glitch was the same with
  dimming off and with `bl_lpm=1`. The cause was the DSI host reprogramming link clocks
  per command; `0054` in the series is the fix.
- `0049` (keep VBUS present across a 9 V transition): VBUS really did go away, the
  charger's own plug-in status dropped too. The cause was the LN8000 input OVP; `0055`
  in the series is the fix.

The kernels the series was tested on still carried both. The series applies without them;
that combination has not been built or booted.
