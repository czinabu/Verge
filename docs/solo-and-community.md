# Solo play and community: a design pass

Caleb's ask (2 December 2026): make Verge approachable and enjoyable for
people who play alone, and make the audience feel like one big community
that is encouraged to meet and talk. This is a plan only: nothing here is
built yet. Caleb answered its decisions on 3 December 2026 (see "Caleb's
calls" at the end); two stay open. It builds on what exists, so each item
names the system it grows out of.

Two of Caleb's standing rules shape every item:

- **In the world.** No new flat menus or overlays. Social tools live on the
  phone and in the Concourse; anything used in action is on the watch.
- **Company makes it easier, never possible** (Frostline's rule, Caleb's
  call). This pass applies it to every world: nothing a lone player wants is
  locked behind a group.

The persistent faction war (fronts and a war score kept between days) is
parked until Caleb picks its model. Several items below would plug into it
(war calls, the hall of fame, seasons), and each says so, but none of them
needs it to ship.

## Where we are

What already helps a lone player:

- Solo offline play with a profile of its own, its own contract board on
  the base's records console (PR 527), and rival raiders so a world feels
  full of people with nobody else in it.
- Frostline: co-op, no PvP, gentle death, bosses scaled to the players near
  them, contracts that never need a group.
- Safety nets: one insured item, salvage on crafted gear, the free scrap
  kit, scrip piles in Ashfront instead of full gear drops.
- The new player's tour, led by a handler on the phone and a light in the
  world.

What already brings people together:

- The Concourse: about ninety locals, talkers, the War Room, the
  most-wanted board, the contract board, carts and benches.
- Squads (up to four), squad chat, friends who see each other's world and
  join it, squad portals from the watch, pings, eight emotes on a quick
  wheel, clans with tags and no friendly fire.
- The base's Ready Room and shared base visits (PRs 531, 533, 537). Base
  visits are held back by the launch scope today.
- Army contracts and standing, bounties, the war feed and the War Room's
  big moments.
- Blocking a contact (`SocialService`). There is no way to report a player.

The gaps, in short: a lone player online has no easy way to find company,
no help in a fight against a squad, and no reason to say hello. A player who
started offline can never bring that progress online. And with a small
Early Access audience spread over two worlds and many hours, the biggest
risk to the community feel is simply never seeing anyone.

## Part 1: playing alone

### 1.1 Start online; which worlds count offline (Caleb's calls)

Solo is offline play with its own profile, and that profile never moves to
an online account (Caleb's call, so a local file can't be edited into an
account). The community this pass is about lives online.

**Caleb's call (3 December 2026): encourage new players online and start
them there.** The first start signs in and drops a new player into the
online base, and the tour runs there. Offline stays in the phone's Servers
app for practice and no internet, and says plainly what it keeps. Effort:
small (the default on first start, the tour's first step, the wording).

*Waits for official servers.* The game boots into the solo base today, and
walking out of the door goes online to the server it remembers or one it
hosts itself. With no official servers yet (`ServerTrust.OFFICIAL_HOSTS` is
empty), there is nowhere to sign a new player in, so starting them online
is built with the official servers, not before.

**Some worlds counting offline (Caleb's call, 3 December 2026: A and B,
both).** Caleb asked whether some worlds
could work offline and still count toward progress while others don't. The
catch is trust: anything decided on the player's own machine can be edited,
and the market means a forged Cryo Core or blueprint is a real one for
everyone else. So the ways to do it are:

- **A. Alone, but on the server (recommended).** A "private expedition" in
  Frostline: the official server runs a Frostline session just for you (or
  you and your squad), and everything counts in full because the server
  decides it. Frostline suits it: no PvP, gentle death, solo already works
  there, and it takes only eight players, so a session is cheap. It needs a
  connection, but nothing else about it feels online. Ashfront stays shared
  (it is the war). Effort: medium to large. Server work: starting and
  closing a session per group, in the program-per-world setup; a careful
  thread (see "Which threads need care").
- **B. Offline counts only for what can't be traded.** Offline lives in any
  world count toward things that carry no value for anyone else: the tour,
  a world's records and titles, the base's look. Items, scrip, parts,
  blueprints, mastery and standing stay offline. Effort: small to medium.
- **C. Offline Frostline counts in full.** Not recommended: anyone can edit
  the file and sell what they made on the market.

A and B fit together: B costs little, and A is the real answer for people
who want to play alone and keep what they earn. Caleb picked both.

*B built (4 December 2026):* the game sends an offline claim with every
sign-in (`OfflineRecord`, `NetSession._hello`): the solo save's lifetime
renown, lives, sign-outs and kills, and its base design unlocks. The server
keeps it beside the account, apart from what it settles, and only ever
raises it. Online, the rank title counts online and offline renown together
(nameplates, the scoreboard, the records board), the records board shows the
offline record on a line of its own, and the offline designs dress the base
and are free at the plan table. The tour was already the game's own. Items,
scrip, parts, blueprints, mastery and standing never leave the solo save.
Your own server already takes on your solo save whole, so it counts no claim
from its host.

### 1.2 A clear path for a lone player (built in part)

The tour already leads a new player through the base and the Concourse.
Add a short second leg that suggests an order for someone alone: a first
Frostline expedition (no PvP, so the controls and the loop are learned
without being hunted), then an Ashfront life from a quiet drop (1.3) with
the scrap kit. Rook's daily favour and Marlo at the gates can say the same.
Effort: small (tour steps and talker lines).

*Built (3 December 2026):* the tour's last message tells a player going
alone how to start (the scrap kit, the edges, signing out early, the
evening call), Marlo says where to learn first and Dusk has a line for the
lone ones. The extra tour steps are still to come.

### 1.3 Quiet drops in Ashfront

Today everyone enters Ashfront at the gate outposts, which is where squads
gather. Add a second way in for a lone player: a quiet drop at the edge of
the map, away from squads and the hot zone, with a longer walk to the good
caches. The gate's console offers both; a squad always takes the outpost.
Arrival points are already chosen by the `Raid` (`add_player`'s drop kinds,
`Raid.PORTAL_DROP`), so this is one more drop kind and a few markers per
map. Effort: medium. Server work: authority only, no netcode.

*Built (4 December 2026):* the "Edge drop" (`Raid.EDGE_DROP`) at
Ashfront's eight open rim drop points, the one farthest from other players
and the fighting. The watch's portal lists Ashfront twice (the second "edge
drop, alone") and the death report offers it too, in place of the gate's
console the plan first named (landing choices live on the watch). A phone
squad always lands at the outpost; a clan alone does not count.

### 1.4 Lone-wolf jobs (built)

One daily on the board (and the solo board) is a lone-wolf job: it counts
only on a life deployed with no squad, and pays a little more than a plain
daily. It is a reward for playing alone, not a shield, so a squad that splits
up to farm it gains one daily. `Raid.squad_of` already knows the squad, so
this is a contract flag and one check in `Contracts.counts_in`. Effort:
small.

*Built (3 December 2026):* three lone-wolf dailies, one on the board a
day, counted only on a life with no phone squadmate in the world.

### 1.5 Hired hands (bot companions)

The coordinator's idea, worked out. A lone player can hire one hand (two
offline) before heading out: a bot with a raider's brain, wearing a kit you
lend it from your stash, on your side. It follows you, fights beside you,
and takes orders from your pings (ping ground to send it there, ping a cache
to loot it, ping yourself to call it back). If it dies, the gear you lent it
drops like a player's bag; if you sign out, it signs out with you and the
gear comes home.

- **Where you hire.** A hand is hired in the world, not from a menu: at the
  Ops room's trader in the base, or a mercenary at a gate outpost beside the
  army recruiters. Hiring costs scrip each life, so it is a scrip sink, not
  free power.
- **Only alone.** A squad of two or more can't hire, so a hand never makes
  a full squad stronger. Online it is one hand at most.
- **Budget.** Each hand is a bot, counted against the world's bot budget
  (it replaces one raider while it is out), so the battle bench stays where
  it is.
- **Not too strong (Caleb is on the fence; this is how it stays fair).**
  A hand aims at the raider's skill (`raider_skill`, a little under a mid
  kit), never better than a player. It carries only the gear you lend it,
  which is at stake like yours, and no heavy weapon or artifact. It never
  banks, takes no loot for you beyond the one cache you ping, and its kills
  pay no bounty and count for no contract. It holds no squad portal and
  cannot sign out without you. The test is a bench, not a feeling: in the
  duel bench, a player with a hand should beat one mid-kit player more
  often than alone, but lose to two players nearly as often as a lone
  player does. If it beats two players, it is too strong.
