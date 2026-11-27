/* ============================================================================
   ONE RESORT, ONE DAY, HOUR BY HOUR

   The spot-check behind every "why is this day rated that way" question. The
   model reduces a day to one row; this is the 24 hours it reduced.

   Set @Resort and @Date below. @Resort is a LIKE pattern, so 'Whistler%' is
   enough.

   WHAT TO READ. The lift day is 09:00-15:00 local and the LIFT column marks
   it -- everything the tiers test is computed from those seven rows and no
   others. FELT is apparent temperature, which is what every temperature rule
   in the model actually uses; AIR is the thermometer. The gap between them is
   wind chill, and it is often what puts a day under a floor: Whistler on
   2018-02-24 read 18F on the thermometer and 10F felt, and the 8F difference
   is the whole reason the day is not Good.

   OPAQUE is the greater of the low and mid layers, the same quantity the sky
   bands are cut from, with high cirrus excluded because you can ski under it.
   FLAT marks the hours low cloud is at or above 80%: more than half the lift
   day flagged is the flat-light failure.

   The 24-hour snow window the tiers use ends at the OPENING BELL, not at
   midnight, so a day's fresh-snow verdict is made from the previous
   afternoon and the night -- which is why the daily total at the bottom and
   ModelSnow24In in meteo.SkiDay are different numbers and should be.
   ============================================================================ */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
USE SKI_RESORT;

DECLARE @Resort nvarchar(100) = N'Whistler%',
        @Date   date          = '2018-02-24';

DECLARE @rid int = (SELECT TOP 1 ResortId FROM ref.Resort WHERE ResortName LIKE @Resort ORDER BY ResortName);
IF @rid IS NULL BEGIN RAISERROR('no resort matches that pattern', 16, 1); RETURN; END;
SELECT Resort = (SELECT ResortName FROM ref.Resort WHERE ResortId = @rid),
       [Date] = CONVERT(char(10), @Date, 120);

SELECT
    Hr    = RIGHT('0' + CONVERT(varchar(2), ObsHourOfDay), 2) + ':00',
    LIFT  = CASE WHEN ObsHourOfDay BETWEEN 9 AND 15 THEN '<<' ELSE '' END,
    Felt  = CONVERT(decimal(5,1), ApparentF),
    Air   = CONVERT(decimal(5,1), TempF),
    Chill = CONVERT(decimal(5,1), TempF - ApparentF),   -- what the wind takes off
    Gust  = CONVERT(decimal(5,1), Gust10Mph),
    Wind  = CONVERT(decimal(5,1), WindSpd10Mph),
    Opaque= CASE WHEN CloudLowPct > CloudMidPct THEN CloudLowPct ELSE CloudMidPct END,
    Low   = CloudLowPct,
    Mid   = CloudMidPct,
    High  = CloudHighPct,
    FLAT  = CASE WHEN CloudLowPct >= 80 THEN 'X' ELSE '' END,
    SnowIn= CONVERT(decimal(5,2), SnowfallIn),
    RainIn= CONVERT(decimal(5,2), RainIn),
    DepthFt=CONVERT(decimal(5,2), SnowDepthFt),
    Day   = CASE WHEN IsDaylight = 1 THEN 'day' ELSE '' END
FROM meteo.HourlyObs
WHERE ResortId = @rid AND ObsDate = @Date
ORDER BY ObsHourOfDay;

/* the seven lift hours reduced the way meteo.SkiDay reduces them */
SELECT  LiftHours   = COUNT(*),
        MeanFelt    = CONVERT(decimal(6,2), AVG(ApparentF)),
        RoundedFelt = ROUND(AVG(ApparentF), 0),          -- the number every rule tests
        MinFelt     = CONVERT(decimal(5,1), MIN(ApparentF)),
        MaxFelt     = CONVERT(decimal(5,1), MAX(ApparentF)),
        MeanAir     = CONVERT(decimal(6,2), AVG(TempF)),
        MeanChill   = CONVERT(decimal(5,1), AVG(TempF - ApparentF)),
        PeakGust    = CONVERT(decimal(5,1), MAX(Gust10Mph)),
        WindHoldHrs = SUM(CASE WHEN Gust10Mph >= 40 THEN 1 ELSE 0 END),
        FlatLightHrs= SUM(CASE WHEN CloudLowPct >= 80 THEN 1 ELSE 0 END),
        MeanOpaque  = CONVERT(decimal(5,1), AVG(CONVERT(float,
                        CASE WHEN CloudLowPct > CloudMidPct THEN CloudLowPct ELSE CloudMidPct END))),
        SnowInLift  = CONVERT(decimal(6,2), SUM(SnowfallIn)),
        RainInLift  = CONVERT(decimal(6,2), SUM(RainIn))
FROM meteo.HourlyObs
WHERE ResortId = @rid AND ObsDate = @Date AND ObsHourOfDay BETWEEN 9 AND 15;

/* and the verdict those hours produced */
SELECT  Tier = CASE WHEN IsEpic = 1 THEN 'Epic' WHEN IsGreat = 1 THEN 'Great'
                    WHEN IsGood = 1 THEN 'Good' ELSE 'Meh' END,
        FailReason, FailMask, MissMask,
        MeanApparentF, OpaquePct, IsWeekSnow,
        ModelSnow24In, ModelSnow72In, ModelSnow168In,
        SnotelNewSnow24In, SnotelNewSnow72In, SnotelNewSnow168In
FROM meteo.SkiDay WHERE ResortId = @rid AND ObsDate = @Date;
