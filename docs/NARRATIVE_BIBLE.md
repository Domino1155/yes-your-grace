# Realmbreakers — The Legend of Drakmor: Narrative Bible

| Field | Value |
| --- | --- |
| Document version | 1.0 |
| Date recorded | 2026-12-21 |
| Status | **Authoritative narrative reference for the entire game.** Supplied by the project owner. |
| Scope | Nine-mission campaign blueprint. **Missions 1 and 2 (Blackthorn Fortress) are built in the current development scope.** Missions 3–9 are blueprint only. |
| Related documents | [Game Design Document](GAME_DESIGN.md), [Art Direction](ART_DIRECTION.md), [Development Roadmap](DEVELOPMENT_ROADMAP.md), [Technical Architecture](TECHNICAL_ARCHITECTURE.md) |

**Authority rule:** when any design, level, boss, enemy, dialogue, cutscene, UI or art decision touches story, this document controls. If another document conflicts with this bible, this bible wins and the other document must be corrected. Earlier placeholder lore is superseded. In particular, the Mission 1 boss placeholder "Bandit Captain" is now **Rusk, the Bandit Captain**.

**Campaign premise:** rescue Princess Elara and defeat the dragon Drakmor. The deeper truth is that Drakmor is a guardian of the Eternal Seal, and the real enemy is Lord Malrec and the Order of the Ashen Crown, who seek to free Nharos, the God of Ruin.

**Development priority:** build **Mission 1 — Bandit Territory** first. Do not implement all nine missions at once. Keep the mission architecture ready for the full campaign, but create only content assigned to the current phase. Do not add Missions 2–9 to playable data until their phases are approved.

---

## 1. Campaign at a Glance

| # | Mission | Environment | Enemy faction | Boss | Story lead to next mission |
| ---: | --- | --- | --- | --- | --- |
| 1 | Bandit Territory | Medieval forest, wooden fortifications, abandoned villages, bandit camps, watchtowers, bridges, burning settlements | Bandits | **Rusk, the Bandit Captain** | Rusk was paid to block the northern road. He drops an Ashen Crown insignia and points to "the commander" at Blackthorn Fortress. |
| 2 | Blackthorn Fortress | Stone fortress, siege equipment, training grounds, guard towers, underground prison cells | Mercenaries | **General Kael Vorn, the Iron Warlord** | A sealed letter carries Malrec's seal (identity unknown). Kael sends the heroes to Vespera, a necromancer in the burial city. |
| 3 | The Forgotten Graveyard | Graveyard, tombs, broken statues, ruined temples, catacombs, green flames | Undead and Skeletons | **Vespera, the Necromancer Queen** | An ancient tablet describes five relics and the Eternal Seal. It shows a serpent woman guarding a temple. |
| 4 | The Temple of Mirrors | Greek-inspired mountain temple, marble pillars, statues, gold ornaments, mirrors, petrified warriors | Gorgons and Petrified Guardians | **Thyria, the Gorgon Queen** | The Eye of Truth shows Malrec, a black throne, Drakmor and a far larger entity beneath the earth. Thyria says Drakmor is a prisoner or guardian, not the master of the darkness. The next relic lies in the Skyreach Peaks. |
| 5 | The Skyreach Peaks | Mountain peaks, floating ruins, broken bridges, cliff paths, waterfalls, sky temples, storms | Harpies and Gryphons | **Nyxara, the Harpy Matriarch** | The Stormheart was corrupted by the Ashen Crown. Nyxara says a great serpent beneath the sea carries another relic. |
| 6 | The Drowned Kingdom | Flooded coastal ruins, broken temples, giant statues, underwater caves, shipwrecks, sea cliffs, storms | Corrupted sea creatures | **Thalassor, the Ancient Kraken** | The Tidal Heart speaks: "Three hearts remain... Beware the one who walks beside the King." The next relic lies in the Ashen Wastes. |
| 7 | The Ashen Wastes | Lava rivers, blackened forests, ruined fortresses, giant bones, fire pits, volcanic land | Corrupted mythical creatures and fire beasts | **Pyranthos, the Chimera King** | The Ember Core is recovered. Pyranthos warns: "The crown... must never be completed..." Four relics are now held. Dreadmaw awaits. |
| 8 | Dreadmaw, the Dragon's Lair | Volcanic fortress, stone gates, lava waterfalls, dragon statues, obsidian halls | Corrupted Guardians, Ashen Crown Cultists, Dragon Servants | **Drakmor, the Ancient Dragon** | At 20% HP Drakmor is struck by an Ashen Crown ritual. Elara reveals he took her to protect her. Malrec has taken the fifth relic, the Crown of Eternity, beneath the palace. |
| 9 | The Fall of Eldoria | Corrupted royal capital, burning buildings, black sky, floating magical structures, marching undead | Ashen Crown Cultists, Undead Armies, Corrupted Guardians | **Lord Malrec, Vessel of Nharos** → **Nharos, the God of Ruin** | Malrec completes the ritual and becomes Nharos's vessel. Elara restores the Eternal Seal while the heroes survive Nharos's final assault. |

---

## 2. The World and Its History

The game takes place in the ancient kingdom of **Eldoria**, a once-prosperous realm of vast forests, fortified cities, forgotten temples, mountain ranges and lands of mythical creatures.

For centuries, Eldoria lived in peace under the **Eternal Seal**, a magical barrier created thousands of years ago by an alliance of ancient kings, dragons and divine beings. The Seal imprisons a primordial entity called **Nharos, the God of Ruin**.

Nharos is neither human nor a god in the ordinary sense. He is an ancient being whose power can corrupt the living, command the dead and bend mythical creatures to his will. He is imprisoned beneath the volcanic mountain of **Dreadmaw**.

The Eternal Seal is maintained by **five ancient relics**, scattered across the world and guarded by powerful beings. Over the centuries, the relics faded into legend. The people of Eldoria forgot why the Seal existed.

One person never forgot: the King's trusted advisor, **Lord Malrec**. For years, Malrec secretly worked to weaken the Seal and awaken Nharos. His goal is to become immortal and rule the world beside the ancient entity. To do this, he needs the blood of the royal bloodline.

That blood runs in **Princess Elara**.

### The five relics and their guardians

The first four relics are guarded by ancient beings who are corrupted or tested during the campaign. The fifth is hidden beneath the royal palace.

