#!/usr/bin/env zsh
set -euo pipefail

die() { echo "$@" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
seconds_floor() { LC_ALL=C printf '%.*f\n' 0 "${1:-0}"; }

# ----- args -----
if [[ $# -lt 1 ]]; then
  cat <<'USAGE' >&2
Usage: checkflac.sh <audio file> [--spectrogram]

What this does:
  • Probe codec / sample-rate / channels / sample format / duration
  • Verify FLAC integrity (if extension is .flac)
  • Advanced lossy transcode detection using spectral analysis
  • Export spectrograms with analysis (optional, auto-enabled for files <5min)

Dependencies: ffmpeg sox flac (install with: brew install ffmpeg sox flac)
USAGE
  exit 1
fi

f="$1"
[[ -f "$f" ]] || die "Not a file: $f"
echo "=== Enhanced Lossless Detection: $f ==="

# Check dependencies
echo "Checking dependencies..."
have ffmpeg || die "ffmpeg not found. Install with: brew install ffmpeg"
have ffprobe || die "ffprobe not found. Should come with ffmpeg."
echo "Dependencies OK."

# ----- probe (robust; no jq) -----
echo "Probing audio file..."
codec=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of csv=p=0 "$f" 2>/dev/null || echo "unknown")
sample_rate=$(ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate -of csv=p=0 "$f" 2>/dev/null || echo "0")
channels=$(ffprobe -v error -select_streams a:0 -show_entries stream=channels -of csv=p=0 "$f" 2>/dev/null || echo "0")
sample_fmt=$(ffprobe -v error -select_streams a:0 -show_entries stream=sample_fmt -of csv=p=0 "$f" 2>/dev/null || echo "unknown")
duration_sec=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f" 2>/dev/null || echo "0")
bit_rate=$(ffprobe -v error -select_streams a:0 -show_entries stream=bit_rate -of csv=p=0 "$f" 2>/dev/null || echo "N/A")

echo "File info: codec=${codec} sample_rate=${sample_rate}Hz channels=${channels} sample_fmt=${sample_fmt} duration=${duration_sec}s bit_rate=${bit_rate}"

# ----- FLAC integrity -----
if have flac && [[ "${f:l}" == *.flac ]]; then
  echo "Testing FLAC integrity..."
  if flac -s -t "$f" >/dev/null 2>&1; then
    echo "FLAC stream OK."
  else
    echo "WARNING: FLAC test reported issues."
  fi
fi

# ----- choose analysis window -----
dur_int=$(seconds_floor "${duration_sec:-0}")
start=0
win=30  # Shorter window to avoid timeouts
if (( dur_int > 60 )); then
  start=$(( dur_int / 4 ))
  max_start=$(( dur_int - (win + 10) ))
  (( start > max_start )) && start=$max_start
fi

echo "Analyzing ${win}s window starting at ${start}s..."

# ----- Simple RMS measurement function -----
get_rms() {
  local filter="$1"
  local desc="$2"
  echo -n "  - Measuring $desc... " >&2
  
  # Use timeout to prevent hanging and properly handle newlines
  result=$(timeout 30s ffmpeg -v error -ss "$start" -t "$win" -i "$f" \
    -af "$filter,astats=measure_overall=1,ametadata=print:key=lavfi.astats.Overall.RMS_level" \
    -f null - 2>&1 | \
  awk -F'=' '/lavfi\.astats\.Overall\.RMS_level/ {
    v=$NF
    gsub(/[[:space:]]/, "", v)  # Remove all whitespace including newlines
    if(v=="" || v=="nan" || v=="-inf") print "-100.0"
    else print v
  } END{
    if(NR==0) print "-100.0"
  }' || echo "-100.0")
  
  echo "$result" >&2
  echo "$result"
}

# ----- Enhanced Spectral Analysis for Filter Detection -----
echo "Performing detailed spectral analysis..."

# Improved frequency band analysis using ranges (like the reference script)
# Measure frequency ranges rather than specific frequencies
rms_mid=$(get_rms "highpass=f=2000,lowpass=f=4000" "mid frequencies (2-4kHz)")
rms_high1=$(get_rms "highpass=f=10000,lowpass=f=14000" "high frequencies (10-14kHz)")
rms_high2=$(get_rms "highpass=f=16000,lowpass=f=20000" "very high frequencies (16-20kHz)")

# Ultrasonic check (adapted for sample rate)
ultra_freq=20000
if (( sample_rate >= 48000 )); then
  ultra_freq=22000
fi
rms_ultra=$(get_rms "highpass=f=${ultra_freq}" "ultrasonic content (>${ultra_freq}Hz)")

echo "Spectral analysis complete."

# ----- Basic dynamic range check -----
echo "Measuring dynamic range..."
echo "  - Getting peak level..."
peak_level=$(timeout 30s ffmpeg -v error -ss "$start" -t "$win" -i "$f" \
  -af "astats=measure_overall=1,ametadata=print:key=lavfi.astats.Overall.Peak_level" \
  -f null - 2>&1 | \
  awk -F'=' '/lavfi\.astats\.Overall\.Peak_level/ {
    v=$NF
    gsub(/[[:space:]]/, "", v)  # Remove all whitespace including newlines
    if(v=="" || v=="nan") print "-1.0"
    else print v
  } END{
    if(NR==0) print "-1.0"
  }' || echo "-1.0")

echo "  - Getting RMS level..."
rms_overall=$(timeout 30s ffmpeg -v error -ss "$start" -t "$win" -i "$f" \
  -af "astats=measure_overall=1,ametadata=print:key=lavfi.astats.Overall.RMS_level" \
  -f null - 2>&1 | \
  awk -F'=' '/lavfi\.astats\.Overall\.RMS_level/ {
    v=$NF
    gsub(/[[:space:]]/, "", v)  # Remove all whitespace including newlines
    if(v=="" || v=="nan") print "-20.0"
    else print v
  } END{
    if(NR==0) print "-20.0"
  }' || echo "-20.0")

echo "Dynamic range analysis complete."

# ----- Stereo analysis (if applicable) -----
stereo_corr="n/a"
if (( channels == 2 )); then
  echo "Analyzing stereo characteristics..."
  stereo_corr=$(timeout 30s ffmpeg -v error -ss "$start" -t 15 -i "$f" \
    -af "astats=measure_overall=1,ametadata=print:key=lavfi.astats.Overall.Correlation" \
    -f null - 2>&1 | \
    awk -F'=' '/lavfi\.astats\.Overall\.Correlation/ {
      v=$NF
      gsub(/[[:space:]]/, "", v)  # Remove all whitespace including newlines
      if(v=="" || v=="nan") print "0.5"
      else print v
    } END{
      if(NR==0) print "0.5"
    }' || echo "0.5")
  echo "Stereo analysis complete."
fi

# ----- Calculate metrics with filter detection -----
echo "Computing detection results..."

# Convert string values to numbers for comparison
mid_num=$(echo "$rms_mid" | tr -d '\n\r' | awk '{print ($1+0)}')
high1_num=$(echo "$rms_high1" | tr -d '\n\r' | awk '{print ($1+0)}')
high2_num=$(echo "$rms_high2" | tr -d '\n\r' | awk '{print ($1+0)}')
ultra_num=$(echo "$rms_ultra" | tr -d '\n\r' | awk '{print ($1+0)}')

# Calculate gaps between frequency bands (like the reference script)
gap_high1=$(awk -v mid="$mid_num" -v high1="$high1_num" 'BEGIN{printf "%.2f", mid-high1}')
gap_high2=$(awk -v mid="$mid_num" -v high2="$high2_num" 'BEGIN{printf "%.2f", mid-high2}')

peak_num=$(echo "$peak_level" | tr -d '\n\r' | awk '{print ($1+0)}')
rms_num=$(echo "$rms_overall" | tr -d '\n\r' | awk '{print ($1+0)}')
stereo_num=$(echo "$stereo_corr" | tr -d '\n\r' | awk '{if($1=="n/a") print 0.5; else print ($1+0)}')

# Detection logic with filter detection
suspicious_count=0
reasons=()

# Check if we have meaningful frequency data (not all -100.0)
has_meaningful_data=false
if awk -v mid="$mid_num" -v high1="$high1_num" -v high2="$high2_num" \
       'BEGIN{exit !(mid > -99 || high1 > -99 || high2 > -99)}' 2>/dev/null; then
  has_meaningful_data=true
fi



# Only run frequency-based detection if we have meaningful data
if [[ "$has_meaningful_data" == "true" ]]; then
  # Improved detection using frequency gaps (like the reference script)
  # Check for lossy compression patterns: high bands heavily attenuated relative to mids
  
  # Strong lossy indicator: high bands are heavily attenuated (18-22dB gaps)
  if awk -v g1="$gap_high1" -v g2="$gap_high2" 'BEGIN{exit (g1>=18 || g2>=22)}' 2>/dev/null; then
    suspicious_count=$((suspicious_count + 1))
    reasons+=("High-frequency bands heavily attenuated (${gap_high1}dB, ${gap_high2}dB gaps - classic lossy compression)")
  fi
  
  # Check for missing ultrasonic content
  if awk -v u="$ultra_num" -v mid="$mid_num" -v high1="$high1_num" \
         'BEGIN{exit (mid > -99 && high1 > -99 && u > -70)}' 2>/dev/null; then
    suspicious_count=$((suspicious_count + 1))
    reasons+=("No ultrasonic content above ${ultra_freq}Hz (${ultra_num} dBFS)")
  fi
else
  # Check for complete absence of high-frequency content (strong lossy indicator)
  if awk -v mid="$mid_num" -v high1="$high1_num" -v high2="$high2_num" \
         -v ultra="$ultra_num" \
         'BEGIN{exit !(mid < -99 && high1 < -99 && high2 < -99 && ultra < -99)}' 2>/dev/null; then
    suspicious_count=$((suspicious_count + 1))
    reasons+=("Complete absence of high-frequency content (strong lossy transcode indicator)")
  fi
fi

# Check for over-compression
crest_factor=$(awk -v p="$peak_num" -v r="$rms_num" 'BEGIN{print (p-r)}' 2>/dev/null || echo "0")
if awk -v c="$crest_factor" 'BEGIN{exit (c > 8)}' 2>/dev/null; then
  suspicious_count=$((suspicious_count + 1))
  reasons+=("Low dynamic range (crest factor: ${crest_factor} dB)")
fi

# Check for suspicious stereo correlation
if (( channels == 2 )) && awk -v s="$stereo_num" 'BEGIN{exit (s < 0.98)}' 2>/dev/null; then
  suspicious_count=$((suspicious_count + 1))
  reasons+=("Very high stereo correlation (${stereo_corr})")
fi

# ----- Hi-res classification -----
bit_depth="16"
case "$sample_fmt" in
  s24*|s32*) bit_depth="24" ;;
  flt*) bit_depth="32" ;;
