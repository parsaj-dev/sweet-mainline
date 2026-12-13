#!/bin/sh
# charge-profile.sh: pick how fast sweet charges. Run on the phone, as root
# for "set" and "fcc" (sysfs writes) and for the register lines of "show".
#
#   sh charge-profile.sh list                 profiles and the PD sets behind them
#   sh charge-profile.sh show                 contract, charger, battery, JEITA
#   sh charge-profile.sh set <profile> [--fcc <mA>] [--force]
#   sh charge-profile.sh fcc <mA>             battery charge current only
#   sh charge-profile.sh watch [N]            one CSV line every N s (default 5)
#
# Profiles (kernel patches: 0023 PD sets, 0026 FCC, 0027 2.0 A ceiling):
#   fast      PD 5 V/3 A + 9 V/2 A (18 W), battery 2.0 A
#   standard  PD 5 V/3 A (15 W),           battery 1.5 A
#   gentle    PD 5 V/1.5 A (7.5 W),        battery 1.0 A
#
# The PD set changes what the phone asks a PD charger for; TCPM renegotiates a
# live contract. A non-PD charger (Type-C Rp or BC1.2 only) ignores it, so the
# battery current (FCC) is set too: that one works on every charger. The FCC
# can only go down from the DT maximum (constant_charge_current_max); a
# profile asking for more gets the maximum. Neither survives a reboot: the
# port starts on the standard set and the charger on min(1.95 A, max).
#
# Needs the r62 kernel plus 0023 (DT) for the sets, 0025 for 9 V input and 0026
# for the FCC knob. Without 0025, never select "fast" on a 9 V charger.
#
# Environment: SYS=<sysfs root>, PORT=port0.

SYS=${SYS:-/sys}
PORTN=${PORT:-port0}
PORTD=$SYS/class/typec/$PORTN
PARTNER=$SYS/class/typec/$PORTN-partner
PS=$SYS/class/power_supply
REGS=${REGS:-$SYS/kernel/debug/regmap/0-00/registers}

die() { echo "error: $*" >&2; exit 1; }
rd() { cat "$1" 2>/dev/null || echo "?"; }
num() { case $1 in ''|*[!0-9-]*) echo 0;; *) echo "$1";; esac; }
# the [selected] word of a sysfs choice list, or the value as is
pick() {
	for w in $1; do
		case $w in \[*\]) w=${w#[}; echo "${w%]}"; return;; esac
	done
	echo "$1"
}

profile_sig() {
	case $1 in
	fast) echo "5000:3000 9000:2000";;
	standard) echo "5000:3000";;
	gentle) echo "5000:1500";;
	*) return 1;;
	esac
}
profile_fcc_ma() {
	case $1 in
	fast) echo 2000;;
	standard) echo 1500;;
	gentle) echo 1000;;
	esac
}
PROFILES="fast standard gentle"

charger_psy() {
	for p in "$PS"/*-charger; do
		[ -e "$p/type" ] && { echo "$p"; return; }
	done
}
tcpm_psy() {
	for p in "$PS"/tcpm-source-psy-*; do
		[ -e "$p/online" ] && { echo "$p"; return; }
	done
}
battery_psy() {
	for p in "$PS"/*; do
		[ "$(rd "$p/type")" = Battery ] && { echo "$p"; return; }
	done
}

# The port's own PD capability sets (pdN devices under the Type-C device)
port_sets() {
	for d in "$PORTD"/device/usb_power_delivery/pd*; do
		[ -d "$d" ] && echo "${d##*/}"
	done
}

# "5000:3000 9000:2000" for a set's sink PDOs (fixed supplies only)
set_sig() {
	sig=
	for p in "$PORTD"/device/usb_power_delivery/"$1"/sink-capabilities/*:*; do
		[ -d "$p" ] || continue
		case ${p##*/} in
		*fixed_supply)
			v=$(rd "$p/voltage"); v=${v%mV}
			i=$(rd "$p/operational_current"); i=${i%mA}
			sig="$sig $v:$i";;
		*)	sig="$sig ${p##*/}";;
		esac
	done
	echo "${sig# }"
}

