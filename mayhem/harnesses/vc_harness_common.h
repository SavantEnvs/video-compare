// Shared plumbing for the video-compare fuzz harnesses.
//
// Both harnesses drive the real program entry point: src/main.cpp is compiled with
// -Dmain=vc_main, so every input goes through main()'s option parsing, placeholder resolution
// and (for media) the VideoCompare constructor: Demuxer -> VideoDecoder -> VideoFilterer ->
// FormatConverter -> input info dump.
//
// The GUI playback loop is never entered: SDL_VIDEODRIVER names a driver that does not exist,
// so Display's SDL_Init fails and throws std::runtime_error. The constructor creates Display
// only after the whole media pipeline above has run, and main() catches the exception and
// returns -1, exactly as it does for any other error.
//
// State kept across inputs, on purpose: one scratch file (rewritten for every input) and the
// environment set once in LLVMFuzzerInitialize. main() may also store --libvmaf-options in the
// VMAFCalculator singleton; that value is only read when a VMAF computation is triggered from
// the (unreached) playback loop, so it cannot change the result of a later input.
#pragma once

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unistd.h>

int vc_main(int argc, char** argv);

namespace vc_fuzz {

inline std::string& scratch_path() {
  static std::string path;
  return path;
}

inline void init_environment() {
  // A video driver SDL does not have: Display throws right after the media pipeline.
  setenv("SDL_VIDEODRIVER", "mayhem-no-display", 1);
  setenv("SDL_AUDIODRIVER", "dummy", 1);

  const char* tmpdir = getenv("TMPDIR");
  std::string tmpl = std::string(tmpdir && *tmpdir ? tmpdir : "/tmp") + "/vc-fuzz-XXXXXX";
  int fd = mkstemp(&tmpl[0]);
  if (fd < 0) {
    perror("mkstemp");
    abort();
  }
  close(fd);
  scratch_path() = tmpl;
}

inline void write_scratch(const uint8_t* data, size_t size) {
  FILE* f = fopen(scratch_path().c_str(), "wb");
  if (!f) {
    perror("fopen scratch");
    abort();
  }
  if (size && fwrite(data, 1, size, f) != size) {
    perror("fwrite scratch");
    abort();
  }
  fclose(f);
}

inline int run_main(std::initializer_list<const char*> args) {
  char* argv[16];
  int argc = 0;
  for (const char* a : args) {
    argv[argc++] = const_cast<char*>(a);
  }
  argv[argc] = nullptr;
  return vc_main(argc, argv);
}

}  // namespace vc_fuzz