esac

hires_class="STANDARD RESOLUTION"
if (( sample_rate > 48000 )) || [[ "$bit_depth" != "16" ]]; then
  hires_class="HI-RES AUDIO"
fi

# ----- Final verdict (updated for more detection methods) -----
verdict="AUTHENTIC LOSSLESS"
confidence="HIGH"

# Check for the strongest lossy indicators first
has_strong_lossy_indicator=false
for reason in "${reasons[@]}"; do
  if [[ "$reason" == *"Complete absence of high-frequency content"* ]]; then
    has_strong_lossy_indicator=true
    break
  fi
done

# Special handling for high sample rate files (96kHz+)
# These files might have different frequency characteristics
if (( sample_rate >= 96000 )) && [[ "$has_strong_lossy_indicator" == "true" ]]; then
  # For 96kHz+ files, be more cautious about frequency analysis
  # The bandpass filters might not work properly with high sample rates
  verdict="POSSIBLE LOSSY TRANSCODE"
  confidence="LOW"
elif [[ "$has_strong_lossy_indicator" == "true" ]]; then
  # Complete absence of high-frequency content is a very strong indicator for standard sample rates
  verdict="LIKELY LOSSY TRANSCODE"
  confidence="HIGH"
elif (( suspicious_count == 1 )); then
  verdict="POSSIBLE LOSSY TRANSCODE"
  confidence="MEDIUM"
