// Based on iNiR by snowarch (https://github.com/snowarch/inir).
// Modified for Dynamic You. See NOTICE and LICENSE in this directory.
pragma Singleton
import QtQuick

QtObject {
    function smooth(values: var, t: real): real {
        const n = values.length
        if (n === 0)
            return 0
        const x = t * n - 0.5
        if (x <= 0)
            return values[0]
        if (x >= n - 1)
            return values[n - 1]
        const i = Math.floor(x)
        const f = x - i
        const p0 = values[i]
        const p1 = values[i + 1]
        const m0 = (p1 - values[Math.max(0, i - 1)]) / (i > 0 ? 2 : 1)
        const m1 = (values[Math.min(n - 1, i + 2)] - p0) / (i + 2 < n ? 2 : 1)
        const f2 = f * f
        const f3 = f2 * f
        return (2 * f3 - 3 * f2 + 1) * p0 + (f3 - 2 * f2 + f) * m0 + (-2 * f3 + 3 * f2) * p1 + (f3 - f2) * m1
    }
    function unwidowed(text: string): string {
        return String(text ?? "").replace(/ (\S{1,12})$/, "\u00a0$1");
    }

}