| Relic | Guardian | Mission | State when found |
| --- | --- | --- | --- |
| Eye of Truth | Thyria, the Gorgon Queen | 4 — The Temple of Mirrors | Guarded willingly; reveals hidden memories and magical deception. |
| Stormheart | Nyxara, the Harpy Matriarch | 5 — The Skyreach Peaks | Corrupted by the Ashen Crown; recovered after Nyxara's defeat. |
| Tidal Heart | Thalassor, the Ancient Kraken | 6 — The Drowned Kingdom | Guardian corrupted by the Ashen Crown; rises after his defeat. |
| Ember Core | Pyranthos, the Chimera King | 7 — The Ashen Wastes | Guardian corrupted by the Ashen Crown; freed after his defeat. |
| Crown of Eternity | Hidden beneath the royal palace | 9 — The Fall of Eldoria | Taken by Malrec for the final ritual. Shatters when Nharos awakens. |

### The Order of the Ashen Crown

The Order of the Ashen Crown is the secret organisation behind much of the evil in Eldoria. Its members include corrupt nobles, mercenary commanders, necromancers, cultists, corrupted mythical creatures and former royal soldiers.

The Order's sign is a **black metal crown surrounded by five burning points**. It becomes recognisable to players over the campaign through letters, maps, ancient inscriptions, magical visions, boss dialogue, environmental details and corrupted creatures.

The Order wants the five relics that maintain the Eternal Seal. Its members have infiltrated several factions. Not every enemy knows who they serve. Some are paid mercenaries. Others were promised power, wealth or immortality. Every boss has information, an artefact or a clue that connects back to Malrec and the Order.

---

## 3. Main Characters

### King Aldric III

- **Role:** King of Eldoria. Father of Princess Elara. The heroes' patron.
- **Character:** A respected ruler of decades. Honourable, commanding, protective and determined. He is courageous but increasingly desperate after his daughter's disappearance. He shows the weight of responsibility and recent grief.
- **Design reference:** An older, imposing king with silver hair, a thick beard, a golden crown and elaborate royal armour.
- **What he knows:** He believes Drakmor destroyed several villages and kidnapped Elara. He assembles exceptional warriors and sends them to find the dragon's lair and bring his daughter home.
- **What he does not know:** His trusted advisor Malrec is responsible for much of the kingdom's suffering.
- **Story arc:** Wrongly blames Drakmor. Is imprisoned by Malrec during Mission 9. Is freed at the end and learns the truth.

### Princess Elara

- **Role:** The King's only daughter. The carrier of the royal bloodline needed to restore or destroy the Eternal Seal.
- **Character:** Intelligent, brave, compassionate and determined. She knows far more about Eldoria's ancient history than most people realise. She becomes an active part of the story, not a prize waiting to be rescued.
- **Design reference:** A young princess with long silver-blonde hair, blue eyes, elegant royal clothing and a small ancient-looking pendant around her neck.
- **Secret:** Unknown to her father, she carries the bloodline of the original guardians of the Eternal Seal. Her blood is the final component needed to restore or destroy it.
- **What happened to her:** Malrec took her to use her blood in the ritual to awaken Nharos. Drakmor took her from Malrec's reach to protect her. She is alive in Dreadmaw. In Mission 9 she helps restore the Seal.

### Lord Malrec — The Royal Advisor

- **Role:** The King's most trusted advisor. Secret leader of the Order of the Ashen Crown. The true architect of the campaign's suffering.
- **Character:** Tall, slender elderly nobleman with pale skin, long grey hair, dark ceremonial robes, a silver staff and an unusually calm expression. He appears wise and respectable. He believes the world is weak and peace has made humanity complacent. He wants to awaken Nharos and rule a new immortal empire.
- **Design reference:** Elderly nobleman in dark ceremonial robes with a silver staff; his appearance initially suggests wisdom and authority.
- **What he did:** Weakened the Seal for years, orchestrated Elara's disappearance, manipulated Drakmor's reputation, lied to the King, corrupted mythical guardians, and used mercenaries, bandits and necromancers to gather relics and block the roads.
- **Presence in the campaign:** Appears occasionally through magical projections, letters and brief cinematic appearances. Players should not suspect him at first. His personal seal appears on Kael's letter in Mission 2 before his identity is revealed.
- **Final form:** In Mission 9, Malrec floats above the ground in dark ceremonial armour. His eyes glow purple and black. Magical tendrils emerge from his back, and the Crown of Eternity floats above his head. He becomes the vessel of Nharos. His human voice can still be heard beneath Nharos's voice.

### Drakmor — The Dragon of Dreadmaw

- **Role:** The ancient dragon who appears to be the main villain. In truth, one of the last guardians of the Eternal Seal.
- **Character:** Extraordinary intelligence, far older than the kingdom, powerful and terrifying. He cannot communicate easily with humans. Malrec's forces and the destruction they cause make Drakmor appear guilty.
- **Design reference:** An enormous ancient dragon with dark obsidian scales, glowing crimson eyes, enormous horns, scarred wings, a powerful tail and molten orange light glowing between the chest scales. His wings should dominate the screen when extended. He should be substantially larger than every previous boss.
- **What he did:** Discovered Malrec's plan to use Elara's blood. Took Elara to protect her and to prevent Malrec from completing the ritual. He tried to warn the kingdom, but Malrec had already corrupted it.
- **Reveal:** Mission 8. At about 20% HP, an Ashen Crown ritual strikes him. Elara stops the heroes from finishing him and explains the truth. Drakmor tells them the fifth relic and Malrec are in the throne room. He dies, or appears to die; see "Open narrative choices" at the end of this document.

### Nharos — The God of Ruin

- **Role:** The primordial entity imprisoned beneath Dreadmaw by the Eternal Seal. Ultimate source of the Ashen Crown's power and the final boss.
- **Design reference:** A colossal entity with a humanoid upper body, dark stone armour, multiple glowing crimson eyes, enormous horns and several magical tendrils on its back. Its body looks like ancient black stone and living darkness. It must be vastly larger than Malrec and more terrifying than Drakmor.
- **Voice and presence:** Speaks in a huge ancient voice. Malrec's voice can occasionally surface beneath it.
- **Final defeat:** Elara completes the restored Seal ritual. Nharos is overwhelmed, cracks and is dragged back beneath the palace. The Crown of Eternity disappears. Malrec briefly returns to human form and collapses.

---

## 4. The Campaign — Mission-by-Mission

