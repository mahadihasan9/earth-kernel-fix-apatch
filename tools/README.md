KernelPatch verification tools (kptools-linux, kpimg-linux)
===========================================================

The binaries are NOT committed to this repository; .gitignore excludes them.
Download the release that matches the APatch app installed on the device
(0.13.9 was used for the device):

  https://github.com/bmax121/KernelPatch/releases

The 0.13.9 Linux `kptools-linux` binary is built for x86-64-v3 (AVX2/BMI2) and
refuses to start on older CPUs with "CPU ISA level is lower than required".
On such a host use the 0.13.8 release instead: it is built for
x86-64-baseline and verifies the same kernel. Keep `kptools-linux` and
`kpimg-linux` from the same release together.

Then either unpack them here as tools/kptools-linux and tools/kpimg-linux,
or point the verifier at them explicitly:

  KPTOOLS=/path/to/kptools-linux scripts/verify-patch.sh

scripts/verify-patch.sh also falls back to /tmp/opencode/kp/ (the location used
during the original build) and requires kpimg-linux to sit next to kptools.

The tools are part of KernelPatch, which is licensed under GPL-2.0.