- **Prototype offline, then decide.** Build it offline first, measure it
  on the bench and play it, and Caleb decides then whether it goes online.
- **What it is built from.** `spawn_raider`, `raider_kit`, the brain's
  errands and hold (`BotBrain.go_to`, `holding`, `flies`), the side key
  from `Raid.set_team`, and the ping key. Offline first, where nothing has
  to be sent anywhere new.

Effort: large offline, then medium more for online. Server work: the
online step touches what the server sends a hand's owner and who may order
it, so it needs a careful thread (see "Which threads need care").

### 1.6 Helping hands from strangers

Frostline already rewards warming up a downed stranger. Reward it more
widely, and make it easy: in any world where people are on one side, a
player near you who helps (warms you, shares a beacon, kills what is
shooting you) can be thanked with one press of a quick-chat line (2.2), and
the thanks counts toward a commendation (2.6). This is how a lone player
meets people without joining anything. Effort: small, once 2.2 exists.

### 1.7 Things a lone player should not get

To keep the game fair, no solo-only protection: no second insured item for
playing alone, no shorter sign-out, and no fights that get easier when you
are alone in Ashfront. Each of those is farmed by a squad that deploys
apart. Solo help is information, routes, company and rewards, never armour.

## Part 2: one big community

### 2.1 Meet in the Concourse, at the same time