set_profile() {
	s=$(set_sig "$1")
	for pr in $PROFILES; do
		[ "$(profile_sig "$pr")" = "$s" ] && { echo "$pr"; return; }
	done
	echo "?"
}

selected_set() {
	sel=$(rd "$PORTD/select_usb_power_delivery")
	for w in $sel; do
		case $w in \[*\]) w=${w#[}; echo "${w%]}"; return;; esac
	done
	echo "?"
}

find_set() {
	want=$(profile_sig "$1") || die "unknown profile '$1' (have: $PROFILES)"
	for s in $(port_sets); do
		[ "$(set_sig "$s")" = "$want" ] && { echo "$s"; return 0; }
	done
	return 1
}

# ------------------------------------------------------------------ list --
cmd_list() {
	[ -d "$PORTD" ] || die "no Type-C port at $PORTD"
	sel=$(selected_set)
	echo "PD sets on $PORTN (selected: $sel):"
	for s in $(port_sets); do
		mark=" "; [ "$s" = "$sel" ] && mark="*"
		printf ' %s %-4s %-9s sink PDOs %s\n' "$mark" "$s" \
			"$(set_profile "$s")" "$(set_sig "$s" | sed 's/\([0-9]*\):\([0-9]*\)/\1mV\/\2mA/g')"
	done
	echo
	echo "profiles:"
	for pr in $PROFILES; do
		s=$(find_set "$pr") || s="(no PD set: DT without 0023)"
		printf '   %-9s %-4s battery %s mA\n' "$pr" "$s" "$(profile_fcc_ma "$pr")"
	done
	c=$(charger_psy)
	if [ -n "$c" ] && [ -e "$c/constant_charge_current" ]; then
		echo
		echo "battery charge current: $(( $(num "$(rd "$c/constant_charge_current")") / 1000 )) mA" \
			"(max $(( $(num "$(rd "$c/constant_charge_current_max")") / 1000 )) mA)"
	fi
}

# ------------------------------------------------------------------ show --
reg_dump() {
	[ -r "$REGS" ] || { echo "   (registers: need root and debugfs)"; return; }
	grep -E '^(1006|1007|100d|1061|1070|1090|1091|1093|1107|110a|1150|1310|1344|1360|1362|1384|1606|1670):' "$REGS" |
	awk -F': ' '
	function hex(s,   i, n) {
		s = tolower(s); n = 0
		for (i = 1; i <= length(s); i++)
			n = n * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1
		return n
	}
	{ v[$1] = $2 }
	END {
		split("INHIBIT TRICKLE PRE FULLON TAPER TERMINATE PAUSE DISABLE", st, " ")
		s = hex(v["1006"]) % 8
		printf "   charge state  0x1006=%s  %s\n", v["1006"], st[s + 1]
		printf "   FCC           0x1061=%s  %d mA\n", v["1061"], hex(v["1061"]) * 50
		printf "   float         0x1070=%s  %d mV\n", v["1070"], 3600 + hex(v["1070"]) * 10
		j = hex(v["100d"])
		z = "normal"
		if (and(j, 4)) z = "TOO COLD (charging stopped)"
		else if (and(j, 8)) z = "TOO HOT (charging stopped)"
		else if (and(j, 16)) z = "cold soft (current reduced)"
		else if (and(j, 32)) z = "hot soft (float reduced)"
		printf "   JEITA zone    0x100d=%s  %s\n", v["100d"], z
		printf "   JEITA enable  0x1090=%s  cold CC comp %s, hot CC comp %s, hot FV comp %s\n", v["1090"],
			and(hex(v["1090"]), 1) ? "on" : "OFF", and(hex(v["1090"]), 2) ? "on" : "OFF",
			and(hex(v["1090"]), 8) ? "on" : "OFF"
		printf "   cold CC comp  0x1093=%s  -%d mA  (hot FV comp 0x1091=%s -%d mV)\n",
			v["1093"], hex(v["1093"]) * 25, v["1091"], hex(v["1091"]) * 10
		printf "   ICL status    0x1107=%s  %d mA  AICL 0x110a=%s\n", v["1107"], hex(v["1107"]) * 50, v["110a"]
		u = hex(v["1310"])
		printf "   USBIN RT      0x1310=%s  plugin=%d OV=%d UV=%d collapse=%d\n", v["1310"],
			and(u, 16) ? 1 : 0, and(u, 8) ? 1 : 0, and(u, 4) ? 1 : 0, and(u, 1) ? 1 : 0
		a = hex(v["1360"])
		an = "?"
		if (a == 0) an = "5 V"; else if (a == 7) an = "5 V or 9-12 V"
		else if (a == 8) an = "5-9 V"; else if (a == 12) an = "5-12 V"
		printf "   adapter allow 0x1360=%s  %s  (override 0x1344=%s, HVDCP 0x1362 bit2=%d)\n",
			v["1360"], an, v["1344"], and(hex(v["1362"]), 4) ? 1 : 0
		printf "   buck FSW      0x1150=%s  (0x08 = downstream 9 V setting)\n", v["1150"]
		printf "   thermreg      0x1606=%s 0x1670=%s\n", v["1606"], v["1670"]
	}'
}