Each mission must feel like a continuation of the previous one. Bosses have individual personalities, unique appearances, distinctive combat mechanics and memorable death sequences. Defeating a boss reveals information that leads naturally to the next mission.

---

### Mission 1 — Bandit Territory

**Environment reference:** A dense medieval forest with wooden fortifications, abandoned villages, bandit camps, watchtowers, bridges and burning settlements. The mission opens inside the royal castle throne room.

**Enemy faction:** Bandits.

**Boss:** Rusk, the Bandit Captain.

#### Story

The game begins inside the royal castle. King Aldric III summons the heroes to his throne room. Princess Elara has disappeared. Several villages have been destroyed, royal caravans have been attacked, and witnesses claim they saw an enormous dragon flying towards the mountains. The King believes Drakmor took his daughter. He asks the heroes to travel towards Dreadmaw, find the dragon's lair and bring his daughter home.

However, the road to the mountains is blocked by bandits. The bandits have set up several camps throughout the forest and attack anyone who travels through the region. The heroes must fight their way through the bandit territory.

**Mission 1 must introduce:**
- the kingdom of Eldoria and the royal court;
- Princess Elara's disappearance and King Aldric's request;
- the dragon Drakmor as the apparent villain;
- the bandit threat on the road to Dreadmaw;
- the first clue about the Ashen Crown: the black insignia and proof that the bandits were paid by an unknown organisation.

**Mission 1 must not reveal:** Malrec's guilt, Drakmor's true role, or the full history of the Eternal Seal. Those belong to later missions.

#### Boss: Rusk, the Bandit Captain

**Appearance:** A large, muscular bandit with a scarred face, thick beard, battered metal shoulder armour, a fur-lined cloak and an enormous two-handed cleaver. He is approximately twice the height of regular bandits.

**Character:** A ruthless bandit leader who has terrorised the surrounding villages. He is not particularly intelligent, but he is extremely aggressive.

**Abilities:**
1. **Cleaver Smash** — A powerful melee attack.
2. **Ground Slam** — Slams his weapon into the ground, creating an area shockwave.
3. **Shoulder Charge** — Charges towards players.
4. **Berserker Rage** — Temporarily increases attack speed and aggression.
5. **Reinforcements** — Calls additional bandits into the fight.

**Boss introduction:** The heroes enter a large bandit fortress. Rusk sits on a throne made from stolen weapons and treasure. He stands up, laughs and raises his cleaver.

> **Rusk:** "So the King sends his little heroes to clean up his mess?"
>
> "You're a long way from home. Perhaps I'll send your heads back as a gift!"

**Boss defeat:** Rusk falls to his knees. Before dying, he laughs.

> **Rusk:** "You think this is about gold?"
>
> "Fools... We were paid to keep everyone away from the northern road."

He reaches into his armour and throws a black metal insignia onto the ground. It bears the symbol of the Ashen Crown.

> **Rusk:** "The commander... he has the orders... Find him at Blackthorn Fortress..."

Rusk dies.

#### Connection to Mission 2

The heroes discover:
- a map showing a mercenary fortress;
- the Ashen Crown insignia;
- documents proving the bandits were paid by an unknown organisation.

The heroes realise the bandits were not acting independently. Someone organised them. Their next destination is Blackthorn Fortress.

#### Gameplay delivery for Mission 1

- Start with the royal castle throne room scene: King Aldric III, the missing princess and the King's request. Keep it short and readable.
- Move into Bandit Territory: forest paths, bandit camps, watchtowers, bridges, abandoned and burning settlements.
- Include captured villagers, document pickups and environmental signs of bandit occupation.
- Boss arena: the large bandit fortress, with Rusk on his throne of stolen weapons and treasure before the fight.
- Boss fight uses the five abilities above. Reinforcements bring in regular bandits. When Rusk dies, enemy spawning stops.
- Boss defeat plays the dialogue, the thrown Ashen Crown insignia, the map and the documents. The mission ends pointing to Blackthorn Fortress.
- Mission 2 is now playable (2026-12-23 content drop, see [PHASE_11_REPORT.md](PHASE_11_REPORT.md)); this blueprint section stays the reference for its story, enemies and boss.

---

### Mission 2 — Blackthorn Fortress

**Environment reference:** A heavily fortified medieval military stronghold with stone walls, siege equipment, training grounds, guard towers and underground prison cells.

**Enemy faction:** Mercenaries.

**Boss:** General Kael Vorn, the Iron Warlord.

#### Story

The heroes reach Blackthorn Fortress, a stronghold of a mercenary army commanded by General Kael Vorn. His soldiers are paid to block the roads towards the mountains. They attack royal patrols, capture travellers and transport mysterious cargo. The heroes discover that the mercenaries receive large payments from an organisation called the Ashen Crown. Some of the cargo is made of ancient artefacts stolen from royal ruins.

#### Boss: General Kael Vorn

**Appearance:** A towering, heavily armoured warrior in dark steel plate armour, a red cape and a horned helmet. He carries an enormous executioner's sword. His armour bears subtle black crown markings.

**Character:** A highly experienced military commander. Disciplined, intelligent and extremely dangerous. Unlike Rusk, he does not fight recklessly.

**Abilities:**
1. **Executioner's Strike** — A devastating overhead sword attack.
2. **Shield Breaker** — A forward attack that punishes players who stay too close.
3. **Whirlwind** — Spins his enormous sword and damages nearby players.
4. **Commanding Shout** — Calls mercenary reinforcements.
5. **Iron Defence** — Temporarily reduces incoming damage.

**Boss introduction:** The heroes enter the fortress courtyard. Kael stands overlooking his army.

> **Kael:** "I have fought kings, monsters and men who believed themselves gods."
>
> "And now they send me four adventurers?"
>
> "Come then. Let us see what you're worth."

He draws his sword.

**Boss defeat:** Kael drops to one knee.

> **Kael:** "You know nothing of what you've stumbled into..."

He removes a sealed letter from his armour.

> **Kael:** "The old man promised us a new world. A world where death would have no meaning."
>
> "Find the woman in the crypts... She commands the dead. She knows the way."

Kael dies.

#### Gameplay delivery for Mission 2

