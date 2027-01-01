# Sky, seasons and weather

## The clock

The sky follows a clock with seven modes. Tap the clock in the top bar (on a
phone, **Time of day** in the three-dot menu) to step through them.

| Mode | The sky |
| --- | --- |
| Live | Your own time. The sun is where it is now for your place, the moon shows its current phase, and the clock names the next sunrise or sunset. |
| Dawn, Day, Dusk, Twilight, Night | Starts at that hour today, then runs on at real speed: pick Dusk and the forest goes dark over the next hour. The clock shows the forest's time. Day is your place's own noon sun, which in winter stands low: about 28 degrees up in December at 40 N. |
| Noon | The sun straight overhead, whatever the season: the sky as seen from the latitude the sun is over today. It comes after Day, starts at the same moment and runs on the same way. |

At night the stars come out, the lantern lights the road, and lamps light the
exhibits from their feet. The redwood is floodlit to its top, trunk and
crown, brightest at the root flare, and shows through the night fog from
across the forest. When you stop by a book tree, it fades on in warm light,
from about 20 m and fully lit within 10 m, and it fades off as you drive on.
Trees you only roll past stay dark. Each visit starts on Live; a mode you pick lasts until you
reload.

### Where the sky is placed

The sun, moon and stars are placed for where you are. The browser asks for
your location once; if you allow it, the forest uses it, rounded to 0.1
degree and kept only in this browser. If you refuse, the forest estimates a
place from your time zone. Either way the sky is right for your hemisphere
and season.

The [privacy page](https://flux-frontiers.github.io/knowledge_press/privacy.html)
covers what the forest keeps.

### The stars

The night sky is the real one: the 5,080 stars of magnitude 6 or brighter
from the Yale Bright Star Catalogue, placed for the clock's time and your
place. Size follows brightness and color follows the star's own, and stars
fade toward the horizon. Look up with ++up++, or drag the view up, at night
to see them. Twilight washes out the faint stars first, so at dusk only the
brightest are out, and the moon hides the stars behind its disc.

### The planets

Mercury, Venus, Mars, Jupiter and Saturn stand where they are tonight among
the stars, as steady points a little larger than the brightest stars and
tinted their own colors: Mars orange, Saturn pale gold. Their positions come
from JPL's approximate Keplerian elements (Standish), good to about an
arcminute, and their brightness from Mallama and Hilton (2018). Like the
stars, they fade in twilight, fog and cloud, and hide behind the moon.

### Tonight's sky

**About** (++"?"++, the info button in the top bar, or on a phone the
three-dot menu) has a Tonight's sky section for the real date, whatever the
clock is set to: the moon's phase and the next full and new moon, the meteor
showers active now and coming up, which planets are up tonight with when
they rise or set and where they stand highest, and where to find Polaris.
North is the top of the minimap and the red point of the compass rose around
the redwood. **Use my location** there places the sky for where you are, if
you did not allow it when play started.

### Meteors

Meteors cross the night sky at the rates a dark sky would show tonight. A
few an hour are sporadic, from no shower. During a shower the rate climbs,
and its meteors run outward from the shower's radiant, the point among the
stars that the shower is named for. The radiant must be above the horizon
for its shower to show, and the higher it stands the more meteors there
are.

Fast meteors are brief and white with a green cast; slow ones last longer
and burn yellow. Like the stars, meteors are lost in twilight, fog and
cloud.

| Shower | Peak | Rate at peak (per hour) |
| --- | --- | --- |
| Quadrantids | 3 to 4 January | 110 |
| Lyrids | 22 April | 18 |
| Eta Aquariids | 6 May | 50 |
| Southern Delta Aquariids | 30 July | 25 |
| Perseids | 12 to 13 August | 100 |
| Draconids | 8 October | 10 |
| Orionids | 21 October | 20 |
| Leonids | 17 November | 15 |
| Geminids | 14 December | 150 |
| Ursids | 22 December | 10 |

The rates are zenithal hourly rates: a dark sky with the radiant overhead.
A real night shows fewer, and so does the forest. Even at the Perseids'
peak, expect a meteor every minute or two across the whole sky.

To see a shower at its peak, add `?meteors=` to the address with the
shower's name in lowercase, hyphenated (`perseids`, `eta-aquariids`,
`delta-aquariids`). Add `:` and a number to multiply its rate. A number
alone, such as `?meteors=10`, multiplies tonight's whole sky: the sporadic
meteors and every shower in season. Set the clock to Night first. For
example:

```
https://flux-frontiers.github.io/knowledge_press/?meteors=geminids:20
```

## The holidays

On December 25 your first ride after dark takes you to the landing field, with
the redwood dark. Lights run up the tree, one string along every book's limb in
its grove's color and gold, and the sunburst at the top comes on last. They are
lit every night through January 2.

