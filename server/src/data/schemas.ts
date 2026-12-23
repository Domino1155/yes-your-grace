import { z } from "zod";

/**
 * Runtime schemas for the canonical game data in shared/data.
 * The server is the authority for gameplay numbers. Client code reads the same
 * files for presentation only and never sends values from them back as truth.
 */

const idSchema = z.string().min(1).max(80);
const ratioSchema = z.number().min(0).max(1);
const percentSchema = z.number().min(0).max(100);
const nonNegativeSchema = z.number().min(0);

export const rewardRefSchema = z.string().regex(/^(nothing|potion|mana|(buff|future):[a-z0-9_]+)$/);

export const buffModifiersSchema = z.object({
  damagePercent: percentSchema.optional(),
  attackSpeedPercent: percentSchema.optional(),
  moveSpeedPercent: z.number().min(-100).optional(),
  damageReduction: percentSchema.optional(),
  bonusMaxHpPercent: percentSchema.optional(),
  manaRegenPercent: percentSchema.optional(),
});

export const balanceSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  status: z.string().optional(),
  rules: z.object({
    minPartySize: z.number().int().min(1).max(4),
    maxPartySize: z.literal(4),
    allowDuplicateHeroes: z.boolean(),
    maxPotions: z.number().int().min(1).max(10),
    potionHealPercent: percentSchema,
    potionReviveHpPercent: percentSchema,
    reviveHoldSeconds: nonNegativeSchema,
    reviveHpPercent: percentSchema,
    reviveRange: nonNegativeSchema,
    interactRange: nonNegativeSchema,
    ropeHitInvulnerability: z.boolean(),
    critMultiplier: z.number().min(1),
    minDamage: z.number().int().min(1),
    maxDefenseReduction: ratioSchema,
    maxDamageReduction: ratioSchema,
    freezeImmunitySeconds: nonNegativeSchema,
    bossFreezeSlowPercent: percentSchema,
    bossFreezeSlowSeconds: nonNegativeSchema,
    reconnectGraceSeconds: nonNegativeSchema,
    lobbyDisconnectGraceSeconds: nonNegativeSchema,
    interpolationDelayMs: nonNegativeSchema,
    serverSimulationRate: z.number().int().min(1).max(60),
    snapshotRate: z.number().int().min(1).max(60),
    inputSendRate: z.number().int().min(1).max(60),
    staminaRegenPerSecond: nonNegativeSchema,
    staminaRegenDelaySeconds: nonNegativeSchema,
    blockStaminaPerSecond: nonNegativeSchema,
    blockMinStamina: nonNegativeSchema,
    blockDamageReduction: ratioSchema,
    dashStaminaCost: nonNegativeSchema,
    dashDistance: nonNegativeSchema,
    dashDurationSeconds: z.number().min(0.01).max(2),
    dashCooldownSeconds: nonNegativeSchema,
    maxMessageBytes: z.number().int().min(1024),
  }),
  partySizeScaling: z
    .array(
      z.object({
        partySize: z.number().int().min(1).max(4),
        enemyHp: z.number().min(0),
        enemyDamage: z.number().min(0),
        bossHp: z.number().min(0),
        bossDamage: z.number().min(0),
      }),
    )
    .length(4),
  notes: z.array(z.string()).optional(),
});

const heroStatsSchema = z.object({
  maxHp: z.number().int().min(1),
  damage: z.number().min(0),
  maxMana: z.number().min(0),
  manaRegenPerSecond: z.number().min(0),
  moveSpeed: z.number().min(0),
  attackIntervalSeconds: z.number().min(0.05),
  defense: ratioSchema,
  critChance: ratioSchema,
  maxStamina: z.number().min(0),
});

const heroAbilitySchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  shortDescription: z.string().optional(),
  description: z.string().min(1),
  inputSlot: z.enum(["primary", "ability1", "ability2"]),
  kind: z.string().min(1),
  targeting: z.string().min(1),
  manaCost: z.number().min(0),
  cooldownSeconds: z.number().min(0),
  castSeconds: z.number().min(0).optional(),
  damageType: z.enum(["physical", "magic"]).optional(),
  baseDamage: z.number().min(0).optional(),
  damageScale: z.number().min(0).optional(),
  range: z.number().min(0).optional(),
  radius: z.number().min(0).optional(),
  arcDegrees: z.number().min(0).max(360).optional(),
  knockback: z.number().min(0).optional(),
  projectileSpeed: z.number().min(0).optional(),
  projectileRadius: z.number().min(0).optional(),
  originHeight: z.number().min(0).optional(),
  splashRadius: z.number().min(0).optional(),
  splashDamageScale: z.number().min(0).optional(),
  explodeVfx: z.string().min(1).optional(),
  durationSeconds: z.number().min(0).optional(),
  ticks: z.number().int().min(1).optional(),
  tickIntervalSeconds: z.number().min(0).optional(),
  channelManaPerSecond: z.number().min(0).optional(),
  healing: z.number().min(0).optional(),
  shield: z.number().min(0).optional(),
  damageReduction: ratioSchema.optional(),
  moveSpeedPercent: z.number().min(-100).max(100).optional(),
  blocksAttack: z.boolean().optional(),
  blocksJump: z.boolean().optional(),
  freezeSeconds: z.number().min(0).optional(),
  slowPercent: percentSchema.optional(),
  slowDurationSeconds: z.number().min(0).optional(),
  buffModifiers: buffModifiersSchema.optional(),
  animation: z.string().min(1),
  vfx: z.string().min(1),
  sfx: z.string().optional(),
});

const heroSchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  role: z.string().min(1),
  roleCode: z.string().min(1),
  tagline: z.string().min(1),
  description: z.string().min(1),
  unlockedByDefault: z.boolean(),
  showcaseAnimation: z.string().min(1),
  accentColor: z.string().regex(/^#[0-9a-fA-F]{6}$/),
  stats: heroStatsSchema,
  abilities: z.array(heroAbilitySchema).min(1),
});

export const heroesSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  heroes: z.array(heroSchema).min(1),
});

const enemyAttackSchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  kind: z.string().min(1),
  minPhase: z.number().int().min(1).max(2),
  range: z.number().min(0).optional(),
  arcDegrees: z.number().min(0).max(360).optional(),
  radius: z.number().min(0).optional(),
  triggerRange: z.number().min(0).optional(),
  triggerMinRange: z.number().min(0).optional(),
  triggerMaxRange: z.number().min(0).optional(),
  projectileSpeed: z.number().min(0).optional(),
  projectileRadius: z.number().min(0).optional(),
  originHeight: z.number().min(0).optional(),
  lockAimPoint: z.boolean().optional(),
  splashRadius: z.number().min(0).optional(),
  splashDamageScale: z.number().min(0).optional(),
  explodeVfx: z.string().min(1).optional(),
  chargeSpeed: z.number().min(0).optional(),
  chargeWidth: z.number().min(0).optional(),
  wallImpactStaggerSeconds: z.number().min(0).optional(),
  flightSeconds: z.number().min(0).optional(),
  fuseSeconds: z.number().min(0).optional(),
  moveSpeedPercent: z.number().min(-100).max(200).optional(),
  durationSeconds: z.number().min(0).optional(),
  tickIntervalSeconds: z.number().min(0).optional(),
  dealsDamage: z.boolean().optional(),
  maxUses: z.number().int().min(1).max(20).optional(),
  summons: z
    .array(
      z.object({
        enemyId: idSchema,
        count: z.number().int().min(1).max(6),
      }),
    )
    .min(1)
    .max(4)
    .optional(),
  buffModifiers: buffModifiersSchema.optional(),
  baseDamage: z.number().min(0),
  damageScale: z.number().min(0),
  cooldownSeconds: z.number().min(0),
  telegraphSeconds: z.number().min(0),
  activeSeconds: z.number().min(0),
  recoverySeconds: z.number().min(0),
  knockback: z.number().min(0).optional(),
  animation: z.string().min(1),
  vfx: z.string().min(1),
});

const enemyBehaviorSchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  kind: z.string().min(1),
  radius: z.number().min(0).optional(),
  minNearbyAllies: z.number().int().min(0).optional(),
  cooldownSeconds: z.number().min(0),
  telegraphSeconds: z.number().min(0),
  durationSeconds: z.number().min(0).optional(),
  buffModifiers: buffModifiersSchema.optional(),
  animation: z.string().min(1),
  vfx: z.string().min(1),
});

const enemySchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  factionId: idSchema,
  tier: z.enum(["regular", "elite", "boss"]),
  role: z.string().min(1),
  description: z.string().min(1),
  sprite: z.object({
    cellWidth: z.number().int().min(1),
    cellHeight: z.number().int().min(1),
    bodyWidth: z.number().min(1),
    bodyHeight: z.number().min(1),
    visualHeight: z.number().min(1),
    feetX: z.number().min(0).optional(),
    feetY: z.number().min(0).optional(),
  }),
  stats: z.object({
    hp: z.number().min(1),
    damage: z.number().min(0),
    moveSpeed: z.number().min(0),
    defense: ratioSchema,
    attackIntervalSeconds: z.number().min(0.05),
    flinchResistance: ratioSchema,
  }),
  poise: z
    .object({
      maxPoise: z.number().min(1),
      recoveryPerSecond: z.number().min(0),
      poiseDamageScale: z.number().min(0),
      breakSeconds: z.number().min(0),
      breakImmunitySeconds: z.number().min(0),
    })
    .optional(),
  ai: z.object({
    profile: z.string().min(1),
    detectRange: z.number().min(0),
    disengageRange: z.number().min(0),
    preferredRange: z.number().min(0),
    retreatRange: z.number().min(0).optional(),
    retreatSpeedPercent: z.number().min(-100).max(200).optional(),
    rangedMinRange: z.number().min(0).optional(),
    rangedMaxRange: z.number().min(0).optional(),
    helpRadius: z.number().min(0).optional(),
    provokedDisengageRange: z.number().min(0).optional(),
    repositionCooldownSeconds: z.number().min(0),
  }),
  attacks: z.array(enemyAttackSchema).min(1),
  behaviors: z.array(enemyBehaviorSchema),
  phases: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        hpAtOrBelowPercent: percentSchema,
        attackGapSeconds: z.number().min(0),
        moveSpeedPercent: z.number().min(-100).max(200),
        attackWeights: z.record(z.string(), z.number().min(0)),
        enterVfx: z.string().optional(),
        enterSfx: z.string().optional(),
      }),
    )
    .optional(),
  boss: z
    .object({
      intro: z.object({
        cinematicId: idSchema,
        durationSeconds: z.number().min(0),
        invulnerable: z.boolean(),
        bossBarDelaySeconds: z.number().min(0),
        musicCue: z.string().min(1),
      }),
      death: z.object({
        durationSeconds: z.number().min(0),
        invulnerable: z.boolean(),
        stopEnemySpawns: z.boolean(),
      }),
      arena: z.object({
        lockCamera: z.boolean(),
        halfWidth: z.number().min(1),
      }),
    })
    .optional(),
});

export const enemiesSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  factions: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        description: z.string().min(1),
        enemyIds: z.array(idSchema).min(1),
      }),
    )
    .min(1),
  enemies: z.array(enemySchema).min(1),
});

