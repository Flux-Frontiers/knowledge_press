# Release Notes -- v2.2.1

> Released: 2026-12-25

### Changed

- **Four diary questions on the empty chat.** They replace "descriptions of
  the Great Fire of London": the on-device model answers a question that
  names the diarist, and lists dates for a bare topic.

### Fixed

- **A saved "Worker parity" choice no longer spoils on-device answers.** The
  Instructions setting is a test control, and a phone that had it on kept
  getting day lists with copied labels after the instructions were rewritten.
  Only a development build now offers the choice; the App Store app always
  uses Guide, whatever was saved.
- **On-device answers know a diary passage's date.** The model was given each
  passage's genre, author and title but not its date, so it could say that no
  date was given for the coronation of Charles II with the entry for 23 April
  1661 in front of it. The date is now in the passage's label, as it already
  is in answers from a worker. This covers Private Cloud Compute too.
- **On-device answers read more of a diary.** At most two passages from one
  diary reached the model, so a question about Pepys was answered from about
  500 characters. A diary day may now send four passages; a book still
  sends two.
- **A question that names a diarist searches that diary without the name.**
  A diarist never writes their own name, so "Pepys" matched the editor's
  notes. With one diarist named, only that diary is searched.
- **A question that names a diarist is answered from the diary.** In the
  whole library, books took three to six of the ten passages sent for a
  question about Pepys or Evelyn. Now only the diary is searched, unless it
  has nothing. Boswell also wrote a book in the library, so a question
  about him still searches the books.
- **On-device answers answer the question.** With dated passages in date
  order the model recited them one date at a time, and often copied a
  passage's label into the answer. Its instructions now ask for a direct
  answer first, details gathered by subject, and no labels, and for dates
  only when the reader asks when.
- **A worker answer no longer fails on a model the server has dropped.** The
  model list was read only when the engine or provider was picked, so after a
  worker restart or a renamed model the app could send a name that no longer
  exists. The list is now read again before each worker answer.
- **A long diary day reads in order.** Part 10 of a day came before part 2.
- **On-device answers read diary passages in date order.** In search order
  the model answered from the first day it read: asked for the coronation of
  Charles II, it began with an anniversary in 1663. Books keep their places.

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
