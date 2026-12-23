/**
 * Level terrain for the authoritative mission simulation.
 *
 * TypeScript port of client/src/combat/terrain.gd (keep both in sync):
 *   solids:    solid blocks resting on the ground; block walking while the feet
 *              are below `top`; a jump can land on `top`.
 *   platforms: one-way decks; jump up through from below, land on top, walk off
 *              the edge, or hold Crouch and press Jump to drop to the floor below.
 *   stairs:    solid ramps (left end -> right end); walking follows the slope,
 *              the high end blocks walking from the side like a wall.
 */

export interface TerrainSolid {
  id?: string;
  /** Visual kind used by the client (log, barricade, terrace...). */
  kind?: string;
  x0: number;
  x1: number;
  top: number;
}

export interface TerrainPlatform {
  id?: string;
  x0: number;
  x1: number;
  y: number;
}

export interface TerrainStair {
  id?: string;
  x0: number;
  y0: number;
  x1: number;
  y1: number;
}

export interface TerrainLayout {
  solids?: TerrainSolid[];
  platforms?: TerrainPlatform[];
  stairs?: TerrainStair[];
}

export const TERRAIN_STEP_UP = 16;
export const TERRAIN_STEP_DOWN = 14;
export const TERRAIN_EPS = 0.01;
export const TERRAIN_NO_IGNORE = -1.0e9;

export class Terrain {
  groundY: number;
  solids: TerrainSolid[] = [];
  platforms: TerrainPlatform[] = [];
  stairs: TerrainStair[] = [];

  constructor(groundY = 320, layout?: TerrainLayout | null) {
    this.groundY = groundY;
    if (layout) {
      for (const s of layout.solids ?? []) {
        this.solids.push({ id: s.id, kind: s.kind, x0: Number(s.x0 ?? 0), x1: Number(s.x1 ?? 0), top: Number(s.top ?? groundY) });
      }
      for (const p of layout.platforms ?? []) {
        this.platforms.push({ id: p.id, x0: Number(p.x0 ?? 0), x1: Number(p.x1 ?? 0), y: Number(p.y ?? groundY) });
      }
      for (const r of layout.stairs ?? []) {
        this.stairs.push({ id: r.id, x0: Number(r.x0 ?? 0), y0: Number(r.y0 ?? groundY), x1: Number(r.x1 ?? 0), y1: Number(r.y1 ?? groundY) });
      }
    }
  }

  /** Loads an encounter's "terrain" block (same API as client terrain.gd). */
  loadFromEncounter(encounter: { groundY?: number; terrain?: TerrainLayout | null }): void {
    this.groundY = Number(encounter.groundY ?? 320);
    this.solids = [];
    this.platforms = [];
    this.stairs = [];
    const layout = encounter.terrain;
    if (!layout) return;
    for (const s of layout.solids ?? []) {
      this.solids.push({ id: s.id, kind: s.kind, x0: Number(s.x0 ?? 0), x1: Number(s.x1 ?? 0), top: Number(s.top ?? this.groundY) });
    }
    for (const p of layout.platforms ?? []) {
      this.platforms.push({ id: p.id, x0: Number(p.x0 ?? 0), x1: Number(p.x1 ?? 0), y: Number(p.y ?? this.groundY) });
    }
    for (const r of layout.stairs ?? []) {
      this.stairs.push({ id: r.id, x0: Number(r.x0 ?? 0), y0: Number(r.y0 ?? this.groundY), x1: Number(r.x1 ?? 0), y1: Number(r.y1 ?? this.groundY) });
    }
  }

  isEmpty(): boolean {
    return this.solids.length === 0 && this.platforms.length === 0 && this.stairs.length === 0;
  }

  stairY(r: TerrainStair, x: number): number {
    const span = r.x1 - r.x0;
    if (Math.abs(span) <= 0.0001) return r.y1;
    const k = Math.min(1, Math.max(0, (x - r.x0) / span));
    return r.y0 + (r.y1 - r.y0) * k;
  }

  /** All floor heights under the feet line at x (base ground included). */
  surfacesAt(x: number): number[] {
    const out: number[] = [this.groundY];
    for (const s of this.solids) {
      if (x >= s.x0 - TERRAIN_EPS && x <= s.x1 + TERRAIN_EPS) out.push(s.top);
    }
    for (const p of this.platforms) {
      if (x >= p.x0 - TERRAIN_EPS && x <= p.x1 + TERRAIN_EPS) out.push(p.y);
    }
    for (const r of this.stairs) {
      const rx0 = Math.min(r.x0, r.x1);
      const rx1 = Math.max(r.x0, r.x1);
      if (x >= rx0 - TERRAIN_EPS && x <= rx1 + TERRAIN_EPS) out.push(this.stairY(r, x));
    }
    return out;
  }

