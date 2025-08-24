# Enhanced Lossless Detection Script

A sophisticated audio analysis tool designed to detect whether FLAC files are authentic lossless recordings or lossy transcodes disguised as lossless files.

## 🎯 Purpose

This script helps identify:
- **Authentic lossless files**: Original recordings in FLAC format
- **Lossy transcodes**: MP3/AAC files that have been converted to FLAC to hide their lossy nature
- **Filtered audio**: Files that have been processed to remove telltale lossy artifacts

## ✨ Features

### Advanced Detection Methods
- **Spectral Analysis**: Analyzes frequency content across multiple bands (14kHz-20kHz)
- **Filter Detection**: Identifies artificial low-pass filters commonly used to hide lossy artifacts
- **Dynamic Range Analysis**: Measures peak levels, RMS levels, and crest factor
- **Stereo Correlation**: Analyzes stereo channel relationships
- **Ultrasonic Content**: Checks for content above 20kHz (absent in most lossy formats)

### Technical Capabilities
- **FLAC Integrity Testing**: Verifies FLAC stream integrity
- **Hi-Res Audio Detection**: Identifies 24-bit and high sample rate files
- **Optional Spectrograms**: Generates visual frequency analysis (with timeout protection)
- **Robust Error Handling**: Graceful handling of corrupted or problematic files
- **Progress Feedback**: Real-time analysis progress updates

## 📋 Requirements

### Dependencies
Install these tools using Homebrew:
```bash
brew install ffmpeg sox flac
```

- **ffmpeg**: Audio analysis and processing
- **sox**: High-quality spectrogram generation
- **flac**: FLAC integrity testing

### System Requirements
- macOS (tested on macOS 14.6.0)
- zsh shell
- Sufficient disk space for spectrograms (optional)

## 🚀 Usage

### Basic Analysis
```bash
./checkflac.sh "path/to/audio.flac"
```

### Force Spectrogram Generation
```bash
./checkflac.sh "path/to/audio.flac" --spectrogram
```

### Example Output
```
=== Enhanced Lossless Detection: example.flac ===
Checking dependencies...
Dependencies OK.
Probing audio file...
File info: codec=flac sample_rate=44100Hz channels=2 sample_fmt=s16 duration=392.666667s bit_rate=N/A
Testing FLAC integrity...
FLAC stream OK.
Analyzing 30s window starting at 98s...
Performing detailed spectral analysis...
Spectral analysis complete.
Measuring dynamic range...
Dynamic range analysis complete.
Analyzing stereo characteristics...
Stereo analysis complete.
Computing detection results...
Skipping spectrogram generation (use --spectrogram to force)

=== DETAILED FREQUENCY ANALYSIS ==================
File Format: flac 44100Hz/16-bit 2-channel

Frequency Band Analysis (dBFS):
  Mid frequencies (4-12kHz):  -45.2
  14kHz band:                 -52.1
  15kHz band:                 -58.3
  16kHz band:                 -65.7
  17kHz band:                 -72.4
  18kHz band:                 -78.9
  19kHz band:                 -85.2
  20kHz band:                 -92.1

High-Frequency Cutoff Analysis:
  Content above 15.5kHz:      -61.2
  Content above 16.5kHz:      -68.7
  Content above 18.5kHz:      -81.3
  Content above 20.5kHz:      -95.8
  Ultrasonic (>20000Hz):      -98.4

Filter Detection Metrics:
  15→16kHz step:              6.2 dB
  16→17kHz step:              7.4 dB
  17→18kHz step:              6.5 dB

Dynamic Range:
  Peak level:                 -0.5 dBFS
  RMS level:                  -18.2 dBFS
  Crest factor:               17.7 dB
  Stereo correlation:         0.92

Suspicious Indicators Found: 0

=== FINAL VERDICT ==================================
Classification: AUTHENTIC LOSSLESS
Audio Quality:  STANDARD RESOLUTION (44100Hz/16-bit)
Confidence:     HIGH
Flags:          0/7
Spectrogram:    Not generated (use --spectrogram to force)
==================================================
```

## 🔍 Detection Logic

### Suspicious Indicators (7 total flags)

