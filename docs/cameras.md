# Cameras: three of five sensors capture on mainline

**Result:** the front camera and two of the rear cameras deliver frames through the
mainline `camss` driver, and libcamera lists all three.

| camera | sensor | bus / PHY | mode captured | state |
|---|---|---|---|---|
| front | Sony IMX471 | CCI0 bus 1, addr `0x10`, CSIPHY1 | 1928×1088 SRGGB10 | real photos |
| rear ultrawide | Sony IMX355 | CCI1, addr `0x1a`, CSIPHY2 | 3280×2464 SRGGB10 | real photos |
| rear macro | OmniVision OV5675 | CCI0 bus 1, addr `0x36`, CSIPHY3 | 2592×1944 SGRBG10 | frames and test pattern; orientation not confirmed |
| rear main (108 MP) | Samsung S5KHM2 | | | no mainline driver, not attempted |
| rear depth | GalaxyCore GC02M1 | | | not attempted |

## What was missing

**1. A regulator driver for the camera PMIC.** Every sensor is powered by a Will
Semiconductor **WL2866D**, a four-output LDO on I2C bus 9 with its enable on TLMM GPIO 30.
Mainline has no driver for it. Patch 0001 adds one (two DVDD outputs, 0.6 V + 6 mV steps;
two AVDD outputs, 1.2 V + 12.5 mV steps). The POCO X3 NFC port
[surya-pmos](https://github.com/woodyst/surya-pmos) has its own, earlier driver for the
same chip (`kernel/0041`); the one here was written without knowing of it.

**2. The real power rails.** The 2.8 V analogue rail for the macro and front sensors is
PM6150L GPIO 11 fed from `vreg_bob`; the 1.8 V I/O rail is PM6150L GPIO 4. The macro
sensor's lens actuator supply (`L16A`) is a different rail and is easy to mistake for it.

**3. The I2C addresses.** IMX471 answers at `0x10` and OV5675 at `0x36` (its alternate
address strap), both on the same CCI bus. Both ACKs disappear with reset asserted, which
is how they were told apart.

**4. A clock.** With everything above in place the sensors streamed, the PHYs saw lane
activity, and not one frame arrived. **On SM7150, every CSIPHY needs CSIPHY0's clock
running**, not only its own. The vendor device tree lists `csiphy0_clk` in each CSIPHY
node; mainline only enabled each PHY's own clock. Patch 0008 enables it for all of them.
The same fix was later posted independently for the POCO X3 NFC as
[sm7150-mainline/linux#71](https://github.com/sm7150-mainline/linux/pull/71), tested there
on CSIPHY1. The results here cover CSIPHY1, 2 and 3.

**5. A mux.** TLMM GPIO 88 selects which rear sensor reaches the shared MIPI lanes; the
DTS holds it for the macro.

## Patches

| patch | what |
|---|---|
| `0001-regulator-add-wl2866d-camera-pmic` | New WL2866D regulator driver. |
| `0002-media-i2c-imx471-add-of-support` | The upstream IMX471 driver (Intel, Kate Hsuan) backported to this kernel, plus a device-tree match (`sony,imx471`). Upstream only matches ACPI. |
| `0003-…-sweet-add-three-cameras` | The DTS: PMIC, rails, three sensors, CSIPHY endpoints, pinctrl, the mux. |
| `0008-…-camss-sm7150-enable-csiphy0-clock-for-every-csiphy` | The clock fix above. |
| `0009-…-sweet-set-camera-rotation` | `rotation = <270>` on all three. |
| `0010-media-i2c-imx355-implement-selection-api` | libcamera needs the crop rectangles. |
| `0011-media-i2c-imx471-ov5675-fix-selection-targets` | IMX471 crop always returned `-EINVAL`; OV5675 native size. |
| `0019-media-i2c-imx471-raise-analogue-gain-max-to-16x` | Gain ceiling from the stock camera library's value. |

`patches/libcamera/` has sensor helpers and properties for IMX355 and IMX471, and a
change to the simple pipeline's AGC so exposure can grow past the default frame length.

## What was seen on the phone

- Raw Bayer frames from all three sensors through sensor → CSIPHY → CSID0 → VFE0 RDI0,
  on a kernel built from these patches with nothing loaded by hand.
- IMX355 and OV5675 sensor test patterns come out pixel-exact.
- Rotation 270 confirmed with an upright shot on IMX471 and IMX355.
- Stock libcamera 0.7.2 (without the patches in `patches/libcamera/`) lists all three
  and captures through the software ISP.

## Limits

- Raw only: no hardware ISP, debayering is on the CPU or GPU. No tuning files, so colour
  and exposure are rough.
- One camera at a time; all three share CSID0 and VFE0.
- No autofocus. The macro module has an actuator (the vendor config names a DW9800V)
  that is not wired up.
- The OV5675 rotation value comes from vendor data only.
- The two libcamera patches were only compiled on a PC. A libcamera carrying them was
  never built for or run on the phone. The two tuning files were used on the phone.
- 0011 runs in the phone's kernel, but its check was never written down. 0019: image
  quality at 16x gain was not looked at. Each header says so.

## Capture without libcamera

```sh
M="media-ctl -d /dev/media0"; $M -r
$M -l '"msm_csiphy2":1->"msm_csid0":0[1], "msm_csid0":1->"msm_vfe0_rdi0":0[1]'
for e in '"imx355 14-001a":0' '"msm_csiphy2":0' '"msm_csid0":0' '"msm_vfe0_rdi0":0'; do
  $M -V "$e[fmt:SRGGB10_1X10/3280x2464 field:none]"; done
v4l2-ctl -d /dev/video0 --set-fmt-video=width=3280,height=2464,pixelformat=pRAA \
  --stream-mmap --stream-count=6 --stream-to=/tmp/f.raw
```

Stop wireplumber first; it holds the video node. `tools/capture.sh` wraps this for each
sensor and `tools/raw2png.py` turns the raw file into a PNG.

## Credits

Rail, address and rotation facts were cross-checked against Xiaomi's published kernel
sources for sweet. The IMX471 driver is upstream Linux code by Intel and Kate Hsuan.