cmd_show() {
	echo "== Type-C / PD ($PORTN)"
	if [ -d "$PORTD" ]; then
		sel=$(selected_set)
		echo "   role $(pick "$(rd "$PORTD/power_role")") mode $(rd "$PORTD/power_operation_mode")"
		echo "   set  $sel ($(set_profile "$sel"))"
	else
		echo "   no Type-C port"
	fi
	if [ -d "$PARTNER/usb_power_delivery/source-capabilities" ]; then
		caps=
		for p in "$PARTNER"/usb_power_delivery/source-capabilities/*:*; do
			[ -d "$p" ] || continue
			case ${p##*/} in
			*fixed_supply) caps="$caps $(rd "$p/voltage")/$(rd "$p/maximum_current")";;
			*programmable_supply) caps="$caps PPS$(rd "$p/minimum_voltage")-$(rd "$p/maximum_voltage")/$(rd "$p/maximum_current")";;
			*) caps="$caps ${p##*/}";;
			esac
		done
		echo "   charger offers:$caps"
	else
		echo "   charger offers: (no PD partner)"
	fi
	t=$(tcpm_psy)
	if [ -n "$t" ] && [ "$(rd "$t/online")" = 1 ]; then
		mv=$(( $(num "$(rd "$t/voltage_now")") / 1000 ))
		ma=$(( $(num "$(rd "$t/current_max")") / 1000 ))
		echo "   contract $mv mV x $ma mA = $(( mv * ma / 1000 )) mW  (usb_type $(pick "$(rd "$t/usb_type")"))"
	else
		echo "   contract: none (not sinking from a Type-C source)"
	fi

	c=$(charger_psy)
	echo "== charger ${c##*/}"
	if [ -n "$c" ]; then
		echo "   online $(rd "$c/online") status $(rd "$c/status") health $(rd "$c/health")"
		echo "   BC1.2 $(pick "$(rd "$c/usb_type")")"
		echo "   input limit $(( $(num "$(rd "$c/current_max")") / 1000 )) mA," \
			"USBIN $(( $(num "$(rd "$c/voltage_now")") / 1000 )) mV" \
			"$(( $(num "$(rd "$c/current_now")") / 1000 )) mA (0 while not charging)"
		if [ -e "$c/constant_charge_current" ]; then
			echo "   battery charge current $(( $(num "$(rd "$c/constant_charge_current")") / 1000 )) mA" \
				"of max $(( $(num "$(rd "$c/constant_charge_current_max")") / 1000 )) mA"
		else
			echo "   battery charge current: not adjustable (qcom_smbx without 0026)"
		fi
	fi

	b=$(battery_psy)
	echo "== battery ${b##*/}"
	if [ -n "$b" ]; then
		echo "   $(rd "$b/status") $(rd "$b/capacity") %," \
			"$(( $(num "$(rd "$b/voltage_now")") / 1000 )) mV," \
			"$(( $(num "$(rd "$b/current_now")") / 1000 )) mA," \
			"temp $(rd "$b/temp") (0.1 C)"
	fi

	echo "== registers"
	reg_dump
}

