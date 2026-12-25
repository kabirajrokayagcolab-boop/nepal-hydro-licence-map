// Template for the WECS/DHM (1990) flow estimate in Project check.
// Copy this file to data/wecs_dhm.js and fill in the coefficients from your copy of the report.
// Each estimate is  Q = C * A3000^a * MWI^b ... : every key in "a" is a variable raised to that power.
// Variables available: A (whole catchment, km2), A3000 / A5000 (catchment below 3,000 / 5,000 m, km2), MWI (monsoon wetness index, mm, typed by the user).
// Leave out any month or exceedance you do not have; the page shows only what is given.
window.WECS_DHM = {
  source: 'WECS/DHM (1990), Methodologies for estimating hydrologic characteristics of ungauged locations in Nepal',
  addOne: true,               // true if the report's equations use (A3000 + 1)
  monthly: {
    // Jan: { C: 0, a: { A3000: 0 } },
    // ...
    // Jun: { C: 0, a: { A3000: 0, MWI: 0 } },
  },
  fdc: {
    // '40': { C: 0, a: { A3000: 0, MWI: 0 } },
    // '65': { C: 0, a: { A3000: 0, MWI: 0 } },
  }
};
