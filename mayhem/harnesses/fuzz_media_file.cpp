// Fuzzes video-compare's media path (AFL++ file-input target: `fuzz_media_file <file>`).
// The input is passed as both LEFT and RIGHT, as in `video-compare FILE FILE`. main() builds the
// config and constructs VideoCompare, which opens and probes the file (Demuxer, incl. per-stream
// option handling), opens the decoder (VideoDecoder), builds the filter graph with automatic
// deinterlace/DAR/rotation/colorimetry/tone-mapping filters (VideoFilterContext, VideoFilterer),
// sizes the canvas, creates the FormatConverters, derives durations and prints the input
// info/metadata. It stops at Display (see vc_harness_common.h).
//
// Why AFL (one process per input) and not libFuzzer: when Demuxer/VideoDecoder/VideoFilterer
// throw on a malformed file, upstream leaks the FFmpeg contexts they had opened (open file,
// worker threads). In a persistent libFuzzer process those pile up (thousands of threads within
// a minute) until it runs out of memory; a fresh process per input keeps every input independent.
#include "vc_harness_common.h"

int main(int argc, char** argv) {
  if (argc < 2) {
    fprintf(stderr, "usage: %s MEDIA_FILE\n", argv[0]);
    return 2;
  }
  // A video driver SDL does not have: Display throws right after the media pipeline.
  setenv("SDL_VIDEODRIVER", "mayhem-no-display", 1);
  setenv("SDL_AUDIODRIVER", "dummy", 1);
  return vc_fuzz::run_main({"video-compare", "--no-auto-options-file", argv[1], argv[1]}) == 0 ? 0 : 1;
}
