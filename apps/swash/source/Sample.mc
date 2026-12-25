// Installed by designs/gen_opus.py from designs/texture/mc/Sample.mc, with the day's pages; change it there, never in an app.
import Toybox.Lang;
// The sample builds' page (sample*.jungle): what the simulator shows for
// the design captures and the store's pictures, in place of the clock.
// [the hour, the minute, 12-hour, standby, ms into a flutter to the next
// colouring (-1: none), the colouring (-1: as set), and where there is a
// seventh, ms into this minute's digits turning from the minute before's].
// Each sample jungle
// keeps its own page and leaves out the others.
(:sample, :restshot)
module Sample {
    const PAGE = [12, 38, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :standbyshot)
module Sample {
    const PAGE = [12, 38, false, true, -1, -1] as Array<Number or Boolean>;
}
(:sample, :fluttershot)
module Sample {
    const PAGE = [12, 38, false, false, 630, -1] as Array<Number or Boolean>;
}
(:sample, :aloneshot)
module Sample {
    const PAGE = [9, 7, true, false, -1, 2] as Array<Number or Boolean>;
}
(:sample, :turnshot)
module Sample {
    const PAGE = [12, 40, false, false, -1, -1, 520] as Array<Number or Boolean>;
}
// and the light at two more hours of the day
(:sample, :lowshot)
module Sample {
    const PAGE = [17, 52, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :nightshot)
module Sample {
    const PAGE = [21, 5, false, false, -1, -1] as Array<Number or Boolean>;
}
// and what only this face does, at five more moments of it
(:sample, :tide00shot)
module Sample {
    const PAGE = [12, 0, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :tide14shot)
module Sample {
    const PAGE = [12, 14, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :tide26shot)
module Sample {
    const PAGE = [12, 26, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :tide48shot)
module Sample {
    const PAGE = [12, 48, false, false, -1, -1] as Array<Number or Boolean>;
}
(:sample, :tide59shot)
module Sample {
    const PAGE = [12, 59, false, false, -1, -1] as Array<Number or Boolean>;
}
