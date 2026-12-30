// Installed by designs/gen_classic.py from designs/classic/mc/Sample.mc; change it there, never in an app.
import Toybox.Lang;

// The sample builds' pages (sample*.jungle): what the simulator shows for the
// design captures and the store's pictures, in place of the clock.
// [the hour, the minute, ms into it, 1 for standby, the second hand (Seconds'
// SWEEP, TICK, OFF; -1: as set), the dial (-1: as set), the look (-1: as
// set)]. Each sample jungle keeps its own page and leaves out the others.
(:sample, :restshot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1] as Array<Number>;     // as the settings have it: the store's pictures of each
}
(:sample, :secondshot)
module Sample {
    const PAGE = [1, 52, 24400, 0, 0, 1, -1] as Array<Number>;
}
(:sample, :thirdshot)
module Sample {
    const PAGE = [7, 24, 5200, 0, 0, Face.FINISHES - 1, -1] as Array<Number>;
}
(:sample, :crossshot)
module Sample {
    const PAGE = [6, 33, 18000, 0, 0, 0, -1] as Array<Number>;       // the second hand over both the others
}
(:sample, :brightshot)
module Sample {
    const PAGE = [10, 9, 36000, 0, 0, -1, 1] as Array<Number>;
}
(:sample, :lowshot)
module Sample {
    const PAGE = [10, 9, 36000, 0, 0, -1, 2] as Array<Number>;
}
(:sample, :standbyshot)
module Sample {
    const PAGE = [10, 9, 0, 1, 0, 0, -1] as Array<Number>;
}