With a small Early Access audience the community has to be concentrated in
time and place, or nobody sees anybody.

- **Scheduled war events** (Caleb's call: as recommended). The official
  servers are one US region, so the times are US evenings with a weekend
  afternoon for Europe's evening: the Colossus every evening at 8 pm US
  Eastern (7 pm Central), and a big event on Saturday and Sunday at 2 pm
  Eastern (8 pm in Central Europe). The times follow US Eastern, daylight
  saving included, not UTC, so they stay at the same hour for players. The
  phone's news, Marlo and the War Room count down to them.
  *Built (3 December 2026):* Ashfront starts a warlord at each slot, the
  War Room counts down in the last hour and Marlo names the next call. The
  phone's news is still to come. `WorldDef.clock_moments`
  already runs set pieces by the wall clock, so this is data and some
  lines. Effort: small.
- **The Concourse as a hangout.** Sit on any bench or at a cart's table
  (the sit emote, snapped to the seat), a stage where a player can stand and
  emote to a crowd, and the war's music on the plaza's speakers when an event
  is about to start. Effort: medium, view only.

### 2.2 Say something without a microphone

- **Quick-chat lines** on the emote wheel's second ring: hello, thanks,
  follow me, need help, over here, nice, sorry, good fight. A line shows in
  a speech card over the speaker's head for anyone near, the same card the
  locals already use (`SpeechPanel`), and lands in the phone's nearby log.
  It rides in the command like an emote, so it costs almost nothing online.
  Effort: medium.
  *Built (4 December 2026):* the outer ring of the emote wheel, the card,
  the phone's Nearby log in Chat, and muted players left out
  (`QuickChat`, `docs/systems/ui-phone-watch.md`).
- **Say nearby** (already on the "Later" list in DESIGN.md section 11):
  typed text, shown the same way, only in safe zones and to your squad in a
  world. Effort: medium. Needs block, mute and report first (2.8).
- **Proximity voice** for those who want it, off by default. Effort: large,
  and real-time audio over the network is netcode work. Later.

### 2.3 Find a squad at the gates (Caleb's call: as recommended)

Instead of a looking-for-group menu, each open gate's console (the one
beside the arch, group "gate_console") gets a muster: use it and you are
listed as heading to that world, and the console shows who else is. When
two to four players are listed at the same gate, each is offered one squad
(a single press each) and the gate takes them together. The phone's
Contacts gets the same list, "Heading out now", for people already
elsewhere, with a Join that walks you to the console. Nothing new is drawn
on the floor, so Caleb's no-glowing-pads rule stands; the console's screen
and the arch's existing lit threshold carry it. No voice needed.

