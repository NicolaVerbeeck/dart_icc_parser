# Test profiles from iccDEV

These profiles come from [iccDEV](https://github.com/InternationalColorConsortium/iccDEV),
the International Color Consortium's reference implementation, at commit
`909e26d47443bd5786667d7f6f1a431f9c10000b`. They are distributed under the
BSD 3-Clause licence in [LICENSE.md](LICENSE.md), copyright International
Color Consortium. They are test data only: `test/` is not published to
pub.dev.

| File | Source in iccDEV | What it is |
| --- | --- | --- |
| `gamma-*.icc` | `.github/ci/regression/` | v2.1 RGB matrix/TRC, one-entry gamma curves (u8Fixed8) |
| `para-gamma-2.4.icc` | `.github/ci/regression/` | v4.4 RGB matrix/TRC, parametric curves |
| `v5dspobs-lcddisplay.icc` | `.github/ci/test-data/` | v4.0 RGB matrix/TRC, sampled curves and a `chad` tag |
| `cmm-namedcolor-v4.icc` | `.github/ci/test-data/` | v4.2 named colour profile (`ncl2`), built from `xml/NamedColorV4.xml` |
| `v2CmykLut16.icc` | `Testing/V2/v2CmykLut16.xml` | v2.1 CMYK output profile, lut16 (`mft2`), Lab PCS |
| `v2GrayTRC.icc` | `Testing/V2/v2GrayTRC.xml` | v2.1 gray display profile, XYZ PCS |
| `v2GrayTRCLab.icc` | `Testing/V2/v2GrayTRCLab.xml` | v2.1 gray display profile, Lab PCS |
| `v2RgbLut8.icc` | `Testing/V2/v2RgbLut8.xml` | v2.1 RGB display profile, lut8 (`mft1`), Lab PCS |
| `v2RgbMatrixTRC.icc` | `Testing/V2/v2RgbMatrixTRC.xml` | v2.1 RGB matrix/TRC |
| `malformed/*.icc` | `.github/ci/regression/`, `.github/ci/test-data/` | Malformed and fuzzer-found profiles, for robustness tests |

The `v2*.icc` profiles were compiled from the XML sources in `xml/` with
iccDEV's `iccFromXml`:

```sh
iccFromXml xml/v2CmykLut16.xml v2CmykLut16.icc
```

Two fuzz profiles of iccDEV, `fuzz-abst-a044ff69.icc` and
`fuzz-spac-07e1d6e1.icc`, are left out on purpose: they carry third-party
copyright text.
