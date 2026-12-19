package main

import "time"

// MPEG-TS helpers: just enough of ISO/IEC 13818-1 to find the program tables,
// the video PID, keyframes and PTS — what joining a viewer cleanly and cutting
// HLS segments needs. Packets are never rewritten.

const tsPacket = 188

type tsInfo struct {
	pmtPID   int
	videoPID int
	vType    byte // stream_type of the video PID (0x1b H.264, 0x24 HEVC, 0x02 MPEG-2 …)
	pat      []byte
	pmt      []byte
	// sawClean: a keyframe carrying its parameter sets has been seen (open-1.1.6).
	// From then on only such keyframes are join points: see stream.go.
	sawClean   bool
	firstKeyAt time.Time // the feed's first flagged keyframe
}

func pid(p []byte) int         { return int(p[1]&0x1f)<<8 | int(p[2]) }
func pusi(p []byte) bool       { return p[1]&0x40 != 0 }
func hasPayload(p []byte) bool { return p[3]&0x10 != 0 }
func hasAdapt(p []byte) bool   { return p[3]&0x20 != 0 }
func adaptLen(p []byte) int    { return int(p[4]) }

// payloadStart returns the offset of the packet payload, or -1.
func payloadStart(p []byte) int {
	if !hasPayload(p) {
		return -1
	}
	off := 4
	if hasAdapt(p) {
		off += 1 + adaptLen(p)
	}
	if off >= tsPacket {
		return -1
	}
	return off
}

// randomAccess reports the adaptation field's random_access_indicator.
func randomAccess(p []byte) bool {
	return hasAdapt(p) && adaptLen(p) > 0 && p[5]&0x40 != 0
}

// sectionPayload returns the PSI section of a PUSI packet (after pointer_field).
func sectionPayload(p []byte) []byte {
	off := payloadStart(p)
	if off < 0 || !pusi(p) {
		return nil
	}
	ptr := int(p[off])
	off += 1 + ptr
	if off >= tsPacket {
		return nil
	}
	return p[off:]
}

// parsePAT returns the first program's PMT PID, or -1.
func parsePAT(p []byte) int {
	s := sectionPayload(p)
	if len(s) < 12 || s[0] != 0x00 {
		return -1
	}
	secLen := int(s[1]&0x0f)<<8 | int(s[2])
	end := 3 + secLen - 4
	if end > len(s) {
		end = len(s)
	}
	for i := 8; i+4 <= end; i += 4 {
		prog := int(s[i])<<8 | int(s[i+1])
		if prog != 0 {
			return int(s[i+2]&0x1f)<<8 | int(s[i+3])
		}
	}
	return -1
}

// parsePMT returns the video PID and its stream type, or -1.
func parsePMT(p []byte) (int, byte) {
	s := sectionPayload(p)
	if len(s) < 12 || s[0] != 0x02 {
		return -1, 0
	}
	secLen := int(s[1]&0x0f)<<8 | int(s[2])
	end := 3 + secLen - 4
	if end > len(s) {
		end = len(s)
	}
	infoLen := int(s[10]&0x0f)<<8 | int(s[11])
	i := 12 + infoLen
	for i+5 <= end {
		st := s[i]
		epid := int(s[i+1]&0x1f)<<8 | int(s[i+2])
		esLen := int(s[i+3]&0x0f)<<8 | int(s[i+4])
		switch st {
		case 0x01, 0x02, 0x10, 0x1b, 0x24, 0x42, 0xea:
			return epid, st
		}
		i += 5 + esLen
	}
	return -1, 0
}

// pesPTS returns the PTS (90 kHz) of a PES starting in this packet.
func pesPTS(p []byte) (int64, bool) {
	off := payloadStart(p)
	if off < 0 || !pusi(p) || off+14 > tsPacket {
		return 0, false
	}
	b := p[off:]
	if b[0] != 0 || b[1] != 0 || b[2] != 1 {
		return 0, false
	}
	if b[7]&0x80 == 0 {
		return 0, false
	}
	pts := int64(b[9]&0x0e)<<29 | int64(b[10])<<22 | int64(b[11]&0xfe)<<14 | int64(b[12])<<7 | int64(b[13])>>1
	return pts, true
}

// nalKeyframe scans the start of a video PES for an IDR (H.264), an IRAP
// (HEVC) or a sequence header (MPEG-2): the fallback when a muxer does not
// set random_access_indicator.
func nalKeyframe(p []byte, st byte) bool {
	off := payloadStart(p)
	if off < 0 || off+9 > tsPacket {
		return false
	}
	b := p[off:]
	if b[0] != 0 || b[1] != 0 || b[2] != 1 {
		return false
	}
	hdr := 9 + int(b[8])
	if hdr >= len(b) {
		return false
	}
	es := b[hdr:]
	for i := 0; i+3 < len(es); i++ {
		if es[i] != 0 || es[i+1] != 0 || es[i+2] != 1 {
			continue
		}
		n := es[i+3]
		switch st {
		case 0x1b:
			t := n & 0x1f
			if t == 5 || t == 7 {
				return true
			}
		case 0x24:
			t := (n >> 1) & 0x3f
			if (t >= 16 && t <= 21) || t == 32 || t == 33 {
				return true
			}
		case 0x01, 0x02:
			if n == 0xb3 {
				return true
			}
		}
	}
	return false
}

// carriesParamSets reports whether a video PES's first packet holds what a
// decoder needs to start from it: SPS for H.264 (NAL 7), VPS/SPS for HEVC (32,
// 33), a sequence header for MPEG-2. open-1.1.6: an encoder flags open-GOP
// recovery-point I-frames as keyframes too (random_access_indicator set, SEI
// recovery point, no SPS/PPS, no IDR: seen on UK: ITV 2 FHD, 4 of 11 keyframes
// in 12 s). A viewer started there gets sound at once and no picture until the
// next IDR, and some STB decoders stay black.
func carriesParamSets(p []byte, st byte) bool {
	off := payloadStart(p)
	if off < 0 || off+9 > tsPacket {
		return false
	}
	b := p[off:]
	if b[0] != 0 || b[1] != 0 || b[2] != 1 {
		return false
	}
	hdr := 9 + int(b[8])
	if hdr >= len(b) {
		return false
	}
	es := b[hdr:]
	for i := 0; i+3 < len(es); i++ {
		if es[i] != 0 || es[i+1] != 0 || es[i+2] != 1 {
			continue
		}
		n := es[i+3]
		switch st {
		case 0x1b:
			if n&0x1f == 7 {
				return true
			}
		case 0x24:
			if t := (n >> 1) & 0x3f; t == 32 || t == 33 {
				return true
			}
		case 0x01, 0x02:
			if n == 0xb3 {
				return true
			}
		default:
			return true // a codec not inspected here: trust the flag, as before
		}
	}
	return false
}

// ptsDiff is b-a in seconds, across the 33-bit wrap.
// ptsJumped: b is behind a, or more than maxSec ahead of it (mod 2^33).
func ptsJumped(a, b int64, maxSec float64) bool {
	d := (b - a) & ((1 << 33) - 1)
	return d > 1<<32 || float64(d)/90000.0 > maxSec
}

func ptsDiff(a, b int64) float64 {
	d := (b - a) & ((1 << 33) - 1)
	if d > 1<<32 {
		return 0
	}
	return float64(d) / 90000.0
}