Built from `SocialService` squads, `PlazaView`'s gate tracking and the gate
console. Effort: medium. Server work: the `SocialService` keeps a list per
gate; ordinary service messages, no netcode.

*Built (4 December 2026):* each open gate's console is a desk with a second
screen, the muster, beside the write-up; [F] at it lists you, takes a squad
on offer or takes your name off. Up to four are offered one squad, it forms
once two have taken it, and the rest join as they press. A squad through a
gate lands together at the world's outpost. Contacts has "Heading out now"
with a Join that brings you to the Concourse and stands a light on the
console. The rules are in docs/systems/social-and-plaza.md "Gate musters".

### 2.4 People you met (built)

The phone's Contacts gets a Recent tab: everyone you fought beside, were
warmed by, squadded with or were killed by in the last few lives, each with
add friend, invite to squad, block and report. This is the cheapest thing on
this list with the biggest effect on friendships forming. Effort: small to
medium. Server work: the `Raid` already sees who is near whom; the session
keeps a short list per player.

Built: see `docs/systems/social-and-plaza.md` "People you met". "Warmed by"
is not counted yet: no one can warm someone else today, so it waits for a
way to share warmth.

### 2.5 War calls: everyone pulls together

When a big world moment starts (a warlord, the Colossus, a supply meteor,
the Sky Leviathan later), the War Room, the phone and the Concourse's
speakers call everyone online to it. Everyone who took part (dealt damage,
held the site, revived someone) shares the reward, so turning up helps
rather than competing with the people already there. `Raid.note_moment` and
`world_status` already carry these; taking part is a `Raid._count` counter.
When the persistent faction war arrives, war calls are how a casual helps
their side in ten minutes. Effort: medium.

### 2.6 Being seen

- **Commendations.** Thanks from 1.6 and 2.2, and squadmates' "good game"
  after a sign-out, add up to a commendation count shown on your look tag.
  It only counts thanks from people you are not in a clan with, at most one
  a life from each person, so it can't be farmed by friends.
- **The hall of fame.** A wall in the civic square, beside the most-wanted
  board, with the week's names: most warlords, most strangers helped, most
  sign-outs with a heavy weapon, the arena champion once the arena opens.
  Positive acts get their own line, not only kills. Effort: medium. Server
  work: weekly counts on the account service.
- **Naming rights.** The season's top names on a plinth in the Concourse,
  later. This is a season feature and waits for seasons.

### 2.7 Clans that have something to do

Clans have a hall, a tag and no friendly fire. Give them a weekly clan job
on the board that every member's sign-outs count toward, and a banner on
the clan hall for the top clan. Effort: medium. Waits for the persistent
war's model, since clans holding ground is the obvious next step.

### 2.8 Keeping it friendly (a must-have before any chat)

Blocking a contact exists. Mute and report are built (docs/systems/social-and-plaza.md
"Mute and report"): mute hides a player's messages and squad lines, and a
report is stored by the account service with their last few lines. Still to
do: forwarding reports somewhere they are read. Blocked players are never
offered a squad together at a gate's muster, and never see each other on
its list (built 4 December 2026). The plan was:

