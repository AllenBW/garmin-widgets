// Installed by designs/gen_classic.py from designs/classic/faces/gibbous/SampleNights.mc; change it there, never in an app.
import Toybox.Lang;

// The Moon on five other nights, for the store's pictures: a sample page each
// (Sample.mc), with the moment the Moon is worked out for at its end. The page
// at rest is 28 December 2026, four days past full.
(:sample, :moon1shot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1, 1798977600] as Array<Number>;       // 3 January 2027, all but gone
}
(:sample, :moon2shot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1, 1799668800] as Array<Number>;       // 11 January, a young Moon
}
(:sample, :moon3shot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1, 1800014400] as Array<Number>;       // 15 January, the first quarter
}
(:sample, :moon4shot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1, 1800360000] as Array<Number>;       // 19 January, three days before full
}
(:sample, :moon5shot)
module Sample {
    const PAGE = [10, 9, 36000, 0, -1, -1, -1, 1800619200] as Array<Number>;       // 22 January, full
}