# ----------------------------------------------------------------- write --
write_retry() {
	n=0
	while [ $n -lt 6 ]; do
		if echo "$2" > "$1" 2>/dev/null; then
			return 0
		fi
		n=$((n + 1))
		sleep 1
	done
	return 1
}

set_fcc_ma() {
	c=$(charger_psy)
	[ -n "$c" ] && [ -w "$c/constant_charge_current" ] || {
		echo "battery charge current: not adjustable (qcom_smbx without 0026, or not root)"
		return 1
	}
	max=$(( $(num "$(rd "$c/constant_charge_current_max")") / 1000 ))
	want=$1
	if [ "$want" -gt "$max" ]; then
		echo "battery charge current: $want mA asked, DT maximum is $max mA; using $max mA"
		want=$max
	fi
	echo $((want * 1000)) > "$c/constant_charge_current" || return 1
	echo "battery charge current: $(( $(num "$(rd "$c/constant_charge_current")") / 1000 )) mA"
}

cmd_set() {
	pr=$1; shift
	[ -n "$pr" ] || die "usage: set <$(echo $PROFILES | tr ' ' '|')> [--fcc <mA>] [--force]"
	profile_sig "$pr" >/dev/null || die "unknown profile '$pr' (have: $PROFILES)"
	fcc=$(profile_fcc_ma "$pr"); force=0
	while [ $# -gt 0 ]; do
		case $1 in
		--fcc) fcc=$(num "$2"); shift 2;;
		--force) force=1; shift;;
		*) die "unknown option $1";;
		esac
	done
	[ "$(id -u)" = 0 ] || die "run as root"

	if s=$(find_set "$pr"); then
		case $(rd "$PORTD/power_role") in
		*"[source]"*)
			if [ $force = 0 ]; then
				echo "PD set: phone is sourcing power (OTG); not switching (--force to switch anyway)"
				s=
			fi;;
		esac
		if [ -n "$s" ]; then
			if [ "$(selected_set)" = "$s" ]; then
				echo "PD set: $s ($pr) already selected"
			elif write_retry "$PORTD/select_usb_power_delivery" "$s"; then
				echo "PD set: $s ($pr) selected"
			else
				echo "PD set: couldn't select $s (TCPM busy? try again)"
			fi
		fi
	else
		echo "PD set: none for '$pr' (DT without 0023); only the battery current changes"
	fi

	set_fcc_ma "$fcc"
	sleep 3
	echo
	cmd_show
}

cmd_watch() {
	iv=${1:-5}
	c=$(charger_psy); t=$(tcpm_psy); b=$(battery_psy)
	echo "time,set,contract_mV,contract_mA,icl_mA,usbin_mV,usbin_mA,chg_status,fcc_mA,vbat_mV,ibat_mA,temp_dC,capacity"
	while :; do
		printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
			"$(date +%H:%M:%S)" "$(selected_set)" \
			$(( $(num "$(rd "$t/voltage_now")") / 1000 )) \
			$(( $(num "$(rd "$t/current_max")") / 1000 )) \
			$(( $(num "$(rd "$c/current_max")") / 1000 )) \
			$(( $(num "$(rd "$c/voltage_now")") / 1000 )) \
			$(( $(num "$(rd "$c/current_now")") / 1000 )) \
			"$(rd "$c/status")" \
			$(( $(num "$(rd "$c/constant_charge_current")") / 1000 )) \
			$(( $(num "$(rd "$b/voltage_now")") / 1000 )) \
			$(( $(num "$(rd "$b/current_now")") / 1000 )) \
			"$(rd "$b/temp")" "$(rd "$b/capacity")"
		sleep "$iv"
	done
}

case $1 in
list) cmd_list;;
show|"") cmd_show;;
set) shift; cmd_set "$@";;
fcc) [ "$(id -u)" = 0 ] || die "run as root"; [ -n "$2" ] || die "usage: fcc <mA>"
	set_fcc_ma "$(num "$2")";;
watch) cmd_watch "$2";;
-h|--help|help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//';;
*) die "unknown command '$1' (list, show, set, fcc, watch)";;
esac
