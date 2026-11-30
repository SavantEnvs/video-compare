// Fuzzes video-compare's command-line surface: the bytes are an --options-file, which main()
// tokenizes (tokenize_command_line_options), merges into argv and parses with argagg and the
// hand-written spec parsers (-w/--window-size, -t/--time-shift, --conversion-size, -m, -T/-M,
// -L/-R, -B, --demuxer/--decoder/--hwaccel specs, color specs, scope options, right-video specs,
// placeholders, --find-* searches). The two positional files do not exist, so a run that gets
// past option parsing ends at avformat_open_input; options that name real inputs end at
// Display (see vc_harness_common.h).
#include "vc_harness_common.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
  vc_fuzz::init_environment();
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  vc_fuzz::write_scratch(data, size);
  vc_fuzz::run_main({"video-compare", "--no-auto-options-file", "--options-file", vc_fuzz::scratch_path().c_str(), "mayhem-missing-left.mp4", "mayhem-missing-right.mp4"});
  return 0;
}
