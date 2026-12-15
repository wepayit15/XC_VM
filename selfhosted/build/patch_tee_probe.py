#!/usr/bin/env python3
"""Self-hosted v008: with fanout on, a live stream's ffmpeg writes through the
tee muxer (HLS on disk + the daemon's ingest socket). Unlike the plain hls
muxer, tee refuses video whose picture size the input probe did not find
("[tee] dimensions not set" / "Could not write header ... Invalid argument"),
so a source that starts mid-GOP with a small on-demand probesize (e.g. 256000)
died about 1 s after launch and the panel logged START FAILED. The same command
without tee runs fine, which is why fanout off "looked better".

Only on the tee path, the input probe gets a floor of 10 MB / 10 s. ffmpeg stops
probing as soon as it has the stream parameters, so a normal source starts no
later; an awkward one waits for its next keyframe instead of failing."""
import sys
R = sys.argv[1].rstrip('/') + '/'
p = R + 'src/Domain/Stream/StreamProcess.php'
s = open(p).read()
old = "\t\t$rAnalyseDuration = $data['analyseDuration'];\n"
new = old + (
    "\t\t// Self-hosted: the tee muxer (fanout ingest) fails on video whose size the\n"
    "\t\t// probe did not find; give the probe room to reach a keyframe with SPS.\n"
    "\t\tif (empty($data['delayActive']) && !empty($data['ingestSock'])) {\n"
    "\t\t\t$rProbesize = max(intval($rProbesize), 10000000);\n"
    "\t\t\t$rAnalyseDuration = max(intval($rAnalyseDuration), 10000000);\n"
    "\t\t}\n")
if s.count(old) != 1 or 'tee muxer (fanout ingest)' in s:
    sys.exit("MISMATCH StreamProcess.php")
open(p, 'w').write(s.replace(old, new, 1))
print("ALL OK")
