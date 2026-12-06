#!/bin/bash
cd "$(dirname "$0")/.."
P=build/proxies
X="-c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p -r 30 -fps_mode cfr"
TM="scale=1920:1080:in_color_matrix=bt2020:in_range=tv,format=gbrpf32le,lut3d=file=build/hlg2sdr.cube,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"
for c in 3_camera 4_camera; do ffmpeg -v error -y -i clips/$c.MOV -vf "$TM" $X -c:a aac -b:a 128k -colorspace bt709 -color_primaries bt709 -color_trc bt709 $P/$c.mp4 & done
ffmpeg -v error -y -i clips/2d_camera.mov -vf "scale=1620:1080" $X -an $P/2d_camera.mp4 &
for c in 1a 1b 1c 1d; do ffmpeg -v error -y -i clips/$c.mov -vf "scale=1920:-2" $X -an $P/$c.mp4 & done
wait
for c in 2a 2b_2c 2e 3_screenrec 4_screenrec; do ffmpeg -v error -y -i clips/$c.MP4 -vf "scale=666:1440" $X -an $P/$c.mp4 & done
ffmpeg -v error -y -i clips/2d_screenrec.mov -vf "scale=666:1440" $X -an $P/2d_screenrec.mp4 &
wait
echo DONE
wait
# the pixels are SDR BT.709 now, but ffmpeg carries the source HLG/BT.2020 tags over; retag so Chrome doesn't tone-map twice
for c in 3_camera 4_camera; do ffmpeg -v error -y -i $P/$c.mp4 -map 0 -c copy -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv \
  -bsf:v h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 $P/${c}_t.mp4 && mv $P/${c}_t.mp4 $P/$c.mp4; done
