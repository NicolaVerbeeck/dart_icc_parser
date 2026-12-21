# Golden values from iccDEV

The tests in `test/golden` compare this library with
[iccDEV](https://github.com/InternationalColorConsortium/iccDEV), the ICC's
reference implementation, on the cases in `cases.dart`. The expected values
live in `test/resources/golden/expected.json` and are produced by iccDEV's
`iccApplyNamedCmm`.

## Build iccDEV once

```sh
brew install nlohmann-json libxml2   # macOS; see iccDEV's docs/build.md
git clone https://github.com/InternationalColorConsortium/iccDEV.git
cd iccDEV
CMAKE_PREFIX_PATH=/opt/homebrew/opt/libxml2:/opt/homebrew cmake -S Build/Cmake -B build \
  -DCMAKE_BUILD_TYPE=Release -DENABLE_WXWIDGETS=OFF -DENABLE_TESTS=OFF \
  -DENABLE_IMAGE_TOOLS=OFF -DENABLE_SHARED_LIBS=OFF -DENABLE_STATIC_LIBS=ON
cmake --build build --parallel
```

## Scripts

| Script | What it does |
| --- | --- |
| `generate.dart --iccdev <build>` | Writes the synthetic profiles of `profiles.dart` to `test/resources/golden`, validates them with `iccDumpProfile -v`, runs every case through iccDEV and writes `expected.json` |
| `report.dart [filter]` | Runs every case through this library, including the ones the tests skip, and prints how far each is from iccDEV |
| `check_chain.dart --iccdev <build> <profile>:<intent>:<in\|out> ...` | Compares any chain of local profiles with iccDEV on a dense grid; for profiles that cannot be committed |

Values are exchanged in the encoding of the API: device values in 0..1, Lab in
the v4 PCS encoding (L/100, (a+128)/255, (b+128)/255) and XYZ as plain values.

Cases this library does not match yet are listed, with their cause, in
`_knownFailures` of `test/golden/iccdev_golden_test.dart`. A fix removes its
entries; `report.dart` shows which cases it fixed.
