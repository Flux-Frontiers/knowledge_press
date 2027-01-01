# The forest in the app

The app carries the same 3-D forest as the
[web site](https://flux-frontiers.github.io/knowledge_press/), one tree for
each book. In the app it works without a network connection, and every
book's text is read from the corpus already on your device.

Open it from **Forest** at the bottom of the screen on iPhone and iPad, or
**The forest** in the sidebar on a Mac.

- **On iPhone, and on an iPad with less than 8 GB of memory,** it is the web
  forest, carried inside the app. It works as the
  [forest guide](../forest/getting-started.md) describes.
- **On a Mac, and on an iPad with 8 GB of memory or more,** it is a native
  forest, drawn with Metal. The groves, the trees and the game are the same,
  and [The native forest](#the-native-forest) covers its controls.

## From a book to its tree

A **Tree** button appears beside each book in **Browse** and on each
citation card in an answer. Tap or click it and the forest opens beside that book's
tree, with its card showing. If the forest is already open, the cart moves
there without starting over.

## From a tree to a question

In the app, a tree's card has an **Ask about this book** button. It starts a
new chat scoped to that book alone, with *In <book>,* already typed in
the question box. Finish the question and send it.

The scope picker shows the book as `<genre>/<book>`, and every passage in
the answer comes from it. Pick another scope there to widen the question to
the genre or the whole corpus.

## The native forest

The forest opens on a start screen. Click **Start driving** or press
++return++ to drive, or click **Guided tour** or press ++q++ for the tour.

### Keys

Press **?** in the forest for the full list.

| Key | Action |
| --- | --- |
| **W / S** | Drive forward / back |
| **A / D** | Steer |
| **Shift** | Go faster |
| **Space** | Brake |
| **Arrows or drag** | Look around |
| **C** | Next view: behind the cart, seat, high, god's eye |
| **H** | Go home to the redwood |
| **E** | Press the book, or read the plaque |
| **R** | Open the book |
| **Q** | Start or end the guided tour |
| **Z** | Read the tour aloud, or stop |
| **G / X / B / L** | Browse the groves / the exhibits / every book / your press |
| **T** | Open or close the timeline |
| **M** | Open the moots |
| **1 to 4, 0** | Picture level, best first / Automatic |
| **Esc** | Close or dismiss |

In god's eye, drag to move, and scroll or pinch to zoom. Click a tree for its
card, then click **Fly there**.

### Touch, on iPad

Drag on the left half of the screen with your thumb to drive and steer, and
drag anywhere else to look around. Tap a tree for its card, a plaque to read
it, or the redwood for every book. In god's eye, drag to move and pinch to
zoom. The camera button steps through the views and the house button goes
home. An attached keyboard works as on a Mac, with the keys above.
**Controls**, in the three-dot menu, lists the touches.

### Buttons and the menu

The buttons at the top right are clean view, which hides most of the buttons
and the map, then screenshot, next view, home, **Browse** and the three-dot
menu. A screenshot leaves out the buttons and cards, and asks where to save.

The three-dot menu has the timeline, time of day, season, minimap, silent
mode, moots, **Achievements**, **Settings**, **Picture**, the keys, and **About
and tonight's sky**: the moon, the meteors and which planets are up. Silent
mode stops the sounds, the voice and any card that comes up by itself.

To find a book, type a title, author, genre or word in the search at the
bottom. The trees that answer keep their leaves, the rest go bare, and
lanterns lead to the nearest.

### Read a book

**Open the book** on a tree's card, or ++r++, opens the book over the forest,
where you left it. Your place and bookmarks are the same ones you see in
[Browse](browse.md).

| Key | Action |
| --- | --- |
| **Space** | Read aloud, or pause |
| **Left / Right** | Previous / next chapter |
| **Up / Down** | Scroll the page |
| **Esc** | Close the book |

Close the book while it is being read aloud and the reading goes on as you
drive, chapter after chapter. A strip at the bottom left pauses it, stops it
or opens the book again. Until you stop the book, the guided tour shows its
cards without speaking. A moot pauses the book, and so does leaving the
Forest tab. Exit to the start screen stops it.

### Season, sky and weather

The forest opens in today's season, under the sky outside right now. Change
the season and time of day in the three-dot menu or in **Settings**, which
also has fog, weather, pace, steering response, undergrowth, wind, reading the
tour aloud, and **Forest sounds**, a slider from off to 100% whose low end is
quiet. Weather is off until you turn it on.

**Reset settings**, at the bottom of **Settings**, puts them all back. It also
clears the app's worker address and the moot token, and puts the reading
voice, the reading speed and the moot voices back to their defaults.

On December 25 your first ride after dark takes you to the landing field, with
the redwood dark. Lights run up the tree, one string along every book's limb in
its grove's color and gold, and the sunburst at the top comes on last. They are
lit every night through January 2.

On New Year's Eve there are fireworks over the forest, by your Mac's clock. A
short show goes up when you start driving after 6 PM and again every hour,
once the forest's sky is dark. The full show is for midnight, and you still get
it if you come by before 2 AM. It takes you to the landing field.

From 6 PM the new year stands dark on the redwood's trunk, with a sunburst at
the top of the tree. In the last ten seconds before midnight the sunburst comes
down a notch a second. At midnight it lights the year, and a great shell goes up
off the redwood's top. About a minute of fireworks follows, and a second great
shell ends it. If you are sitting still, the view follows along until you touch
a control. The year stays lit through New Year's Day, and the sign comes down
after it.

The landing field has the best view: open sky, with the redwood straight ahead.
When a show starts, **Watch from the landing field** takes you there. If the
forest sounds are off or Silent mode is on, a button offers the show's sounds;
they play until the show is over, and your settings stay as they are.

### The drone show

After dark, drive to the landing field and click **Watch the drone show**. About
a thousand lit drones rise off the pad and form Gutenberg, an open book, and
the Flame of Knowledge, signed with its sculptor's initials, to music of their
own. It lasts about a minute and a half. With Reduce Motion on, the camera
holds still. Drive off, or press ++esc++, to leave
it early.

The show clears the fog and the weather while it plays, and puts them back
afterward. If the forest sounds are off or Silent mode is on, a button offers
the show's sounds.

### Picture quality

**Picture** has four levels: **Best**, **High**, **Balanced** and **Fast**.
**Automatic**, the default, starts at the best level for your Mac and steps
down if the forest runs slowly. Shadows are ray traced on M3 and later; M1
and M2 use shadow maps.

### Hold a new moot

The saved moots play without a network. To hold a new one, set a worker
address in the app's [Settings](settings.md), press ++m++, and click **Hold a
new moot**. Finished ones are kept under **Your moots**. If the worker sets
`MOOT_TOKEN`, put it in **Moot token** below the address.

## What stays where

The press, your settings and the groves you have visited are kept by the
app's forest, separately from the web site's. Clearing one does not clear
the other.

On a Mac, the native forest adds in the progress you made in the app's
earlier web forest: the press, groves, quests, plaques, moots and rides. To
empty the press, press ++l++ and click **Empty the press**. **Start over**, in
the forest's **Settings**, erases everything earned and your saved moots. Your
settings and bookmarks stay.

## Your location

The forest can use your location for true sunrise and sunset. On iPhone and
iPad, turn on **Use my location**, and the system asks for permission the
first time. On a Mac the forest asks once; if you say no, it goes by your
time zone. The location is used only to place the sun, moon and stars, and is
never sent anywhere.

## If the forest is missing

A build made without the forest staged shows **The forest is not staged**.
App Store builds always carry it, so you will only see this in a development
build. In the repository, run `make ios-stage-forest` for iPhone and iPad, or
`make mac-stage-native` for the Mac, and build again. A Mac build with only
the web forest staged (`make mac-stage-forest`) shows that one instead.