export const buffsSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  stackingRule: z.string().min(1),
  buffs: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        description: z.string().min(1),
        durationSeconds: z.number().min(0.1),
        maxStacks: z.number().int().min(1),
        stacking: z.literal("refresh"),
        modifiers: buffModifiersSchema,
        sourceTypes: z.array(z.enum(["pickup", "civilian"])).min(1),
        icon: z.string().min(1),
        color: z.string().regex(/^#[0-9a-fA-F]{6}$/),
        applyVfx: z.string().min(1),
        expireVfx: z.string().min(1),
        uiPriority: z.number().int(),
      }),
    )
    .min(1),
});

const lootTableSchema = z.object({
  id: idSchema,
  rolls: z.number().int().min(1).max(5),
  entries: z
    .array(
      z.object({
        reward: rewardRefSchema,
        weight: z.number().min(0),
      }),
    )
    .min(1),
});

export const lootSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  worldPickup: z.object({
    potionPickupRadius: z.number().min(0),
    buffPickupRadius: z.number().min(0),
    /** Phase 7: mana pickups, any other pickup kind, and the mana a draught restores. */
    manaPickupRadius: z.number().min(0).optional(),
    defaultPickupRadius: z.number().min(0).optional(),
    potionAtCapacity: z.literal("leave_in_world"),
    manaRestoreAmount: z.number().min(1).optional(),
    manaAtFull: z.literal("leave_in_world").optional(),
    dropLifetimeSeconds: z.number().min(0),
    claimLockSeconds: z.number().min(0),
  }),
  containers: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        description: z.string().min(1),
        openMethod: z.enum(["attack", "interact"]),
        hitPoints: z.number().min(1),
        interactHoldSeconds: z.number().min(0).optional(),
        sprite: z.string().min(1),
        lootTableId: idSchema,
        collision: z.object({
          width: z.number().min(1),
          height: z.number().min(1),
        }),
      }),
    )
    .min(1),
  lootTables: z.array(lootTableSchema).min(1),
});

export const civiliansSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  types: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        description: z.string().min(1),
        spriteSet: z.string().min(1),
        ropeHitPoints: z.number().min(1),
        ropeHurtbox: z.object({
          width: z.number().min(1),
          height: z.number().min(1),
          offsetX: z.number(),
          offsetY: z.number(),
        }),
        civilianInvulnerable: z.literal(true),
        states: z.array(z.enum(["tied", "freed", "rescued"])).length(3),
        ropeState: z.object({
          idleAnimation: z.string().min(1),
          hitAnimation: z.string().min(1),
          breakAnimation: z.string().min(1),
          breakVfx: z.string().min(1),
        }),
        freedState: z.object({
          animation: z.string().min(1),
          interactionIndicator: z.boolean(),
          durationSeconds: z.number().min(0),
        }),
        rewardState: z.object({
          animation: z.string().min(1),
          vfx: z.string().min(1),
          sfx: z.string().min(1),
        }),
        rewardTableId: idSchema,
        allowMultipleClaims: z.literal(false),
      }),
    )
    .min(1),
  rewardTables: z.array(
    lootTableSchema.extend({
      potionAtCapacity: z.literal("reroll_among_buffs"),
    }),
  ),
  rescueFlow: z.array(z.string().min(1)),
});

const spawnSchema = z.object({
  enemyId: idSchema,
  count: z.number().int().min(1).max(20),
  spawnPoint: z.string().min(1),
});

const waveSchema = z.object({
  id: idSchema,
  trigger: z.enum(["enter", "previous_wave_cleared", "boss_intro"]),
  delaySeconds: z.number().min(0),
  spawns: z.array(spawnSchema).min(1),
});

const sectionSchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  kind: z.enum(["intro", "combat", "rescue", "traversal", "explore", "elite_combat", "rest", "boss"]),
  targetSeconds: z.number().int().min(1),
  arenaLock: z.boolean(),
  introText: z.string().optional(),
  waves: z.array(waveSchema),
  loot: z.array(
    z.object({
      placementId: idSchema,
      containerId: idSchema,
      spawnPoint: z.string().min(1),
    }),
  ),
});