- Mission 2 is playable (2026-12-23 content drop, see [PHASE_11_REPORT.md](PHASE_11_REPORT.md)).
- Cutscenes (2026-12-24): the intro video `mission_2_intro`, the boss arrival video `mission_2_boss_kael` and the boss defeat video `mission_2_boss_defeat` use the story and dialogue of this section; see [PHASE_11_REPORT.md](PHASE_11_REPORT.md) §9. Missions 4–9 stay blueprint only.

#### Connection to Mission 3

The heroes discover:
- a letter bearing Lord Malrec's personal seal, although his identity is not yet revealed;
- references to a necromancer named Vespera;
- a map showing an abandoned burial city;
- evidence that ancient artefacts are being transported to the necromancer.

The heroes travel to the burial grounds.

---

### Mission 3 — The Forgotten Graveyard

**Environment reference:** A vast ancient graveyard with enormous tombs, broken statues, ruined temples, underground catacombs, green magical flames and skeletal armies.

**Enemy faction:** Undead and skeletons.

**Boss:** Vespera, the Necromancer Queen.

#### Story

The heroes arrive at a forgotten burial city. The dead rise from their graves. Skeletons roam the streets, undead soldiers guard the tombs and strange green flames burn throughout the city. At the centre stands an enormous necromantic tower. The source of the corruption is Vespera.

Vespera was once a royal scholar who studied ancient magic. She joined the Ashen Crown after it promised her the power to conquer death itself. She gathers the souls of the dead to weaken the Eternal Seal.

#### Boss: Vespera, the Necromancer Queen

**Appearance:** A tall, elegant but terrifying sorceress in a torn black ceremonial dress, a dark hood, bone jewellery and a crown made from skeletal fingers. Her eyes glow bright green. She carries a staff topped with a floating skull.

**Character:** She rarely fights directly. She overwhelms opponents with summoned creatures and magical attacks.

**Abilities:**
1. **Skeleton Summoning** — Summons skeletal warriors.
2. **Bone Storm** — Launches a wave of bone projectiles.
3. **Soul Drain** — Drains HP from a player.
4. **Grave Eruption** — Skeleton arms emerge from the ground and damage players.
5. **Undead Army** — Summons a large group of undead enemies.
6. **Death Nova** — Creates a large magical explosion around herself.

**Boss phases:** At approximately 50% HP, Vespera becomes enraged. She floats above the battlefield and summons larger undead creatures. The arena becomes increasingly dangerous.

**Boss introduction:** The heroes enter a massive underground crypt. A green flame ignites. Vespera slowly descends from the ceiling.

> **Vespera:** "The living... always so desperate to preserve their fragile existence."
>
> "Do not worry. Soon, you shall all serve a greater purpose."

She smiles.

**Boss defeat:** Vespera collapses. Her staff breaks. The souls she imprisoned begin to escape.

> **Vespera:** "You cannot stop it..."
>
> "The five relics... the Seal is failing..."
>
> "The Serpent Queen guards the first truth. Seek the Temple of Mirrors..."

She dies.

#### Connection to Mission 4

The heroes discover an ancient tablet. It describes the five relics and the Eternal Seal. The tablet contains an image of a serpent-like woman guarding an ancient temple. The heroes now understand that something much older than the current kingdom is involved. Their next destination is the Temple of Mirrors.

#### Gameplay delivery for Mission 3

- Mission 3 is playable (2026-12-24 content drop, see [PHASE_17_REPORT.md](PHASE_17_REPORT.md)).
- Cutscenes (2026-12-24): the intro video `mission_3_intro`, the Vespera arrival video `mission_3_boss_vespera` and the Vespera defeat video `mission_3_boss_defeat` (with the ancient tablet, the serpent queen and the line "Seek the Temple of Mirrors...") use the story and dialogue of this section; see [PHASE_17_REPORT.md](PHASE_17_REPORT.md) §10. The in-engine `vespera_intro` timeline (5.4 s) and the 3.8 s death clue "AN ANCIENT TABLET" stay in the data as fallback. Missions 4–9 stay blueprint only.

---

### Mission 4 — The Temple of Mirrors

**Environment reference:** An ancient Greek-inspired temple carved into a mountain, filled with marble pillars, statues, golden ornaments, mysterious mirrors and petrified warriors.

**Enemy faction:** Gorgons and Petrified Guardians.

**Boss:** Thyria, the Gorgon Queen.

#### Story

The heroes reach an ancient temple dedicated to forgotten gods. The surrounding area is filled with statues of warriors, creatures and travellers. These are not ordinary statues. They are the remains of those who met the Gorgons.

The temple is guarded by Thyria, the Gorgon Queen. She possesses one of the five relics: the **Eye of Truth**. The Eye reveals hidden memories and exposes magical deception. Thyria has guarded the relic for centuries. She knows that Malrec intends to awaken Nharos. However, she does not trust humans and believes the heroes are simply another group seeking forbidden power.

#### Boss: Thyria, the Gorgon Queen

**Appearance:** A beautiful but terrifying humanoid woman with pale stone-like skin, glowing golden eyes and a crown of living serpents instead of hair. Her lower body becomes a powerful serpent tail covered in dark emerald scales. She wears ancient golden armour.

**Character:** Intelligent, agile and extremely dangerous.

**Abilities:**
1. **Petrifying Gaze** — A focused attack that gradually turns players to stone if they fail to avoid her gaze.
2. **Serpent Strike** — Sends her serpent hair forward to attack.
3. **Stone Curse** — Creates a circular area attack that slows and partially petrifies players.
4. **Mirror Illusion** — Creates magical copies of herself.
5. **Serpent Army** — Summons smaller poisonous serpents.
6. **Stone Prison** — Temporarily traps a player in stone.

**Boss introduction:** The heroes enter the central temple chamber. Hundreds of statues surround the room. A woman's voice echoes through the chamber.

> **Thyria:** "Another group of mortals seeking what they cannot understand."

She emerges from behind a giant statue.

> "Look upon me, and become part of my collection."

**Boss defeat:** Thyria is defeated but does not die immediately. She returns to her human form and speaks.

> **Thyria:** "You are not his servants..."

She looks at the heroes' insignia.

> "The old advisor has deceived you all."

She reveals the Eye of Truth.

> "Look through the Eye. See what the King cannot."

The heroes use the relic. They see a vision of Lord Malrec standing before an enormous black throne. Behind him is the silhouette of a colossal dragon. A second silhouette, far larger than the dragon, moves beneath the earth. Thyria explains:

> "Drakmor is not the master of this darkness."
>
> "He is its prisoner... or perhaps its guardian."

