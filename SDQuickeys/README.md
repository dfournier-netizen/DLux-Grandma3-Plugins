# SDQuickeys 1.0.0

Creates the Quickeys that the Companion Stream Deck pages "MA3 XL PROGRAM" and "MA3 XL KEYPAD" press.

- **Quickeys 2001 to 2055**, named `SD_<KEY>` (STORE, UPDATE, EDIT ... NUM0-NUM9, DOT, SET, LIST, IF, NEXT, PREV, UP, DOWN, SELFIX, MA).
- **Run once per show file:** `Plugin "SDQuickeys"`. Running it again refreshes the codes.
- **Checks each code:** for every key it tries the listed codes in order, reads the result back, and reports any key it could not confirm. Fix those by hand: Edit Quickey `<number>`, tap Code.
- **Safe:** if any Quickey in 2001-2055 was not made by this plugin (its name doesn't start with `SD_`), it stops and changes nothing.

Companion side: `AV Tools and plugins\MA3 StreamDeck\` (the Companion config and its README).

Formerly `MA3_StreamDeck_Quickeys_2026-11-16_213959.lua`; 1.0.0 only adds the header and packaging, the logic is unchanged.
