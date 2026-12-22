// Installed by designs/gen_texture.py from designs/texture/mc/Sample.mc; change it there, never in an app.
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
    const PAGE = [12, 38, false, false, 828, -1] as Array<Number or Boolean>;
}
(:sample, :aloneshot)
module Sample {
    const PAGE = [9, 7, true, false, -1, 2] as Array<Number or Boolean>;
}
(:sample, :turnshot)
module Sample {
    const PAGE = [12, 40, false, false, -1, -1, 780] as Array<Number or Boolean>;
}
// and an eighth: -3, a minute that changes every two seconds, this one and the next turn about
(:sample, :motionshot)
module Sample {
    const PAGE = [12, 38, false, false, -1, -1, -1, -3] as Array<Number or Boolean>;
}