#### Gameplay delivery for Mission 4

- Mission 4 is playable (2026-12-25 content drop, see [PHASE_18_REPORT.md](PHASE_18_REPORT.md)).
- Cutscene videos (2026-12-25): pre-mission intro `mission_4_intro` (53 s, BEGIN → cutscene screen), boss arrival `mission_4_boss_thyria` (31 s, overlay on the boss wave) and boss defeat `mission_4_boss_defeat` (42 s, overlay after Thyria dies, before MISSION SUCCESS). The 5.4 s in-engine `thyria_intro` timeline (name "THYRIA, THE GORGON QUEEN", title "MISTRESS OF THE TEMPLE OF MIRRORS", toast "THYRIA AWAITS", music `boss_thyria`) and the 3.8 s Eye of Truth clue ("Drakmor is not the master of this darkness... Seek the Skyreach Peaks." - Thyria) stay in data as fallbacks. See [PHASE_18_REPORT.md](PHASE_18_REPORT.md) §10.
- Gorgon faction: Petrified Guardian (heavy melee), Gorgon Stalker (ranged), Petrified Sentinel (elite, stone ward for allies) and the boss Thyria, the Gorgon Queen (six attacks, phase 2 at 50 % HP with Serpent Army and Stone Prison).
- Mirror-beam lanes: the lane hazard system with the kind `mirror_beam` (warning "MIRROR BEAM CHARGING  -  GET CLEAR!", flash hit, safe hint "MIRROR BEAM LANE  -  CROSS RIGHT AFTER THE FLASH"), 3 lanes in the Hall of Mirrors, the Mirror Court and the Sun Terrace.
- 12 sections, 16 regular waves = 62 gorgon spawns + boss (encounter HP scale 2.0×), 4 captured travellers, 10 loot containers, temple_of_mirrors procedural theme, online co-op slice `m4_mirror_slice`.
- Mission 3 `nextMissionId` now points to Mission 4; Mission 4 ends in MORE MISSIONS COMING SOON and the completion summary points to Mission 5 (Skyreach Peaks).

---

#### Connection to Mission 5

The Eye of Truth reveals the location of another relic. It lies beyond the mountains, in the ancient Skyreach Peaks. The heroes must travel through the territory of the Harpies to reach it.

---

### Mission 5 — The Skyreach Peaks

**Environment reference:** Enormous mountain peaks, floating ruins, broken bridges, narrow cliffside paths, waterfalls, ancient sky temples and storm-filled skies.

**Enemy faction:** Harpies and Gryphons.

**Boss:** Nyxara, the Harpy Matriarch.

#### Story

The heroes climb towards Skyreach. The mountains are home to ancient flying creatures. Harpies attack from the skies while corrupted gryphons patrol the mountain paths. The creatures have become more aggressive because of the spreading corruption.

At the highest point lies the Nest of Storms. The Harpy Matriarch, Nyxara, guards the second relic: the **Stormheart**. The relic has been corrupted by the Ashen Crown.

#### Boss: Nyxara, the Harpy Matriarch

**Appearance:** A gigantic winged female creature with the upper body of a beautiful but sinister woman and the lower body of a predatory bird. Her enormous black and silver wings spread across much of the screen. She has long silver hair, sharp talons and glowing violet eyes.

**Character:** Extremely fast. She attacks from above and uses wind and lightning.

**Abilities:**
1. **Talon Dive** — Dives towards players with enormous talons.
2. **Wing Storm** — Creates powerful gusts that push players backwards.
3. **Feather Barrage** — Fires razor-sharp feathers.
4. **Lightning Call** — Summons lightning strikes on marked areas.
5. **Sky Screech** — A powerful area scream that damages and stuns players.
6. **Harpy Summoning** — Calls smaller harpies into battle.

**Boss introduction:** The heroes reach the summit. A gigantic shadow passes over them. Nyxara descends from the clouds.

> **Nyxara:** "The mountains have swallowed kings and armies."
>
> "Why should I fear a handful of mortals?"
>
> "Let the storm decide your fate!"

She spreads her wings.

**Boss defeat:** Nyxara falls from the sky. The Stormheart begins glowing. Her expression changes.

> **Nyxara:** "The corruption... it was never ours..."
>
> "The great serpent beneath the sea carries another relic. It has been awakened by the black crown."

She points towards the southern coast and dies.

#### Connection to Mission 6

The heroes acquire the Stormheart. They learn that the Ashen Crown has deliberately corrupted mythical creatures. The next relic is guarded by an ancient Kraken in the drowned coastal ruins.

---

### Mission 6 — The Drowned Kingdom

**Environment reference:** A ruined coastal kingdom with flooded streets, broken temples, enormous stone statues, underwater caves, shipwrecks, sea cliffs and dark storm clouds.

**Enemy faction:** Corrupted sea creatures.

**Boss:** Thalassor, the Ancient Kraken.

#### Story

The heroes reach the remains of an ancient coastal kingdom. The settlement was destroyed centuries ago when the sea suddenly rose and swallowed the city. Its ruins are now home to corrupted sea creatures.

The Kraken, Thalassor, has awakened. He guards the third relic: the **Tidal Heart**. Thalassor was once a guardian of the ancient Seal. The Ashen Crown has corrupted his mind.

#### Boss: Thalassor, the Ancient Kraken

**Appearance:** An enormous ancient sea monster with a massive central body, glowing blue eyes and multiple gigantic tentacles covered in barnacles, scars and ancient runes. His tentacles are so large that they can occupy several sections of the screen.

**Battle setup:** The fight takes place on a ruined coastal platform. The Kraken attacks from the surrounding water and the edges of the battlefield. This is a boss fight, not a naval combat level.

**Abilities:**
1. **Tentacle Slam** — Slams a massive tentacle onto the battlefield.
2. **Whirlpool** — Creates a dangerous swirling water area.
3. **Ink Cloud** — Covers part of the battlefield and reduces visibility.
4. **Crushing Grip** — Attempts to grab a player.
5. **Wave Surge** — Sends a large wave across the platform.
6. **Tentacle Barrage** — Attacks multiple sections of the battlefield.

**Boss introduction:** The heroes approach the ancient harbour. The water begins to move. A gigantic tentacle rises from beneath the surface. Then another. The Kraken emerges.

> **Thalassor:** A deep, monstrous roar echoes across the ruins.

