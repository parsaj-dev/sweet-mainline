# Voice calls with audio

**Result:** incoming and outgoing calls with audio in both directions, earpiece and
speakerphone, and a working mute button, on a mainline kernel with phosh.

Most of the kernel side is **other people's work, ported**. It is listed first so the
credit is clear.

## Where the pieces come from

| patch | origin | what was done here |
|---|---|---|
| `0032` Q6 Voice driver (MVM/CVS/CVP) and CS-Voice DAI | [msm8916-mainline](https://github.com/msm8916-mainline/linux), Stephan Gerhold, 2020 | six commits squashed, no code change |
| `0033` selectable voice Rx/Tx ports | msm8916-mainline, Vincent Knecht and Stephan Gerhold, 2021 | two commits squashed, no code change |
| `0034` fixes that make calls carry audio on SM7150 | [woodyst/surya-pmos](https://github.com/woodyst/surya-pmos) (POCO X3 NFC), Eduardo García-Mádico Portabella, 2026 | six patches squashed, no code change |
| `0035` ADSP voice services in `sm7150.dtsi` | this repo | new |
| `0036` CS-Voice front end on sweet's sound card | this repo | new |
| `userspace/ucm2` HiFi + Voice Call profiles | this repo | new, every control checked against the live card |
| `patches/callaudiod/0001` speakerphone | this repo | new |
| `patches/callaudiod/0002` mute state | this repo | new |

If you want calls on another SM7150 phone, read surya-pmos first: it is further along
(echo cancellation with the factory calibration, Bluetooth headsets in calls).

## How call audio works here

The call never crosses the CPU. The modem's vocoder and the audio ports are joined inside
the ADSP; Linux only creates a passive voice session, a voice processor on the right
ports, and starts it. On sweet:

- downlink goes to `PRIMARY_MI2S_RX`, the two AW88263S amplifiers (the top one doubles as
  the earpiece);
- uplink comes from `TX_CODEC_DMA_TX_3`, the bottom microphone through the WCD9375 codec.

`q6voiced` opens the CS-Voice PCM (`hw:0,7`) when the modem reports a call.

## The two userspace fixes

**Speakerphone did nothing.** PulseAudio 15 and later never put two UCM devices that share
a PCM into one profile. Earpiece and speaker share a PCM on sweet, so the in-call sink has
no speaker port, and callaudiod only knows how to switch ports. `0001` makes it switch the
voice profile when the port it wants is not on the sink.

**Mute did nothing, then needed two taps.** The Voice Call capture device was only an
anchor PCM, so muting it touched nothing: the UCM now maps the codec's `ADC1_MIXER Switch`
to a mute control, which really powers the microphone path down. callaudiod then lost
track of the mute state after a profile switch because it never listened for source change
events; `0002` fixes that. Both fixes apply to any phone whose earpiece and speaker share
a PCM.

## What was seen on the phone

- A call answered on the phone, voice heard clearly at both ends.
- Earpiece ⇄ speaker during a call, mute and unmute, hanging up with the speaker on and
  media then playing normally.
- The dialer's mute button following the real state after `0002`.

## Limits

- No echo cancellation: the uplink runs with the processing topology set to passthrough,
  because the stock one outputs silence without the factory calibration.
- Wired headset in calls is not routed.
- Bluetooth headsets in calls were not tried.
- One DSP command (`0x112c2`, the Rx volume step) is rejected at call setup. The call
  runs anyway.
- Whether the test calls ran over VoLTE or fell back to 3G was not recorded.
- callaudiod is deprecated upstream, so the two patches are carried against 0.1.99.

## A note on 0034

surya-pmos puts its kernel patches under GPL-2.0 (its `NOTICE.md`). The six patches
squashed into 0034 carry no `Signed-off-by` there, so they are kept here unchanged, with
their author named and without a sign-off of mine. They should go upstream from their
author, not from here.
