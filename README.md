# Mainline Linux on the Xiaomi Redmi Note 10 Pro (sweet)

Kernel patches, userspace fixes and bring-up notes for the **Redmi Note 10 Pro**
(codename `sweet`, Snapdragon 732G / SM7150) on a mainline kernel.

It is an overlay on the [sm7150-mainline](https://github.com/sm7150-mainline/linux) kernel
(base: `v7.1_rc3`). Nothing here replaces that work; it adds what sweet was still missing.

> Hobby project. Flashing a phone can brick it. Everything marked "seen on the phone" was
> observed on one unit (6 GB / 128 GB, global); nothing else is claimed.

## What this adds

| | state | notes |
|---|---|---|
| **9 V USB PD charging** | seen on the phone | 9 V / 2 A contract holds. Root cause was an unknown charge pump chip (LN8000) cutting the input above 6.5 V. [Write-up](docs/charging-9v-ln8000.md) |
| **Cameras** (front, ultrawide, macro) | seen on the phone | Raw capture and stock libcamera. New regulator driver, real power rails, and a missing clock. The libcamera patches here are compiled only. [Write-up](docs/cameras.md) |
| **Calls with audio** | seen on the phone | Both directions, speakerphone, mute. Kernel driver ported from msm8916-mainline and surya-pmos; device tree, audio profile and two callaudiod fixes are new. [Write-up](docs/calls.md) |
| Charging and fuel gauge | seen on the phone | Charges to a 4.40 V float and reports Full; gauge counts charge. Gauge accuracy over a full discharge was not checked. |
| Speakers, headphones, bottom mic | seen on the phone | AW88263S amplifiers, WCD9375 codec. Headset mic and top mic not tested. |
| Sensors | seen on the phone | Accelerometer, light, compass. Needs a patched hexagonrpcd (not in this repo yet). |
| Haptics, torch, thermistors | seen on the phone | Vibration felt, torch lit, five board thermistors read room temperature. |
| Brightness slider glitch | seen on the phone | The DSI host reprogrammed its link clocks on every command; fixed in 0054. |
| Bypass charging | seen on the phone | `charge_behaviour = inhibit-charge`: the input carries the load, the battery rests. |
| IR blaster | binds only | `/dev/lirc0` is there; nothing was ever sent at a receiver. |
| Idle states, touch power-down | not shown | 0040-0042 run on the phone, but no saving was measured. |

Write-ups for the rows without a link are still to come.

## Patches

`patches/kernel/` is one ordered series (`series` lists it). Numbers are stable; a gap is
a patch that was dropped or folded into another. `patches/kernel/dropped/` keeps two that
were disproved on the phone (0048, 0049).

| range | area |
|---|---|
| 0001-0003, 0008-0011, 0019 | cameras |
| 0004-0007, 0015-0018 | charging and fuel gauge |
| 0012-0013, 0020-0021, 0028-0031 | speakers, codec, microphones |
| 0023-0027, 0050, 0053, 0055 | USB PD, 9 V, LN8000, charge control |
| 0032-0036 | voice calls |
| 0040-0042 | idle states, touch power (no measured gain yet) |
| 0044-0047 | haptics, IR, flash LED, thermistors |
| 0051, 0054 | GPU memory bandwidth vote, display (DSI link clocks) |

Each patch header says what it changes and how far it was tested (`r53`, `r62` and so on
in the headers are the numbers of my own kernel builds). Kernel config needed on
top of the postmarketOS `qcom-sm7150` config:

```
CONFIG_REGULATOR_WL2866D=m
CONFIG_VIDEO_OV5675=m
CONFIG_VIDEO_IMX355=m
CONFIG_VIDEO_IMX471=m
CONFIG_SND_SOC_QDSP6_Q6VOICE=m
CONFIG_CHARGER_LN8000=m
```

Other directories: `patches/callaudiod/`, `patches/libcamera/`, `userspace/ucm2/` (ALSA
UCM profiles), `tools/` (capture and charging scripts).

## Known gaps

- Suspend: s2idle resets the phone as soon as a CPU powers down inside it. The phone runs
  with suspend masked. Cause not found.
- The 108 MP main camera (S5KHM2) and the depth sensor have no mainline driver.
- Wired headset in calls: the DSP route for it does not exist in the driver yet.
- IMX471 digital gain: the backport in 0002 lacks an upstream fix (`3bfba69ee8f9`).
- Hardware video decode works here through an out-of-tree driver that is not in this
  repository yet.

## Overlap with other work

Several of these fixes were found independently by others while this sat unpublished.
Where a pull request exists, prefer it and treat the patch here as a second confirmation:

- charging and fuel gauge: [sm7150-mainline/linux#64](https://github.com/sm7150-mainline/linux/pull/64)
- speakers and microphone: [#65](https://github.com/sm7150-mainline/linux/pull/65)
- CSIPHY0 clock: [#71](https://github.com/sm7150-mainline/linux/pull/71)
- WL2866D camera regulator: [surya-pmos](https://github.com/woodyst/surya-pmos) has an
  earlier, signed-off driver (`kernel/0041`). Patch 0001 here was written without knowing
  of it.

## Credits

- The [sm7150-mainline](https://github.com/sm7150-mainline) team (Danila Tikhonov, David
  Wronek, Aelin Reidel and others): the SoC support, sweet's device tree and U-Boot.
- Stephan Gerhold, Vincent Knecht and the msm8916-mainline project: the Q6 Voice driver.
- Eduardo García-Mádico Portabella ([surya-pmos](https://github.com/woodyst/surya-pmos),
  POCO X3 NFC, same SoC): the SM7150 call audio fixes (patch 0034 is his), and the port
  this one learned the most from: the SoundWire pin fix, the LPASS macro layout without
  the dcodec vote, the hexagonrpcd fixes behind the sensors, and the UCM lessons about
  routes during calls. If you have a surya, use his repository.
- Intel and Kate Hsuan: the IMX471 driver.
- [CFM880/nabu-iris](https://github.com/CFM880/nabu-iris): the Iris driver base used for
  video decode experiments (not in this repo yet).

## How this was made

This work was done with heavy help from an AI coding assistant (Anthropic's Claude):
reading vendor sources, writing patches and tooling, and keeping the log. The hardware
tests were run on a real phone and the results recorded as they came out, including the
dead ends. Patches say in their headers whether they were tested on the phone or only
compiled.

Because of that, **none of this is submitted to postmarketOS / Nura**, whose
[policy](https://docs.nura.eco/policies-and-processes/development/ai-policy.html) does
not accept AI-assisted contributions. Please don't forward it there on my behalf.

## Licence

Patches carry the licence of the code they change (kernel: GPL-2.0-only; callaudiod:
GPL-3.0-or-later; libcamera: LGPL-2.1-or-later). Third-party patches keep their authors'
terms and sign-offs. The UCM profiles are BSD-3-Clause like alsa-ucm-conf. Everything
else in this repository is MIT. [LICENSE](LICENSE) has the details.