elif (( suspicious_count == 2 )); then
  verdict="LIKELY LOSSY TRANSCODE"
  confidence="MEDIUM"
elif (( suspicious_count >= 3 )); then
  verdict="LIKELY LOSSY TRANSCODE"
  confidence="HIGH"
fi

# ----- Generate spectrograms (optional) -----
base="${f%.*}"
spec_file="${base}_spectrum.png"

# Only generate spectrogram if explicitly requested or if file is small
if [[ "${2:-}" == "--spectrogram" ]] || (( dur_int < 300 )); then
  echo "Generating spectrogram..."
  if have sox; then
    echo "Using SoX for high-quality spectrogram..."
    timeout 60s sox "$f" -n remix - spectrogram -o "$spec_file" -x 1200 -y 600 -z 120 -l -t "$f" 2>/dev/null || {
      echo "SoX spectrogram failed, trying FFmpeg..."
      timeout 60s ffmpeg -v error -y -i "$f" -lavfi "showspectrumpic=s=1200x600:legend=1:scale=log" "$spec_file" 2>/dev/null || echo "Both SoX and FFmpeg spectrograms failed"
    }
  else
    echo "Using FFmpeg for spectrogram..."
    timeout 60s ffmpeg -v error -y -i "$f" -lavfi "showspectrumpic=s=1200x600:legend=1:scale=log" "$spec_file" 2>/dev/null || echo "FFmpeg spectrogram failed or timed out"
  fi