/** Replay rewards: one medal category from the numbers a mission run already records. */
const medalCategorySchema = z.object({
  label: z.string().min(1),
  /** "lower" (time, downs) gives gold when the value is <= threshold; "higher" when >= threshold. */
  direction: z.enum(["lower", "higher"]),
  gold: z.number().min(0),
  silver: z.number().min(0),
  bronze: z.number().min(0),
});

/** Replay rewards: medals from time, civilians, containers and downs, plus a rank per hero. */
const medalsSchema = z.object({
  version: z.literal(1),
  points: z.object({
    gold: z.number().int().min(1),
    silver: z.number().int().min(1),
    bronze: z.number().int().min(1),
  }),
  ranks: z
    .array(
      z.object({
        id: z.string().regex(/^[A-Z][A-Z0-9_-]{0,7}$/),
        title: z.string().min(1),
        minScore: z.number().int().min(0),
      }),
    )
    .min(1),
  categories: z.object({
    time: medalCategorySchema,
    civilians: medalCategorySchema,
    containers: medalCategorySchema,
    downs: medalCategorySchema,
  }),
});

const missionSchema = z.object({
  id: idSchema,
  order: z.number().int().min(1),
  chapter: z.string().min(1),
  name: z.string().min(1),
  /** Multiplayer server encounter (compact co-op layout). Solo uses the mission's default full layout. */
  encounterId: z.string().min(1).optional(),
  description: z.string().min(1),
  briefing: z.string().min(1),
  environmentTheme: z.string().min(1),
  music: z.object({
    exploration: z.string().min(1),
    combat: z.string().min(1),
    boss: z.string().min(1),
    victory: z.string().min(1),
  }),
  estimatedMinutes: z.object({
    min: z.number().int().min(1),
    target: z.number().int().min(1),
    max: z.number().int().min(1),
  }),
  nextMissionId: idSchema.nullable(),
  sections: z.array(sectionSchema).min(1),
  civilians: z.array(
    z.object({
      id: idSchema,
      name: z.string().min(1),
      civilianTypeId: idSchema,
      sectionId: idSchema,
      spawnPoint: z.string().min(1),
      rewardTableId: idSchema,
    }),
  ),
  boss: z.object({
    enemyId: idSchema,
    sectionId: idSchema,
    introCinematicId: idSchema,
    arenaCameraLock: z.boolean(),
    stopEnemySpawnsOnDeath: z.boolean(),
  }),
  completion: z.object({
    title: z.string().min(1),
    summary: z.string().min(1),
  }),
  /** Replay rewards (optional): medals from recorded run numbers and a rank per hero. */
  medals: medalsSchema.optional(),
});

export const missionsSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  startMissionId: idSchema,
  progressionNotes: z.array(z.string().min(1)),
  missions: z.array(missionSchema).min(1),
});

const trainingAttackSchema = z.object({
  id: idSchema,
  name: z.string().min(1),
  description: z.string().optional(),
  kind: z.string().min(1),
  targeting: z.string().min(1),
  manaCost: z.number().min(0).optional(),
  cooldownSeconds: z.number().min(0),
  windupSeconds: z.number().min(0).optional(),
  triggerRange: z.number().min(0).optional(),
  damageType: z.enum(["physical", "magic"]).optional(),
  baseDamage: z.number().min(0),
  damageScale: z.number().min(0),
  range: z.number().min(0).optional(),
  arcDegrees: z.number().min(0).max(360).optional(),
  knockback: z.number().min(0).optional(),
  animation: z.string().min(1),
  vfx: z.string().min(1),
});

const trainingDummyStatsSchema = z.object({
  maxHp: z.number().min(1),
  damage: z.number().min(0),
  maxMana: z.number().min(0),
  manaRegenPerSecond: z.number().min(0),
  moveSpeed: z.number().min(0),
  attackIntervalSeconds: z.number().min(0.05),
  defense: ratioSchema,
  critChance: ratioSchema,
});

