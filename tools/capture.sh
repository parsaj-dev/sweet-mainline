#!/bin/sh
# On the phone, as root. Raw capture through sensor -> CSIPHY -> CSID0 -> VFE0 RDI0 -> /dev/video0.
# capture.sh <sensor-entity> <csiphy#> <mbus-code> <WxH> <fourcc> <out.raw> - [ctrl=val,...]
#   imx355: "imx355 14-001a" 2 SRGGB10_1X10 3280x2464 pRAA
#   imx471: "imx471 13-0010" 1 SRGGB10_1X10 1928x1088 pRAA
#   ov5675: "ov5675 13-0036" 3 SGRBG10_1X10 2592x1944 pgAA
# Stop wireplumber first (its V4L2 monitor holds the device -> EBUSY). One -l only: repeats overwrite.
S="$1"; PHY=$2; F="$3/$4"; W=${4%%x*}; H=${4#*x}; OUT=$6
M="media-ctl -d /dev/media0"
$M -r
$M -l "\"msm_csiphy$PHY\":1->\"msm_csid0\":0[1], \"msm_csid0\":1->\"msm_vfe0_rdi0\":0[1]"
for e in "\"$S\":0" "\"msm_csiphy$PHY\":0" '"msm_csid0":0' '"msm_vfe0_rdi0":0'; do $M -V "$e[fmt:$F field:none]"; done
SD=$($M -e "$S"); [ -n "$8" ] && v4l2-ctl -d $SD --set-ctrl "$8"
timeout 15 v4l2-ctl -d /dev/video0 --set-fmt-video=width=$W,height=$H,pixelformat=$5 --stream-mmap --stream-count=6 --stream-to=$OUT >/tmp/v.log 2>&1 &
wait; echo "$OUT $(ls -la $OUT | awk '{print $5}') $(tail -c 60 /tmp/v.log | tr -d '\n')"
v4l2-ctl -d $SD --set-ctrl test_pattern=0 2>/dev/null