else
  echo "Skipping spectrogram generation (use --spectrogram to force)"
fi

# ----- Results -----
echo
echo "=== DETAILED FREQUENCY ANALYSIS =================="
echo "File Format: ${codec} ${sample_rate}Hz/${bit_depth}-bit ${channels}-channel"
echo
echo "Frequency Band Analysis (dBFS):"
echo "  Mid frequencies (2-4kHz):   ${rms_mid}"
echo "  High frequencies (10-14kHz): ${rms_high1}"
echo "  Very high frequencies (16-20kHz): ${rms_high2}"
echo "  Ultrasonic (>${ultra_freq}Hz):      ${rms_ultra}"
echo
echo "Frequency Gap Analysis:"
echo "  Mid → High (10-14kHz):      ${gap_high1} dB"
echo "  Mid → Very High (16-20kHz): ${gap_high2} dB"
echo
echo "Dynamic Range:"
echo "  Peak level:                 ${peak_level} dBFS"
echo "  RMS level:                  ${rms_overall} dBFS"
echo "  Crest factor:               ${crest_factor} dB"
echo "  Stereo correlation:         ${stereo_corr}"
echo
echo "Suspicious Indicators Found: ${suspicious_count}"
for reason in "${reasons[@]}"; do
  echo "  - $reason"
done
echo
echo "=== FINAL VERDICT =================================="
echo "Classification: $verdict"
echo "Audio Quality:  $hires_class (${sample_rate}Hz/${bit_depth}-bit)"
echo "Confidence:     $confidence"
echo "Flags:          ${suspicious_count}/7"
if [[ -f "$spec_file" ]]; then
  echo "Spectrogram:    $spec_file"
else
  echo "Spectrogram:    Not generated (use --spectrogram to force)"
fi
echo "=================================================="