/** Phase 2 combat arena configuration (training dummies, spawns, buff pedestals). */
export const trainingSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  status: z.string().optional(),
  arena: z.object({
    width: z.number().min(640).max(4096),
    height: z.number().min(360).max(1080),
    groundY: z.number().min(100),
    spawnX: z.number().min(0),
    spawnY: z.number().min(0),
    heroRespawnSeconds: z.number().min(0.1),
    potionsStart: z.number().int().min(0).max(10),
    pedestalRange: z.number().min(1),
    pedestalCooldownSeconds: z.number().min(0),
  }),
  dummies: z
    .array(
      z.object({
        id: idSchema,
        name: z.string().min(1),
        role: z.enum(["passive", "sparring"]),
        description: z.string().optional(),
        respawnSeconds: z.number().min(0),
        body: z.object({
          width: z.number().min(1),
          height: z.number().min(1),
          flinchResistance: ratioSchema,
        }),
        stats: trainingDummyStatsSchema,
        attacks: z.array(trainingAttackSchema),
      }),
    )
    .min(1),
  spawns: z.array(z.object({ dummyId: idSchema, x: z.number(), y: z.number() })).min(1),
  pedestals: z.array(z.object({ buffId: idSchema, x: z.number(), y: z.number() })).min(1),
  // Optional guided tutorial (tutorial mode in the Combat Arena). Steps are
  // data-driven: `goal` names the action the player must show, and `text`
  // placeholders such as {jump} are filled with the current key binding.
  tutorial: z.object({
    title: z.string().min(1),
    subtitle: z.string().min(1),
    stepDoneSeconds: z.number().min(0.1).max(5),
    completeTitle: z.string().min(1),
    completeText: z.string().min(1),
    steps: z
      .array(
        z.object({
          id: idSchema,
          goal: z.enum(["move", "jump", "attack", "ability", "block", "dash", "interact"]),
          title: z.string().min(1),
          text: z.string().min(1),
          amount: z.number().min(1).optional(),
          seconds: z.number().min(0.1).optional(),
        }),
      )
      .min(1),
  }),
});

// Phase 7: save system rules. One entry per hero in the roster, XP values,
// level thresholds and the future-unlock items that loot can hold.
export const progressionSchema = z.object({
  schemaVersion: z.literal(1),
  dataVersion: z.string().min(1),
  save: z.object({
    version: z.number().int().min(1),
    soloStorageKey: z.string().min(1),
    startingPotions: z.number().int().min(0),
    maxPotions: z.number().int().min(1),
    heroes: z
      .array(
        z.object({
          heroId: idSchema,
          unlocked: z.boolean(),
        }),
      )
      .min(1),
    xp: z.object({
      bandit: z.number().min(0),
      boss: z.number().min(0),
      civilian: z.number().min(0),
      container: z.number().min(0),
      pickup: z.number().min(0),
      missionComplete: z.number().min(0),
    }),
    levels: z.array(z.number().int().min(0)).min(1),
    futureUnlocks: z.array(
      z.object({
        id: z.string().regex(/^[a-z0-9_]+$/),
        name: z.string().min(1),
        description: z.string().min(1),
        color: z.string().min(1),
      }),
    ),
  }),
});

export type BalanceData = z.infer<typeof balanceSchema>;
export type HeroesData = z.infer<typeof heroesSchema>;
export type EnemiesData = z.infer<typeof enemiesSchema>;
export type BuffsData = z.infer<typeof buffsSchema>;
export type LootData = z.infer<typeof lootSchema>;
export type CiviliansData = z.infer<typeof civiliansSchema>;
export type MissionsData = z.infer<typeof missionsSchema>;
export type TrainingData = z.infer<typeof trainingSchema>;
export type ProgressionData = z.infer<typeof progressionSchema>;
