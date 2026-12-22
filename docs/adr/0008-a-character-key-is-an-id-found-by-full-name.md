# A character's key is an id, found by the full name

Kezan keeps everything it knows of a character under a key: its current session, its history, its ledger, its net worth, its sales and its goals. The key was `UnitName("player")` and `GetRealmName()` with a hyphen between, `Name-Realm`. On Forever the realm's name is empty and only a character's full name, first name and surname, is unique. So two characters of one account who share a first name shared the key `Name-`, and each wrote into the other's data.

The key is now only an id. `KezanDB.characterKeys`, an optional table made on first use, says whose it is:

- `names`: a full name, `Name Surname`, to its key;
- `guids`: a character's GUID to its key;
- `classes`: a key to its character's class, which never changes;
- `former`: the keys that are nobody's any more (below).

The rules live in the session core (`Core/Characters.lua`) and are tested with busted. Nothing saved is renamed or moved.

## Which key a character has

1. Its GUID's, when that is known, whatever its name is now: a name can be changed, and then go to another character.
2. Its full name's, unless that key is known to have another GUID or another class. Then the name was free and this is a new character, which gets the name and a key of its own. The other key, where its GUID was never seen, is nobody's from then on, and is never guessed at again.
3. Seen for the first time, with a full name or a GUID, it takes the plain `Name-` when no other character has it, with all the history there. The class the ledger keeps for that key stops the wrong character: when it differs, the history is another's.
4. Any other character of that first name gets a key of its own that holds the surname, `Name Surname-`.

What is known of a character comes from the game alone and is kept only when it is certain. Where a fact is missing and the character could be one that Kezan knows, it plays under that one's key and nothing is kept, so a wrong guess lasts one load.

`UnitName("player")` gives the first name and, second, the surname. The surname can be missing at a given moment, so:

- at `ADDON_LOADED` a character without one is only looked up, and nothing about it is kept. It is looked up again when the player enters the world, before any other file acts on that event, or earlier if something is about to be saved. From then on the key stays the same until the UI reloads;
- what the game told once in a load counts for the whole load, though it doesn't tell it again when the player enters the world;
- the GUID finds a known character whose surname is still missing then. One never seen with a GUID is found by its first name and class, and so is one known by its GUID alone when only its name is told;
- an unknown character without a surname takes a free `Name-` its class allows, else a key that holds its class, `Name (Mage)-`, which stays its key once the surname is known;
- on a client that never gives a surname the GUID tells the characters apart by itself.

Whatever two characters wrote under one key before this can't be told apart, and stays under it. The first full name seen of the right class has it.

## What the player sees

A character reads as its first name, as before, and by its full name wherever another character shares the first (`ns.characterText`). A key is never shown where a name is known.

Syndicator names a character by its full name and its kind of realm, `Name Surname-PvE`, so net worth matches it through `names`, for all of Syndicator's characters before any other rule. A key whose full name is known is never matched to another name: a renamed character's key still reads as its old one, which may be someone else's now. A character not played since the full names began to be kept is matched by its first name, when only one of Syndicator's characters fits and its class doesn't differ. Before this, no such name matched, and a character Syndicator knew counted twice in net worth.

## Considered options

- **Renaming every saved key to the full name.** Rejected: it rewrites the player's whole history in one step, and in versions before this one the renamed data would be gone.
- **The GUID as the key.** Rejected for the same reason, and because a character Kezan has only saved data of has no known GUID.
- **The full name alone, without the GUID.** Rejected: with the surname missing for a moment and two characters of the same first name and class, nothing would say which is playing.
- **Asking the player who a history belongs to.** Rejected: the class settles nearly every case, and a question at login is noise.

## What it can get wrong

- Two characters of the same first name and class: the first one played after this change takes the old history.
- It takes a character's GUID to stay the same from login to login, as it does in the other versions of the game. Were it to change, a character would start again under a new key and its history would stay under the old one.
- A character renamed while its GUID couldn't be read starts under a new key.
- A character found by first name and class alone, with neither surname nor GUID, can be another of the same class that is known the same way. Nothing is kept of such a guess, so it lasts one load.
