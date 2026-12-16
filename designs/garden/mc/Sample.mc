// Installed by designs/gen_garden.py from designs/garden/mc/Sample.mc; change it there, never in an app.
import Toybox.Lang;
// The sample builds' page (sample*.jungle): what the simulator shows for
// the design captures and the store's pictures, in place of the clock and
// the day's steps. [the time, the date, the steps, the goal, the day's
// number (it turns the line-up), night, standby, the region (-1: as set)].
// Each sample jungle keeps its own page and leaves out the others.
// The day's moments (morning, midday, the goal, the flower, night, standby) share one
// line-up, so the store's picture of a day is one garden growing.
// Standby is the flower's own minute after: the same garden gone dim (at
// 13:15 with 8,420 steps it ran the store's day backwards).
(:sample, :flowershot)
module Sample {
    const PAGE = ["16:20", "MON 14", 15600, 10000, @FLOWER_DAY@, false, false, -1] as Array<String or Number or Boolean>;
}
(:sample, :morningshot)
module Sample {
    const PAGE = ["7:40", "MON 14", 900, 10000, @FLOWER_DAY@, false, false, -1] as Array<String or Number or Boolean>;
}
(:sample, :middayshot)
module Sample {
    const PAGE = ["12:10", "MON 14", 5200, 10000, @FLOWER_DAY@, false, false, -1] as Array<String or Number or Boolean>;
}
(:sample, :goalshot)
module Sample {
    const PAGE = ["15:05", "MON 14", 10000, 10000, @FLOWER_DAY@, false, false, -1] as Array<String or Number or Boolean>;
}
(:sample, :nightshot)
module Sample {
    const PAGE = ["21:05", "MON 14", 15600, 10000, @FLOWER_DAY@, true, false, -1] as Array<String or Number or Boolean>;
}
(:sample, :standbyshot)
module Sample {
    const PAGE = ["16:21", "MON 14", 15600, 10000, @FLOWER_DAY@, false, true, -1] as Array<String or Number or Boolean>;
}
(:sample, :secondshot)
module Sample {
    const PAGE = ["15:30", "MON 14", 13400, 10000, 0, false, false, 1] as Array<String or Number or Boolean>;
}
