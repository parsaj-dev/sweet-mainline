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
| **Cameras** (front, ultrawide, macro) | seen on the phone | Raw capture and libcamera. New regulator driver, real power rails, and a missing clock. [Write-up](docs/cameras.md) |
| **Calls with audio** | seen on the phone | Both directions, speakerphone, mute. Kernel driver ported from msm8916-mainline and surya-pmos; device tree, audio profile and two callaudiod fixes are new. [Write-up](docs/calls.md) |
| Charging and fuel gauge | seen on the phone | Charges to a 4.40 V float and reports Full; gauge counts charge. |
| Speakers, headphones, bottom mic | seen on the phone | AW88263S amplifiers, WCD9375 codec. |
| Sensors | seen on the phone | Accelerometer, light, compass. Needs a patched hexagonrpcd (not in this repo yet). |
| Haptics, torch, thermistors, IR | mixed | See the patch list. |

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
| 0040-0042 | idle states, touch power |
| 0044-0047 | haptics, IR, flash LED, thermistors |
| 0051, 0054 | display |

Each patch header says what it changes and how far it was tested. Kernel config needed on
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

## Overlap with other work

Several of these fixes were found independently by others while this sat unpublished.
Where a pull request exists, prefer it and treat the patch here as a second confirmation:

- charging and fuel gauge: [sm7150-mainline/linux#64](https://github.com/sm7150-mainline/linux/pull/64)
- speakers and microphone: [#65](https://github.com/sm7150-mainline/linux/pull/65)
- CSIPHY0 clock: [#71](https://github.com/sm7150-mainline/linux/pull/71)

## Credits

- The [sm7150-mainline](https://github.com/sm7150-mainline) team (Danila Tikhonov, David
  Wronek, Jens/Aelin Reidel and others): the SoC support, sweet's device tree and U-Boot.
- Stephan Gerhold, Vincent Knecht and the msm8916-mainline project: the Q6 Voice driver.
- Eduardo García-Mádico Portabella ([surya-pmos](https://github.com/woodyst/surya-pmos)):
  the SM7150 call audio fixes.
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
terms and sign-offs. Everything else in this repository: MIT, unless a file says
otherwise.
