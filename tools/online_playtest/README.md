# Two-player online playtest

A scripted run of two real games against the official layout
(`compose.official.yaml`): the account service, and the plaza, Ashfront and
Frostline each a program of its own. It checks what a friends playtest on
the official server would, before people are asked to play.

```
tools/online_playtest/run.sh <godot> [work dir]
```

It starts the servers the way the official compose file does (without
Docker), then two games, Ana and Ben, each with its own data folder
(`XDG_DATA_HOME`), so each has its own save, sign-in key and remembered
servers, as two computers would. Each game treats the server as official, as
a shipped build with the server in `ServerTrust.OFFICIAL_HOSTS` and its
certificate in `OFFICIAL_CERTS` does, and reaches it at the machine's own
address, not `127.0.0.1`. Old secrets are still taken (no
`--no-old-secrets`). It takes about four minutes on four cores and exits 0
when every step of both players passed. Logs are in `<work dir>/logs`.

The script (`player.gd`), one line per step:

- **sign_in**: the official realm, a token handed back, into the Concourse:
  Ana by the base's door, Ben by the Servers app's button, neither typing an
  address.
- **stash_seen**, **routes**, **equip**: the new account's stash, the way to
  every world, and a loadout put on from the stash.
- **squad**: Ana invites Ben on the phone, Ben accepts.
- **travel_to_world**: through the Ashfront gate together, landing at one
  outpost (**see_peer**), and out of it (**leave_outpost**).
- **kill_peer** / **was_killed**: Ana closes in and shoots Ben dead; the damage
  and the death are the server's.
- **find_bag**: Ben's bag is there. Emptying it is not scripted yet.
- **sign_out_home**: Ana signs out and her kit is back in the stash.
- **redeploy**, **after_death_home**: Ben drops back into the same world with
  the scrap kit and signs out.
- **travel_second_world**, **back_to_plaza**: Ana goes to Frostline and
  back (by Abandon: Frostline's sign-out needs a warm beacon).

Combat is driven by setting the controller's aim and the actor's command a
tick after the controller has built it (`process_physics_priority` -9), so
nothing reads `Input`.