The lighting ends with a shell from every battery of mortars round the forest at
once, and the book trees light from the forest's edge in. From December 25
through January 2 the forest opens in winter everywhere, and all 266 book trees
are lit after dark, in their grove's color and gold. Pick another season and
their lights go off.

On New Year's Eve there are fireworks over the forest, by your device's clock.
A short show, about 20 seconds, goes up when you start driving after 6 PM and again every hour,
once the forest's sky is dark. The full show is for midnight, and you still get
it if you come by before 2 AM. It takes you to the landing field.

From 6 PM the new year stands dark on the redwood's trunk, with a sunburst at
the top of the tree. In the last ten seconds before midnight the sunburst comes
down a notch a second. At midnight it lights the year, and a great shell goes up
off the redwood's top. About a minute of fireworks follows, and a second great
shell ends it. The view follows along until you touch a control. The year stays
lit through New Year's Day. The bangs follow the forest's sound volume.

The lighting and the midnight show set fog to its thinnest (off on the Mac) and
turn off random weather; those settings stay that way afterward. If the forest
sounds are off or Silent mode is on when a show starts, a button offers the
show's sounds. They play until the show is over, at the quiet level if the
sounds were off, and your settings stay as they are.

The landing field has the best view: open sky, with the redwood straight ahead.
When a show starts, **Watch from the landing field** takes you there.

To see a show now, add `?newyear=short` or `?newyear=full` to the address.
On an iPhone or iPad with the app, open `knowledgepress://newyears`.

## The drone show

After dark, drive to the landing field and choose **Watch the drone show**. About
a thousand lit drones rise off the pad and form Gutenberg, an open book, and
the Flame of Knowledge, signed with its sculptor's initials, to music of their
own. It lasts about a minute and a half. Drive off, or press ++esc++, to leave
it early.

With Reduce Motion on, the camera holds still and the drones still fly.

The show clears the fog and the weather while it plays, and puts them back
afterward. If the forest sounds are off or Silent mode is on, a button offers
the show's sounds.

On an iPhone or iPad with the app, `knowledgepress://drones` takes you to the
landing field and starts it at any hour; by day the sky goes to night for it.
To see it round and round in a browser, add `?drones` to the address.

## Seasons

Each visit starts in the season of the date where you are: astronomical
seasons, from the equinoxes and solstices, and half a year on south of the
equator. Pick another under **Environment** in settings.

| Season | The forest |
| --- | --- |
| Spring | Fresh leaves, the canopy filling in |
| Summer | Full canopy |
| Autumn | Turned leaves, falling day by day |
| Winter | A few last leaves. The wood is the point: every limb and its thickness |

Through autumn the broadleaf trees drop their leaves day by day, from a full
canopy at the September equinox to bare wood at the December solstice. The
fallen leaves lie under their trees in their autumn colors, and the floor
takes those colors under each grove, red under the maples and gold under the
ginkgos. They lie there until the solstice, when winter clears them. South of the equator
the fall comes half a year later.

The redwood is evergreen: it keeps every needle all year, in a dark green
that is fresher in spring and frosted in winter. The larch is a conifer that
sheds: emerald in spring, amber in autumn and bare in winter.

A season you pick lasts until you reload.

## Sounds

Recorded sounds of the outdoors follow the sky and the season.

| When | What you hear |
| --- | --- |
| Dawn | A dawn chorus, as the sun comes up. |
| Day | Birdsong, quieter around midday, and now and then a woodpecker. |
| Dusk | The birds settle, and the crickets and frogs start while it is still light. |
| Night | Crickets, with frogs in spring and summer, and now and then an owl. |
| Winter | Few birds by day and no woodpecker. The nights are wind and owls, with no crickets or frogs. |

Wind runs under all of it. It is silent while **Wind and gentle cart
motion** is off.

The [Cyberwing](the-forest.md#flights) has its own sound: an engine whine
over a low thrum, louder and higher as it comes near and lower as it goes. On
a landing the engines spool down to an idle, and a chime marks the crate
being set down. It is synthesized, not recorded, and follows the same
settings.

The sounds stop while a voice speaks, and while the forest is hidden or in
**Silent mode**. **Forest sounds**, under **Environment** in
[settings](settings.md#environment), sets the volume or turns them off. The
slider follows the ear, so its low end is quiet.

The recordings are CC0, from Freesound. `web/public/sounds/CREDITS.md` in
the repository lists each one.

## Fog and weather

**Fog** in settings sets how thick the standing haze is, from clear to
heavy.

**Random weather**, off by default, adds the day's own weather: morning fog
that builds and burns off, from mist to pea soup, and cloud that grays the
sky and dims the sun and the stars. The weather is rolled every 12 minutes
and is likeliest at dawn. Turn it on under **Environment** in settings;
the setting shows what the weather is now.

To pin the weather for a screenshot, add `?weather=` to the address, with
one of `clear`, `clouds`, `mist`, `fog` or `soup`. For example:

```
https://flux-frontiers.github.io/knowledge_press/?weather=soup
```
