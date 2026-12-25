// WECS/DHM (1990) regional method for ungauged catchments in Nepal, as reproduced in
// "Civil Works Guidelines for Micro-Hydropower in Nepal", Appendix A (printed pp. 144-147: A.1.1-A.1.3, Table A3, design example).
// Checked against that appendix and against the open-source nepalHydro package (MIT); both reproduce the appendix's
// Solu Khola example (A 330 km2, A5000 308.5 km2, A3000 97.7 km2, MWI 1500: Jan 3.88, Aug 52.45, Q40 9.47, Q80 3.00, Q100 1.78 m3/s).
// Q80: the printed equation is garbled (it gives about 18 m3/s for the example); the form below (area below 5,000 m + 1 only)
// reproduces the printed result 3.00. Q40 is printed only in the design example.
// Form: Q = C * product(X[k] ^ p) with A = whole basin, A5000 / A3000 = basin below 5,000 / 3,000 m (each + 1), MWI in mm.
// Flow-duration lines are ln Q = c + a ln X + b ln MWI, so C = e^c.
window.WECS_DHM = {
  source: 'WECS/DHM (1990), as given in the Civil Works Guidelines for Micro-Hydropower in Nepal, Appendix A',
  addOne: true,
  monthly: {
    Jan: { C: 0.01423, a: { A5000: 0.9777 } },
    Feb: { C: 0.01219, a: { A5000: 0.9766 } },
    Mar: { C: 0.009988, a: { A5000: 0.9948 } },
    Apr: { C: 0.007974, a: { A5000: 1.0435 } },
    May: { C: 0.008434, a: { A5000: 1.0898 } },
    Jun: { C: 0.006943, a: { A: 0.9968, MWI: 0.2610 } },
    Jul: { C: 0.02123, a: { A5000: 1.0093, MWI: 0.2523 } },
    Aug: { C: 0.02548, a: { A5000: 0.9963, MWI: 0.2620 } },
    Sep: { C: 0.01677, a: { A5000: 0.9894, MWI: 0.2878 } },
    Oct: { C: 0.009724, a: { A5000: 0.9880, MWI: 0.2508 } },
    Nov: { C: 0.001760, a: { A: 0.9605, MWI: 0.3910 } },
    Dec: { C: 0.001485, a: { A: 0.9536, MWI: 0.3607 } }
  },
  fdc: {
    '0':   { C: Math.exp(-3.5346), a: { A5000: 0.9398, MWI: 0.3739 } },
    '5':   { C: Math.exp(-3.4978), a: { A5000: 0.9814, MWI: 0.2670 } },
    '20':  { C: Math.exp(-5.4357), a: { A: 0.9824, MWI: 0.4408 } },
    '40':  { C: Math.exp(-5.9543), a: { A: 1.0070, MWI: 0.3231 } },
    '60':  { C: Math.exp(-6.4846), a: { A: 1.0004, MWI: 0.3016 } },
    '80':  { C: Math.exp(-4.8508), a: { A5000: 1.0375 } },
    '95':  { C: Math.exp(-5.4716), a: { A5000: 1.0776 } },
    '100': { f: 'sqsq', c: -0.09892, k: 0.08149, x: 'A5000' }   // Q = (c + k * sqrt(A5000 + 1))^2
  },
  // instantaneous flood peaks: Q = alpha * (A3000 + 1)^beta for T = 2 and 100 years; other return periods log-normal between them
  flood: { 2: { C: 1.8767, a: { A3000: 0.8783 } }, 100: { C: 14.630, a: { A3000: 0.7342 } } }
};