  /** Floor a walking character follows at x from height y, or NaN when it walked off an edge. */
  walkFloor(x: number, y: number): number {
    let best = Number.NaN;
    for (const f of this.surfacesAt(x)) {
      if (f >= y - TERRAIN_STEP_UP - TERRAIN_EPS && f <= y + TERRAIN_STEP_DOWN + TERRAIN_EPS) {
        if (Number.isNaN(best) || f < best) best = f;
      }
    }
    return best;
  }

  /** Nearest floor strictly below y at x, or NaN at/below the base ground. */
  floorBelow(x: number, y: number): number {
    let best = Number.POSITIVE_INFINITY;
    for (const f of this.surfacesAt(x)) {
      if (f > y + TERRAIN_EPS && f < best) best = f;
    }
    return best < Number.POSITIVE_INFINITY ? best : Number.NaN;
  }

  /** Floor the feet land on when falling from prevY to newY at x. Floors at/below ignoreY are skipped. */
  landFloor(x: number, prevY: number, newY: number, ignoreY = TERRAIN_NO_IGNORE): number {
    let best = Number.POSITIVE_INFINITY;
    for (const f of this.surfacesAt(x)) {
      if (f < prevY - TERRAIN_EPS) continue;
      if (f <= ignoreY + TERRAIN_EPS) continue;
      if (f <= newY + TERRAIN_EPS && f < best) best = f;
    }
    return best < Number.POSITIVE_INFINITY ? best : Number.NaN;
  }

  /**
   * Landing on a stair ramp when an airborne actor sweeps low over its low end:
   * the feet move from (prevX, prevY) to (x, newY) and end below the ramp
   * surface at x. Returns the ramp height at x when the actor was above the
   * ramp (or beside it) before the step; NaN otherwise. Without this an actor
   * that jumps far at a low height enters the wedge under the stairs and lands
   * on the ground inside it.
   */
  rampLand(x: number, prevX: number, prevY: number, newY: number, ignoreY: number = TERRAIN_NO_IGNORE): number {
    let best = Number.POSITIVE_INFINITY;
    for (const r of this.stairs) {
      const rx0 = Math.min(r.x0, r.x1);
      const rx1 = Math.max(r.x0, r.x1);
      if (x < rx0 - TERRAIN_EPS || x > rx1 + TERRAIN_EPS) continue;
      const s = this.stairY(r, x);
      if (s <= ignoreY + TERRAIN_EPS) continue;
      if (newY <= s + TERRAIN_EPS) continue;
      if (prevX >= rx0 - TERRAIN_EPS && prevX <= rx1 + TERRAIN_EPS && prevY > this.stairY(r, prevX) + TERRAIN_EPS) continue;
      if (s < best) best = s;
    }
    return best < Number.POSITIVE_INFINITY ? best : Number.NaN;
  }

  /** Floor a Crouch + Jump drop reaches from a one-way platform at (x, y), or NaN when not available. */
  dropFloor(x: number, y: number): number {
    let onPlatform = false;
    for (const p of this.platforms) {
      if (x >= p.x0 - TERRAIN_EPS && x <= p.x1 + TERRAIN_EPS && Math.abs(p.y - y) <= 0.5) {
        onPlatform = true;
        break;
      }
    }
    if (!onPlatform) return Number.NaN;
    return this.floorBelow(x, y);
  }

  /**
   * Horizontal collision with solid blocks and the side of stairs; returns the
   * allowed x. `grounded` actors may step into a solid whose top is at most
   * TERRAIN_STEP_UP above the feet (how a ramp joins the terrace it leads to);
   * airborne actors are blocked by the full face of every solid.
   */
  blockX(oldX: number, newX: number, feetY: number, halfW: number, grounded = true): number {
    const rise = grounded ? TERRAIN_STEP_UP : 0;
    if (newX > oldX) {
      for (const s of this.solids) {
        // The leading edge of the body may not enter the solid while the feet
        // are below its top. `oldX < s.x0` also catches a body that only
        // grazes the face (half over the solid) after landing beside it.
        if (feetY > s.top + rise + TERRAIN_EPS && oldX < s.x0 && newX + halfW > s.x0) {
          newX = Math.min(newX, s.x0 - halfW);
        }
      }
      for (const r of this.stairs) {
        if (oldX + halfW <= r.x0 + TERRAIN_EPS && newX + halfW > r.x0 && feetY > this.stairY(r, r.x0) + rise + TERRAIN_EPS) {
          newX = Math.min(newX, r.x0 - halfW);
        }
      }
    } else if (newX < oldX) {
      for (const s of this.solids) {
        if (feetY > s.top + rise + TERRAIN_EPS && oldX > s.x1 && newX - halfW < s.x1) {
          newX = Math.max(newX, s.x1 + halfW);
        }
      }
      for (const r of this.stairs) {
        if (oldX - halfW >= r.x1 - TERRAIN_EPS && newX - halfW < r.x1 && feetY > this.stairY(r, r.x1) + rise + TERRAIN_EPS) {
          newX = Math.max(newX, r.x1 + halfW);
        }
      }
    }
    return newX;
  }
}
