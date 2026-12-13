# 9 V USB PD charging and the LN8000 charge pump

**Result:** the Redmi Note 10 Pro holds a 9 V / 2 A USB PD contract on a mainline kernel.
Without this work every attempt to go from 5 V to 9 V ended in a hard reset loop.

## The problem

Ask a PD charger for 9 V and the phone loses VBUS about 50 ms into the voltage
transition. The charger sees the sink disappear, hard resets, and the cycle repeats
(36 detaches in one test run). 5 V charging is unaffected.

## The cause

sweet has a second charger chip that mainline does not know about: a Lion Semiconductor
**LN8000** 2:1 charge pump on the USB input (I2C bus 9, address `0x51`, device id `0x42`).
Some units carry a BQ25970 at `0x66` instead; check which one answers.

The LN8000 has its own input over-voltage protection (VAC OVP), and it **powers up at
6.5 V**. Register `GLITCH_CTRL` (`0x20`), bits 3:2:

| value | OVP |
|---|---|
| 0 | 6.5 V (power-on default) |
| 1 | 11 V |
| 2 | 12 V |
| 3 | 13 V |

The stock kernel programs 13 V when its driver probes. Mainline never touches the chip, so
the 5 V → 9 V ramp trips the protection and it opens the input switch. The USB PD stack and
the SMB5 charger were both behaving correctly; several earlier suspects (the charger's
adapter-allowance window, VBUS detection in the Type-C driver, APSD) were tested and ruled
out on hardware.

One register write proves it. With the stock modules and nothing else changed:

```sh
i2cset -m 0x0c 9 0x51 0x20 0x04     # VAC OVP = 11 V
```

and the next request gives 9000 mV × 2000 mA, USBIN at 8.93 V, no detaches.

## The fix

| patch | what |
|---|---|
| `0055-power-supply-add-ln8000-charge-pump-input-ovp-driver` | A minimal I2C driver: checks the id, programs the VAC OVP from the `lionsemi,vac-ovp-microvolt` DT property (default 11 V). Adds the binding, the vendor prefix and the sweet DT node. The charge pump itself stays in its power-on state. |
| `0023-…-add-selectable-pd-sink-capabilities` | Three PD capability sets on the connector: standard (5 V/3 A), fast (adds 9 V/2 A), gentle (5 V/1.5 A). Switchable at runtime through `select_usb_power_delivery`. |
| `0024-usb-typec-tcpm-null-terminate-pd-capability-arrays` | TCPM allocates the capability arrays with exactly `pd_count` entries, but the Type-C class walks them to a NULL entry: a read one past the end. Generic, not sweet-specific. |
| `0025-…-qcom_smbx-accept-9v-usb-pd-input-on-smb5` | SMB5 adapter allowance set to a continuous 5-9 V window; the input current limit follows the PD contract. |
| `0026-…-qcom_smbx-make-fast-charge-current-adjustable` | `constant_charge_current` writable (downwards from the DT maximum), with the hardware JEITA cold-zone limit kept in step. |
| `0027-…-allow-2a-fast-charge-current` | Raises sweet's battery current ceiling from 1.5 A to 2.0 A. Optional. |

These sit on top of the basic charging fixes (0004-0007, 0015-0018). Equivalent basic
fixes were later posted by others as
[sm7150-mainline/linux#64](https://github.com/sm7150-mainline/linux/pull/64).

## What was seen on the phone

- 9000 mV × 2000 mA contract held with the 0055 driver alone setting the OVP at boot,
  no userspace helper. USBIN 8.9 V, no detaches, LN8000 fault register clean through the
  transition.
- Switching between the standard and gentle sets renegotiates live, without a
  disconnect. Selecting the fast set gives the 9 V contract.
- Charging terminates at the 4.40 V float.

## What was not measured

- Input current and temperature over a full charge from a low battery at 9 V. The 9 V
  runs were done near full, in the taper, where the phone draws little.
- A plain (non-PD) wall charger with the 2.0 A ceiling of 0027.
- The charge pump is never switched on. Stock uses it for 33 W direct charging; this
  work only stops it from blocking 9 V.

## Why 9 V is not automatically faster

The battery current decides the speed, not the input voltage. At 1.5 A the cell takes
about 6.6 W, which 5 V / 3 A already covers. 9 V with the same battery current only moves
the loss into the phone. That is why the 9 V set comes together with the adjustable
battery current (0026) and the 2.0 A ceiling (0027).

`tools/charge-profile.sh` lists the sets, shows the contract and switches profiles.

## Credits

Register meanings were read from the downstream `ln8000_charger.c` (Xiaomi sm6150 kernel
sources). The driver here is new code and does much less than the downstream one.
