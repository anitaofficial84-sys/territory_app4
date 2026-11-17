# Territory changelog

## 0.4.1+10
- GPS outlier checks now compare consecutive raw GPS fixes before smoothing.
- Rejects non-monotonic GPS timestamps.
- Prevents a rejected smoothed segment from leaving the smoother in a changed state.
- Keeps the existing Territory interface and gameplay concept unchanged.