1. **Sharp 15-16kHz Low-Pass Filter**: Detects MP3 128kbps filtering patterns
2. **Sharp 16-17kHz Low-Pass Filter**: Detects MP3 160-192kbps filtering patterns  
3. **Sharp 18-19kHz Low-Pass Filter**: Detects high-quality MP3/AAC filtering
4. **Sharp 20kHz+ Low-Pass Filter**: Detects near-Nyquist artifact hiding
5. **Unnatural Frequency Steps**: Identifies digital filtering artifacts
6. **Missing Ultrasonic Content**: Detects lossy format limitations
7. **Low Dynamic Range**: Identifies over-compressed audio

### Classification System

| Suspicious Flags | Classification | Confidence |
|------------------|----------------|------------|
| 0 | AUTHENTIC LOSSLESS | HIGH |
| 1 | LIKELY AUTHENTIC LOSSLESS | MEDIUM |
| 2 | POSSIBLE LOSSY TRANSCODE | MEDIUM |
| 3+ | LIKELY LOSSY TRANSCODE | HIGH |

### Audio Quality Classification

- **STANDARD RESOLUTION**: 44.1kHz/16-bit
- **HI-RES AUDIO**: >48kHz or >16-bit

## 📊 Understanding the Analysis

### Frequency Band Analysis
- **Mid frequencies (4-12kHz)**: Core audio content
- **14kHz-20kHz bands**: High-frequency detail analysis
- **Above 15.5kHz, 16.5kHz, etc.**: Cutoff frequency detection
- **Ultrasonic (>20kHz)**: Content beyond human hearing range

### Filter Detection Metrics
- **Frequency steps**: Natural audio has gradual rolloff
- **Sharp drops**: Indicate artificial filtering
- **Step values**: Measured in dB between adjacent bands

### Dynamic Range
- **Peak level**: Maximum amplitude
- **RMS level**: Average amplitude
- **Crest factor**: Dynamic range indicator
- **Stereo correlation**: Channel relationship analysis

## ⚙️ Technical Details

### Analysis Window
- **Duration**: 30 seconds
- **Position**: 25% into the file (avoids intro/outro)
- **Purpose**: Representative sample for analysis

### Timeout Protection
- **FFmpeg operations**: 30-second timeout
- **Spectrogram generation**: 60-second timeout
- **Prevents hanging**: On corrupted or problematic files

### Error Handling
- **Graceful degradation**: Continues analysis even if some measurements fail
- **Default values**: Safe fallbacks for missing data
- **Robust parsing**: Handles various output formats

## 🎨 Spectrogram Generation

### Automatic Generation
- **Files <5 minutes**: Spectrograms generated automatically
- **Files ≥5 minutes**: Skipped unless `--spectrogram` flag used

### Output Format
- **SoX**: High-quality spectrograms (1200x600px)
- **FFmpeg**: Fallback option if SoX unavailable
- **File location**: Same directory as input file
- **Naming**: `{original_name}_spectrum.png`

## 🔧 Troubleshooting

### Common Issues

**"ffmpeg not found"**
```bash
brew install ffmpeg
```

**"sox not found"**
```bash
brew install sox
```

**"flac not found"**
```bash
brew install flac
```

**Script hangs during analysis**
- The script has timeout protection, but very large files may take time
- Use Ctrl+C to interrupt if needed
- Check available disk space for spectrograms

**All frequency measurements show -100.0**
- This is normal for files with limited high-frequency content
- The script correctly handles this case and won't generate false positives

### Performance Tips

- **Large collections**: Process files in batches
- **Spectrograms**: Only generate when needed (adds significant time)
- **Storage**: Ensure sufficient space for spectrogram files

## 📝 Examples

### Analyzing a Collection
```bash
# Find all FLAC files and analyze them
find /path/to/music -name "*.flac" -exec ./checkflac.sh {} \;

# Generate spectrograms for all files
find /path/to/music -name "*.flac" -exec ./checkflac.sh {} --spectrogram \;
```

### Batch Processing
```bash
# Create a script to process multiple files
for file in *.flac; do
    echo "Analyzing $file..."
    ./checkflac.sh "$file"
    echo "---"
done
```

## 🤝 Contributing

This script is designed for personal use but improvements are welcome:

1. Test with various audio files
2. Report false positives/negatives
3. Suggest additional detection methods
4. Improve error handling

## 📄 License

This script is provided as-is for educational and personal use.

## 🙏 Acknowledgments

- **FFmpeg**: Audio analysis capabilities
- **SoX**: High-quality spectrogram generation
- **FLAC**: Lossless audio format and tools

---

**Note**: This tool is designed to help identify lossy transcodes, but no detection method is 100% foolproof. Use the results as guidance, not absolute truth.