**Boss defeat:** The Kraken begins sinking into the water. His glowing eyes slowly fade. The Tidal Heart rises from the ruins. A voice speaks through the relic.

> **Ancient Voice:** "Three hearts remain..."
>
> "The mountain burns... The dragon waits..."
>
> "Beware the one who walks beside the King."

The heroes realise the conspiracy reaches much closer to the royal palace than they imagined.

#### Connection to Mission 7

The relic reveals the location of the fourth ancient guardian. It lies beyond the volcanic mountains, in the Ashen Wastes. The heroes must travel towards Dreadmaw.

---

### Mission 7 — The Ashen Wastes

**Environment reference:** A volcanic wasteland with rivers of lava, blackened forests, ruined fortresses, giant bones, fire pits and corrupted mythical beasts.

**Enemy faction:** Corrupted mythical creatures and fire beasts.

**Boss:** Pyranthos, the Chimera King.

#### Story

The heroes enter the Ashen Wastes, close to Dreadmaw. The corruption is much stronger here. The land is covered in ash, and volcanic eruptions occur in the distance. The creatures are far more dangerous than anything faced before.

The heroes discover that Malrec's forces have built a ritual site near the entrance to Dreadmaw. The fourth relic, the **Ember Core**, is guarded by Pyranthos. Pyranthos was once a guardian of the volcanic mountain. The Ashen Crown corrupted him, and he now serves as the gatekeeper to Dreadmaw.

#### Boss: Pyranthos, the Chimera King

**Appearance:** A colossal three-headed creature. The main head is a lion with a blazing mane. The second is a horned goat head emerging from its back. The third is a gigantic serpent head extending from its tail. Its body is covered in dark scales and glowing volcanic cracks.

**Character:** Extremely aggressive. Each head has different attack patterns.

**Abilities:**
1. **Lion's Inferno** — The lion head breathes a wide stream of fire.
2. **Serpent Venom** — The serpent head launches poisonous projectiles.
3. **Goat's Fury** — The goat head charges into players.
4. **Volcanic Eruption** — Creates several erupting lava zones.
5. **Triple Assault** — All three heads attack in succession.
6. **Infernal Rage** — At low HP, all three heads become more aggressive.

**Boss introduction:** The heroes enter an enormous volcanic chamber. A roar echoes from the darkness. Pyranthos emerges from a river of lava.

> **Pyranthos:** A three-headed roar shakes the chamber. The boss immediately attacks.

**Boss defeat:** Pyranthos collapses. The Ember Core emerges from his chest. The corruption begins to leave his body. The lion head briefly opens its eyes.

> **Pyranthos:** "The dragon... he has waited..."
>
> "The master comes..."
>
> "The crown... must never be completed..."

The heroes now hold four relics. They realise the final confrontation with Drakmor is near.

#### Connection to Mission 8

The four relics point to Dreadmaw. The heroes move towards the dragon's lair.

---

### Mission 8 — Dreadmaw, the Dragon's Lair

**Environment reference:** A gigantic volcanic fortress built into a mountain, with enormous stone gates, lava waterfalls, ancient dragon statues, obsidian architecture and rivers of molten rock.

**Enemy faction:** Corrupted Guardians, Ashen Crown Cultists and Dragon Servants.

**Boss:** Drakmor, the Ancient Dragon.

#### Story

The heroes reach Dreadmaw. The fortress is enormous, and ancient dragon statues line the entrance. The closer they get to the centre, the stronger the corruption becomes. They fight through the remaining Ashen Crown forces and reach the central chamber.

Princess Elara is there. She is alive. Drakmor stands between the heroes and the princess.

#### Boss: Drakmor, the Ancient Dragon

**Appearance:** A gigantic obsidian-black dragon with enormous wings, four powerful legs, long curved horns, a heavily armoured chest, glowing crimson eyes and molten orange cracks between his scales. When fully extended, his wings dominate the screen. He must be one of the most visually impressive bosses in the game and substantially larger than every previous boss.

**Character:** Intelligent and extremely powerful.

**Abilities:**
1. **Inferno Breath** — Sweeps a massive stream of fire across the battlefield.
2. **Wing Devastation** — Creates a powerful gust that pushes players backwards.
3. **Tail Sweep** — A huge sweeping attack across the ground.
4. **Meteoric Fireballs** — Launches several enormous fireballs.
5. **Dragon's Fury** — Enters an enraged state.
6. **Volcanic Rupture** — Causes sections of the arena to erupt with lava.
7. **Aerial Assault** — Flies above the battlefield and attacks from the air.

**Boss introduction:** The heroes enter the central chamber. Princess Elara stands behind Drakmor. The dragon slowly raises his enormous head.

> **Drakmor:** "YOU HAVE COME TO YOUR DEATH."
>
> "THE SEAL MUST HOLD!"

He spreads his wings. The battle begins.

#### Boss battle twist

At approximately 20% HP, Drakmor suddenly stops attacking. He looks towards the ceiling. A dark magical symbol appears above the chamber: the Ashen Crown insignia. Drakmor roars in pain. Dark energy surrounds his body. He struggles against it.

> **Drakmor:** "NO... NOT NOW!"

A massive magical explosion throws everyone backwards. Princess Elara runs towards the heroes.

> **Elara:** "STOP! HE IS NOT YOUR ENEMY!"

Drakmor collapses. The heroes believe they have defeated the dragon. Elara reveals the truth.

#### The truth about Drakmor

> **Elara:** "He took me to protect me."
>
> "He knew what Malrec was planning."
>
> "He tried to warn my father, but Malrec had already corrupted the kingdom."
>
> "He is one of the last guardians of the Seal."

She points towards the enormous chamber beneath them.

> "The dragon was never trying to destroy Eldoria."
>
> "He was trying to stop something far worse."

Drakmor slowly opens one eye.

> **Drakmor:** "The fifth relic..."
>
> "The crown..."
>
> "Malrec has taken it to the throne..."

His breathing becomes weaker.

> "He has already begun..."

Drakmor dies, or appears to die. This is an open narrative choice; see "Open narrative choices" at the end of this document.

#### Connection to Mission 9

Elara reveals that the final relic, the **Crown of Eternity**, was hidden beneath the royal palace. Malrec has already taken it. He intends to use Elara's blood to complete the ritual. The heroes must return to the kingdom immediately.

---

### Mission 9 — The Fall of Eldoria