- **Mute** a player (you stop seeing their lines and emotes' sound).
- **Report** a player from the Recent tab or Contacts, with the last few
  lines they said, sent the way bug reports already are.
- Blocked players never join a muster ring with you and never see your
  world.

Effort: small to medium. Server work: a report store on the account
service.

### 2.9 Base visits at launch (Caleb's call: yes, built)

Shared base visits are built, and held back by the launch scope. They are a
natural "come and see my base" moment between friends and cost nothing on
the server. Caleb's call (3 December 2026): ship them in Early Access. This
is a one-line change to `LaunchScope.HELD` plus its test.

### 2.10 Outside the game

- **A Discord** with a channel the server posts to: the week's hall of fame
  and big moments ("the Colossus fell, 14 players took part"), names only
  for players who opted in on the phone's settings.
- **Community playtests** on a fixed day, announced in the phone's news and
  on the Discord.
- The bug report on the phone gets a line linking to the Discord.

Effort: small to medium. Server work: a webhook from the account service.

## Priorities

Effort: S is a day or two of work, M about a week, L more than that.
"Server" means it changes what the server decides; "netcode" means it
changes what is sent and how.

| # | Item | When | Effort | Server or netcode |
| --- | --- | --- | --- | --- |
| 2.8 | Mute, report, blocked never grouped (built) | Early Access must-have | S-M | Server (account service) |
| 1.1 | Start new players online | Early Access must-have | S | None |
| 1.1 | Offline counts for what can't be traded (B), built | Early Access | S-M | None |
| 1.1 | Private Frostline expeditions (A) | First update | M-L | Server (sessions) |
| 1.2 | The lone player's path in the tour | Early Access must-have | S | None |
| 2.1 | Scheduled war events | Early Access must-have | S | Server (data only) |
| 2.4 | People you met (Recent tab, built) | Early Access must-have | S-M | Server |
| 2.2 | Quick-chat lines over the head | Early Access must-have | M | Netcode (small: rides the command) |
| 2.3 | Muster at the gate consoles (built) | Early Access must-have | M | Server |
| 1.4 | Lone-wolf jobs | Early Access, nice to have | S | Server (contracts) |
| 2.9 | Base visits at launch | Early Access must-have | S | None |
| 1.3 | Quiet drops in Ashfront (built) | Early Access, nice to have | M | Server (spawns) |
| 2.5 | War calls and shared rewards | First update (with seasons) | M | Server |
| 2.6 | Commendations and the hall of fame | First update (with seasons) | M | Server |
| 1.6 | Thanks between strangers | First update | S | Rides on 2.2 |
| 1.5 | Hired hands, offline prototype | First update | L | None |
| 1.5 | Hired hands, online | Later | M on top | Server and netcode |
| 2.1 | The Concourse as a hangout | Later | M | None (view only) |
| 2.2 | Say nearby (typed) | Later | M | Server |
| 2.7 | Clan jobs and banners | With the persistent war | M | Server |
| 2.10 | Discord webhook | Later | S-M | Server |
| 2.2 | Proximity voice | Much later | L | Netcode (heavy) |

## Which threads need care

Per the project's model rules, Fable is for core networking and
architecture where precision is critical. On that line:

- **Fable (tell Caleb first):** proximity voice; private Frostline
  expeditions (a session started and closed per group, across the
  program-per-world setup); the online step of hired hands (who may command a bot, what reaches its owner, how it fits the
  interest tiers and the bot budget).
- **Opus, with the online test groups run:** quick-chat lines (they ride
  the command, like emotes, but change what every peer is sent), the gate
  muster, the Recent tab, mute and report, war calls, the hall of fame.
- **Opus or Sonnet, no server change:** the tour's second leg, the online
  default, scheduled events as data, base visits at launch, the Concourse's
  seats and stage.

Nothing here has been started.

## Caleb's calls (3 December 2026)

1. **Start online.** Yes: encourage new players online and start them
   there (1.1). Some worlds count offline both ways: private Frostline
   expeditions on the server, and offline play counting only toward what
   can't be traded (1.1).
2. **No solo-only protection.** Agreed (1.7).
3. **Hired hands.** On the fence; it depends on how strong they are. Open,
   below.
4. **Finding a squad.** As recommended: the gate consoles and the phone, no
   mark on the floor (2.3).
5. **Chat order.** Quick-chat lines first, typed "say nearby" later, voice
   much later (2.2).
6. **Base visits.** Ship them in Early Access (2.9).
7. **Event times.** As recommended: 8 pm US Eastern daily, 2 pm Eastern on
   weekends (2.1).
8. **The Early Access list** in the table is right.

## Still open

1. **Hired hands** (1.5): build the offline prototype, with the limits and
   the bench test in 1.5, and decide on going further once it has been
   measured and played?