**Environment reference:** The royal capital has become a dark, corrupted battlefield. Buildings burn, the sky is black, enormous magical structures float above the castle and skeletal armies march through the streets.

**Enemy faction:** Ashen Crown Cultists, Undead Armies and Corrupted Guardians.

**Final boss:** Lord Malrec, Vessel of Nharos → Nharos, the God of Ruin.

#### Story

The heroes return to Eldoria. The kingdom has fallen into chaos. Malrec has revealed his true identity. The King is imprisoned. The royal palace is the centre of a massive dark ritual. The Ashen Crown controls the royal army, and undead soldiers march through the capital.

The heroes must fight through the city and reach the throne room. Princess Elara explains that her blood can restore the Eternal Seal, but Malrec intends to use it to destroy the Seal completely.

#### First Boss: Lord Malrec, Vessel of Nharos

**Appearance:** Malrec's human form has changed. He floats above the ground. His robes have become dark ceremonial armour. His eyes glow purple and black. Enormous magical tendrils emerge from his back. The Crown of Eternity floats above his head.

**Character:** Immensely powerful. He uses forbidden magic and commands the battlefield.

**Abilities:**
1. **Dark Bolt** — Launches powerful magical projectiles.
2. **Soul Drain** — Drains health from players.
3. **Shadow Rift** — Opens portals that release corrupted enemies.
4. **Void Explosion** — Creates a large area explosion.
5. **Dark Chains** — Temporarily binds players.
6. **Undead Summoning** — Summons skeletal warriors.
7. **Crown of Ruin** — Creates multiple magical attacks across the arena.

**Boss introduction:** The heroes enter the throne room. The King is imprisoned inside a magical barrier. Malrec stands before the Crown of Eternity. He slowly turns.

> **Malrec:** "Ah... My favourite guests."

He looks at Princess Elara.

> "And you brought the final ingredient."

The King shouts:

> **King Aldric:** "Malrec! What have you done?"

Malrec laughs.

> **Malrec:** "I have done what you were too weak to do."
>
> "I have brought an end to death, weakness and the pathetic rule of mortal kings."
>
> "BEHOLD THE NEW WORLD!"

He raises his staff. The ritual begins.

#### First boss phase

The heroes fight Malrec in his empowered human form. He uses spells, summons enemies and creates dangerous area attacks. At approximately 50% HP, the ritual completes. The ground shakes. The sky turns black. The Crown of Eternity shatters. Something enormous awakens beneath the palace.

#### The final reveal — Nharos

**Appearance:** An enormous primordial entity with a humanoid upper body, colossal dark stone armour, multiple glowing crimson eyes, enormous horns and several magical tendrils extending from its back. Its body looks like ancient black stone and living darkness. It is vastly larger than Malrec and more terrifying than Drakmor.

Malrec has not simply summoned Nharos. He has become his vessel. The ancient entity takes control of his body.

> **Nharos:** "THOUSANDS OF YEARS..."
>
> "IMPRISONED BY MORTAL HANDS."
>
> "NOW... THE WORLD SHALL REMEMBER ITS CREATOR."

Malrec's voice can still be heard at times beneath Nharos's voice. The final boss fight begins.

#### Final Boss: Nharos, the God of Ruin

The final battle must be significantly more elaborate than earlier encounters.

**Abilities:**
1. **Worldbreaker** — Slams an enormous fist into the battlefield and creates a devastating shockwave.
2. **Void Eruption** — Opens dark portals beneath players.
3. **Shadow Tendrils** — Attacks multiple areas of the battlefield.
4. **Soul Devourer** — Creates a large area that pulls players towards it.
5. **Ruinous Meteor** — Summons enormous dark meteors.
6. **Cataclysm** — A massive arena-wide attack that requires players to use safe zones.
7. **Eternal Darkness** — Temporarily darkens the battlefield and summons corrupted enemies.

**Final battle phases:**

1. **Phase 1 — The Awakening:** Nharos attacks with powerful physical attacks and dark magic.
2. **Phase 2 — The Rupture:** The battlefield begins to collapse. Platforms become unstable. Lava and magical energy erupt through the arena. Nharos becomes more aggressive.
3. **Phase 3 — The Last Seal:** Elara begins restoring the Eternal Seal and needs time to finish the ritual. The heroes must survive Nharos's final attacks and protect her. Drakmor's voice can be heard through the remaining magic of the four relics: "THE SEAL... MUST HOLD..." The five relics begin to glow. Elara completes the ritual. Nharos is overwhelmed by the returning power of the Seal.

#### Nharos's defeat

Nharos lets out an enormous roar. His body cracks. Dark energy escapes from his armour. The entity is dragged back into the depths beneath the palace. The Crown of Eternity disappears. Malrec briefly returns to his human form.

> **Malrec:** "No..."
>
> "After all these years..."
>
> "I was supposed to rule..."

He looks towards Elara and collapses. The ritual ends. The sky begins to clear. The undead armies fall apart. The corruption leaves Eldoria.

---

## 5. Epilogue — The Kingdom Restored

The heroes stand in the ruined throne room. King Aldric is freed. He embraces his daughter.

> **King Aldric:** "My daughter..."
>
> "I thought I had lost you forever."

Elara explains everything that happened. She tells her father that Drakmor sacrificed himself to protect the kingdom. The King realises that his hatred of the dragon came from lies. He orders the royal historians to restore Drakmor's true legacy. A great monument is built in Drakmor's honour. The heroes are celebrated throughout Eldoria. The kingdom begins to rebuild.

The final scene shows the heroes on a hill overlooking the restored kingdom. In the distance, the volcanic mountain of Dreadmaw is visible. For a moment, a faint red light appears inside the mountain. Then it disappears. The screen fades to black.

**FINAL TEXT:**

> "EVIL MAY SLEEP..."
>
> "BUT LEGENDS NEVER DIE."

**THE END**

---

## 6. Narrative Rules for All Missions

These rules apply whenever new missions, levels, bosses or enemies are introduced.

### A. Every mission must advance the story

- Do not create missions that feel unrelated to the main story.
- Every location must have a reason to exist within the larger conspiracy.
- Every boss must have a reason to be in that location, a connection to the Ashen Crown or the ancient Seal, and must reveal information.
- Every boss must introduce a new mystery or answer an existing one, and lead naturally into the next mission.

### B. Bosses must have personality

Do not make bosses generic monsters. Give each boss:

- a unique appearance;
- a name;
- a background;
- a personality;
- a reason to fight;
- distinctive abilities;
- an introduction cinematic;
- a death animation;
- dialogue or a meaningful story revelation.

Some bosses are evil by choice. Others are corrupted, manipulated or deceived.

### C. Use recurring visual storytelling

The Ashen Crown insignia must appear throughout the campaign so players gradually recognise it. Use letters, maps, ancient inscriptions, magical visions, boss dialogue, environmental details and corrupted creatures. Let players discover the story through gameplay, not only through cutscenes.

### D. Maintain narrative continuity

Remember the events of earlier missions. Do not contradict established story events.

- Rusk's documents lead to Kael.
- Kael's letter leads to Vespera.
- Vespera's tablet leads to Thyria.
- Thyria's vision reveals Drakmor's true purpose.
- Nyxara reveals the corruption of mythical creatures.
- Thalassor reveals the traitor's closeness to the King.
- Pyranthos warns of the Crown.
- Drakmor reveals Malrec's identity and the final threat.
- Malrec's defeat leads to Nharos.

### E. Mission storytelling

Every mission should ideally contain:

1. A short cinematic introduction.
2. The mission title.
3. Environmental storytelling.
4. NPC or character dialogue where it fits.
5. Several enemy encounters.
6. Optional exploration and civilian rescues.
7. A boss introduction.
8. A unique boss battle.
9. A boss death animation.
10. A story revelation.
11. A Mission Success screen.

Keep dialogue short during active gameplay. Important conversations belong before or after combat.

### F. Captured civilians

Include captured civilians in appropriate missions. Not every mission needs the same civilian appearance.

- Villagers captured by bandits (Mission 1).
- Prisoners held by mercenaries (Mission 2).
- Scholars captured by necromancers (Mission 3).
- Travellers petrified or trapped by gorgons (Mission 4).
- Mountain villagers attacked by harpies (Mission 5).
- Survivors trapped in coastal ruins (Mission 6).
- Prisoners held by the Ashen Crown (later missions).

Rescuing civilians rewards players with potions or temporary buffs. Some civilians can give optional pieces of lore.

### G. Future mission expansion

The nine missions in this bible are the complete initial campaign blueprint. Structure the mission system so new missions can be added later. Possible expansions include other ancient guardians, the history of the Eternal Seal, the origins of Nharos, other kingdoms affected by the Ashen Crown, surviving members of the Order and the true origins of Drakmor.

Do not add these expansions to the initial campaign without explicit approval.

---

## 7. Instructions for Development

Treat this document as the authoritative narrative reference for the whole game. Before designing any mission, review its story section here.

When implementing missions:

1. Follow the established storyline.
2. Preserve character identities and motivations.
3. Keep the connections between bosses.
4. Use the specified environments and enemy factions.
5. Use the boss descriptions and abilities as the starting point.
6. Create suitable dialogue and cinematic sequences.
7. Let the narrative shape level design.
8. Keep the story consistent in solo and multiplayer.
9. Do not invent major plot twists that contradict this narrative.
10. Minor characters, dialogue, encounters and environmental storytelling may be expanded where they fit.

**Development priority:** build **Mission 1 — Bandit Territory** only. Mission 1 must introduce the kingdom, the kidnapping of Princess Elara, the King's request and the first clues about the Ashen Crown. Its boss is Rusk, the Bandit Captain. Do not build all nine missions at once. Keep the mission architecture ready for the full story, but create only content assigned to the current phase.

The story must feel like one continuous adventure, not nine disconnected levels. The goal is to make players curious about what happens next, who is behind the conspiracy, and whether Drakmor is really the monster everyone believes him to be.

---

## 8. Project Alignment Notes

These notes track how current project files follow the narrative bible. They do not add new canon.

### Mission 1 scope

- Missions 1, 2 and 3 are the configured missions in `shared/data/missions.json` (`mission_1_bandit_territory` → `mission_2_blackthorn_fortress` → `mission_3_forgotten_graveyard` → `null`).
- Mission 1 data and design use **Rusk, the Bandit Captain** as the boss. His abilities are Cleaver Smash, Ground Slam, Shoulder Charge, Berserker Rage and Reinforcements.
- Rusk is about twice the visible height of a regular 64 px hero, so his visible height is 128 px.
- Mission 1 opens in the royal castle throne room with King Aldric III and then moves into Bandit Territory. The scene of the King's summons is not built yet. It belongs to Phase 6 with the rest of the mission flow.
- Mission 1 ends with Rusk's dialogue, the thrown Ashen Crown insignia, the mercenary fortress map and the payment documents. It points to Blackthorn Fortress, which is now playable as Mission 2. Mission 2 ends with Kael's sealed letter pointing to Vespera in the burial city, which is now playable as Mission 3. Mission 3 ends with Vespera's ancient tablet pointing to the Temple of Mirrors (Mission 4).
- Mission 1 must not reveal Malrec's guilt or Drakmor's true role.
- Missions 4–9 are recorded for planning only. Do not add their missions, bosses, enemy factions or playable content before approval.

### Characters already referenced in art and UI planning

- King Aldric III, Princess Elara, Lord Malrec and Drakmor have design references in this bible. Use them for future character art. Do not finalise their sprites without the normal art drift check.
- The Ashen Crown insignia is a black crown with five burning points. It must be designed before Mission 1's boss defeat reveal is built.
- Nharos must read as far larger and more terrifying than Drakmor. Drakmor must read as larger than all earlier bosses.

### Open narrative choices

These points are left open by the story bible. Decide them when the relevant mission phase is planned, not earlier.

- **Drakmor's fate in Mission 8:** the bible says he "dies, or appears to die, depending on how you want to handle the later revelation." The epilogue shows a faint red light in Dreadmaw after the ending. Decide before Mission 8/9 production whether Drakmor is dead until the epilogue sign or survives in some form.
- **Drakmor's voice in Mission 9:** he can be heard through the remaining magic of the four relics while Elara uses the fifth relic to restore the Seal.
- **Mission 1 throne room dialogue:** the bible gives the scene purpose and the King's character, but no exact lines for the King's summons. Short lines in his voice may be written during Mission 1 production.
- **Open identity of the Tidal Heart's voice:** the bible calls it only "Ancient Voice."

No unresolved point changes the rules, factions, boss names, abilities or mission order in this bible.

