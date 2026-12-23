() => {
  // QA helper for the browser co-op test (not shipped in the client).
  // Runs inside one page of the online mission (screen 'mp_mission'), reads
  // window.__realmbreakers (the online debug state) and sends only normal
  // inputs through window.__realmbreakersTestQueue (held actions, mouse
  // motion for the aim, and key taps to skip videos).
  if (window.__coopBot && window.__coopBot.timer) clearInterval(window.__coopBot.timer);
  const B = window.__coopBot = {
    timer: 0, startedAt: 0, finished: false, endReason: '', capSec: 1500,
    held: {}, lastKey: 0, lastInteract: 0, lastPotion: 0, lastMsg: '', lastAim: '',
    events: [], lastSection: '', wSp: 0, wCl: 0, rescued: 0, boxes: 0,
    // watch: true = let the video play to the end, false = skip it.
    watch: { arrival: false, defeat: false },
    stats: { potions: 0, deaths: 0, blocks: 0, jumps: 0, casts: 0, interacts: 0, revives: 0, potionRevives: 0 },
    lastDowned: false, blockUntil: 0, stillX: 0, stillT: 0, backUntil: 0, backDir: 0, jumpCd: 0,
    lineX: 0, holdT: 0, lastTick: 0,
    cutLog: '', cfg: null,
    elapsed() { return this.startedAt ? (Date.now() - this.startedAt) / 1000 : 0; },
    log(m) { if (m === this.lastMsg) return; this.lastMsg = m; this.events.push({ t: +this.elapsed().toFixed(1), m }); if (this.events.length > 800) this.events.shift(); },
  };
  const q = (o) => { (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []).push(o); };
  const setHeld = (a, want) => { want = !!want; if (!!B.held[a] !== want) { B.held[a] = want; q({ op: 'action', action: a, pressed: want }); } };
  const tap = (a) => { q({ op: 'action', action: a, pressed: true }); q({ op: 'action', action: a, pressed: false }); };
  const releaseAll = () => { for (const a of Object.keys(B.held)) setHeld(a, false); };
  const keyTap = (kc) => { q({ op: 'key', keycode: kc, pressed: true }); q({ op: 'key', keycode: kc, pressed: false }); };
  // camX is the camera centre x; the view is 640 x 360 logical pixels, zoom 1.
  const aim = (wx, wy, camX) => {
    const x = Math.max(2, Math.min(638, 320 + (wx - camX)));
    const y = Math.max(2, Math.min(358, 180 + (wy - 180)));
    const k = Math.round(x * 2) + ',' + Math.round(y * 2);
    if (k !== B.lastAim) { B.lastAim = k; q({ op: 'motion', x, y }); }
  };

  B.tick = () => {
    if (B.finished) return;
    const S = window.__realmbreakers;
    if (!S || !S.screen) return;
    const d = S.data || {};
    const now = Date.now();
    // Timers use real time: a busy page runs the tick far below 50 Hz.
    const dt = B.lastTick ? Math.min(0.5, (now - B.lastTick) / 1000) : 0.02;
    B.lastTick = now;
    if (S.screen === 'cutscene') {
      // Story video before the mission: skip on a key press.
      if (d.state === 'playing' && d.position > 0.4 && now - B.lastKey > 500) { B.lastKey = now; keyTap(80); }
      return;
    }
    if (S.screen !== 'mp_mission') return;
    if (!B.startedAt) { B.startedAt = now; B.log('coop mission started'); }
          if (!B.cfg) {
        B.lineX = ((d.local && d.local.x) || 0) + 650;
        const heroId = (d.players || []).filter(p => p.id === d.localId).map(p => p.heroId)[0] || '';
      B.cfg = heroId === 'templar' ? { heroId, melee: true, primaryRange: 84, abilityId: 'shield', abilityCost: 40 }
        : heroId === 'berserker' ? { heroId, melee: true, primaryRange: 80, abilityId: 'enrage', abilityCost: 30 }
        : heroId === 'healer' ? { heroId, melee: false, primaryRange: 280, abilityId: 'heal', abilityCost: 40 }
        : heroId === 'mage' ? { heroId, melee: false, primaryRange: 520, abilityId: 'ice_blast', abilityCost: 45 }
        : { heroId, melee: false, primaryRange: 620, abilityId: 'volley', abilityCost: 35 };
      B.log('bot hero=' + B.cfg.heroId + ' watchArrival=' + B.watch.arrival + ' watchDefeat=' + B.watch.defeat);
    }
    if (B.elapsed() > B.capSec) { B.finished = true; B.endReason = 'time cap ' + B.capSec; releaseAll(); B.log('TIME CAP'); return; }
    if (d.resultOverlay) {
      releaseAll();
      if (!B.finished) { B.finished = true; B.endReason = 'result ' + ((d.result && d.result.result) || '?'); B.log('result overlay: ' + JSON.stringify({ result: d.result && d.result.result, nextStatus: d.nextStatus })); }
      return;
    }
    // Boss videos (arrival cutscene and boss defeat): wait or skip, per setting.
    const bc = d.bossCutscene || {};
    if (bc.active) {
      releaseAll();
      const kind = bc.kind || '?';
      const tag = kind + ':' + (bc.cutsceneId || '');
      if (tag !== B.cutLog) { B.cutLog = tag; B.log('video start ' + tag + ' dur=' + bc.duration + ' wait=' + (kind === 'defeat' ? B.watch.defeat : B.watch.arrival)); }
      const watch = kind === 'defeat' ? B.watch.defeat : B.watch.arrival;
      if (!watch && bc.time > 1.2 && now - B.lastKey > 500) { B.lastKey = now; keyTap(80); B.log('skip ' + kind + ' video at ' + bc.time + 's state=' + bc.state); }
      return;
    } else if (B.cutLog) { B.log('video end ' + B.cutLog); B.cutLog = ''; }
    const bi = d.mission && d.mission.bossIntro;
    if (bi && bi.active) { releaseAll(); return; }
    const L = d.local || {};
    if (!L.downed && d.mission) {
      const wSp = (d.waves || []).filter(w => w.spawned).length;
      const wCl = (d.waves || []).filter(w => w.cleared).length;
      if (wSp !== B.wSp) { B.wSp = wSp; B.log('waves spawned ' + wSp); }
      if (wCl !== B.wCl) {
        B.wCl = wCl; B.log('waves cleared ' + wCl);
        // Hold the line near the place where the wave died; creep forward slowly.
        const mom = (d.players || []).filter(p => p.id !== d.localId)[0];
        B.lineX = mom && !mom.downed ? Math.min(L.x, mom.x) : L.x;
        B.holdT = 0;
      }
      const rcount = d.mission.rescued || 0;
      if (rcount !== B.rescued) { B.rescued = rcount; B.log('civilians rescued ' + rcount); }
      const bcount = (d.containers || []).filter(c => !c.alive).length;
      if (bcount !== B.boxes) { B.boxes = bcount; B.log('containers opened ' + bcount); }
    }
    if (L.downed) {
      releaseAll();
      if (!B.lastDowned) { B.lastDowned = true; B.stats.deaths++; B.log('DOWNED x=' + Math.round(L.x)); }
      return;
    }
    if (B.lastDowned) { B.lastDowned = false; B.log('revived hp ' + Math.round(L.hp || 0)); }

    const camX = (d.camera && d.camera.x) || 320;
    const hx = L.x;
    const cfg = B.cfg;
    const maxHp = L.maxHp || 1;
    const hpFrac = (L.hp || 0) / maxHp;
    const potions = L.potions || 0;
    const stam = L.stamina != null ? L.stamina : 100;
    const cds = L.cooldowns || {};
    const mates = (d.players || []).filter(p => p.id !== d.localId);
    const downedMate = mates.find(p => p.downed) || null;

    // potion for own health
    if (hpFrac < 0.65 && potions > 0 && now - B.lastPotion > 900) {
      B.lastPotion = now; tap('use_potion'); B.stats.potions++; B.log('potion hp ' + Math.round(L.hp) + ' potions left ' + (potions - 1));
    }

    const all = (d.enemies || []).filter(e => e.alive && e.hp > 0 && e.x != null);
    const boss = all.find(e => e.enemyId === 'rusk') || null;
    const adds = all.filter(e => e !== boss);

    // Block a telegraphed hit that is about to land close by. The online state
    // gives the enemy state ('windup'), a pendingAttack flag and the attack kind.
    let threat = false, rangedThreat = false;
    for (const e of all) {
      const dx = Math.abs(e.x - hx);
      const kind = String(e.pendingKind || '');
      const winding = !!e.pendingAttack || String(e.state || '') === 'windup';
      if (kind === 'projectile') {
        // Hold the guard from the windup until the arrow has flown through.
        if (dx < 420 && (winding || String(e.state || '') === 'recover')) { threat = true; rangedThreat = true; break; }
      } else if (winding && dx < 175) { threat = true; break; }
    }
    if (threat && stam >= 18 && !downedMate) B.blockUntil = now + (rangedThreat ? 950 : 300);
    if (now < B.blockUntil) {
      if (!B.held.block) { B.stats.blocks++; B.log('block'); }
      setHeld('revive', false);
      setHeld('block', true); setHeld('move_left', false); setHeld('move_right', false); setHeld('primary_attack', false);
      return;
    }
    setHeld('block', false);

    const moveAxis = (axis) => {
      if (now < B.backUntil) axis = -B.backDir;
      if (!axis) { setHeld('move_left', false); setHeld('move_right', false); B.stillT = 0; B.stillX = hx; return; }
      setHeld('move_right', axis > 0); setHeld('move_left', axis < 0);
      if (Math.abs(hx - B.stillX) < 0.6) B.stillT += dt; else { B.stillT = 0; B.stillX = hx; }
      if (B.stillT > 0.35 && now - B.jumpCd > 320 && L.onGround) { B.jumpCd = now; tap('jump'); B.stats.jumps++; }
      if (B.stillT > 1.8) { B.stillT = 0; B.backUntil = now + 1150; B.backDir = axis; B.jumpCd = 0; }
    };
    const walk = (tx, stop) => {
      const dx = tx - hx;
      if (Math.abs(dx) <= stop) { moveAxis(0); return true; }
      moveAxis(dx > 0 ? 1 : -1);
      return false;
    };

    // A downed teammate: go and revive. A potion revives at once when the
    // downed ally is in range; holding revive alone must NOT be mixed with the
    // potion press (the server ignores a potion while a revive hold is active).
    if (downedMate) {
      const enemiesNear = all.some(e => Math.abs(e.x - hx) < 140 || Math.abs(e.x - downedMate.x) < 90);
      if (!enemiesNear) {
        setHeld('revive', false); setHeld('primary_attack', false); setHeld('interact', false);
        // The revive is a continuous hold inside the revive range (100 px). Long
        // input gaps make the walk overshoot, so stop well inside the range and
        // hold still: any step that leaves the range cancels the hold.
        if (Math.abs(downedMate.x - hx) > 85) { walk(downedMate.x, 65); return; }
        moveAxis(0);
        if (potions > 0) {
          if (now - B.lastPotion > 650) { B.lastPotion = now; tap('use_potion'); B.stats.potionRevives++; B.log('potion revive ' + downedMate.name + ' x=' + Math.round(hx) + ' dx=' + Math.round(Math.abs(downedMate.x - hx))); }
          return;
        }
        setHeld('revive', true);
        if (!B.held.revive) B.stats.revives++;
        B.log('reviving ' + downedMate.name + ' x=' + Math.round(hx));
        return;
      }
    }
    setHeld('revive', false);

    const doAbility = (tgt, adx) => {
      if (!cfg.abilityId) return;
      const armed = !!L.abilityArmed;
      const ready = !(cds[cfg.abilityId] > 0) && (L.mana || 0) >= cfg.abilityCost;
      const mtNow = mates[0] && !mates[0].downed ? mates[0] : null;
      const mtFracNow = mtNow ? (mtNow.hp || 0) / (mtNow.maxHp || 1) : 1;
      let want = false;
      if (ready) {
        switch (cfg.heroId) {
          case 'archer': want = !!tgt && adx >= 100 && adx <= 380; break;
          // The healer can heal itself and the teammate also outside a fight.
          case 'healer': want = (hpFrac < 0.75 || mtFracNow < 0.75) && (!tgt || adx <= 400); break;
          case 'templar': want = !!tgt && hpFrac < 0.85 && adx >= 30 && adx <= 300; break;
          case 'berserker': want = !!tgt && adx <= 120; break;
          case 'mage': want = !!tgt && adx >= 100 && adx <= 300; break;
          default: want = !!tgt && adx <= 300;
        }
      }
      if (armed && !want) { tap('use_ability'); return; }
      if (armed && want) {
        if (cfg.heroId === 'healer') {
          // Aim the heal area at the teammate when it is the weaker one, else at self.
          const mt = mates[0] && !mates[0].downed ? mates[0] : null;
          const mtFrac = mt ? (mt.hp || 0) / (mt.maxHp || 1) : 1;
          aim(mt && mtFrac < hpFrac ? mt.x : hx, 320 - 22, camX);
        } else aim(tgt.x, tgt.y - 24, camX);
        tap('primary_attack'); B.stats.casts++; B.log('cast ' + cfg.abilityId); return;
      }
      if (want && !armed) { tap('use_ability'); }
    };

    const fight = (target, isBoss) => {
      const dx = target.x - hx;
      const adx = Math.abs(dx);
      const dir = dx >= 0 ? 1 : -1;
      let wmin = 200, wmax = 300;
      if (cfg.melee) { wmin = 12; wmax = 40; }
      else if (cfg.heroId === 'healer') { wmin = 190; wmax = 255; }
      else if (cfg.heroId === 'mage') { wmin = 200; wmax = 340; }
      if (isBoss) {
        if (cfg.heroId === 'berserker') { wmin = 12; wmax = 70; }
        else if (cfg.heroId === 'templar') { wmin = 30; wmax = 70; }
        else if (cfg.heroId === 'healer') { wmin = 190; wmax = 260; }
        else if (cfg.heroId === 'mage') { wmin = 160; wmax = 320; }
        else { wmin = 200; wmax = 300; }
      }
      let axis = 0;
      if (isBoss) {
        const bst = String(target.state || '');
        const pending = String(target.pendingAttack || '');
        const bdist = Math.abs(hx - target.x);
        const away = (hx - target.x) >= 0 ? 1 : -1;
        const ax0 = 13680 + 72, ax1 = 14720 - 72;
        const winding = bst === 'windup' && (pending === 'rusk_shoulder_charge' || ((pending === 'rusk_ground_slam' || pending === 'rusk_whirlwind' || pending === 'rusk_berserker_rage') && bdist < 290) || (pending === 'rusk_cleaver_smash' && bdist < 190) || (pending === 'rusk_blazing_flask' && bdist < 200));
        if (winding || bst === 'charge') {
          if ((away < 0 && hx < ax0 + 70) || (away > 0 && hx > ax1 - 70)) axis = -away; else axis = away;
        } else if (bdist > wmax) axis = -away;
        else if (bdist < wmin) {
          if ((away < 0 && hx < ax0 + 50) || (away > 0 && hx > ax1 - 50)) axis = -away; else axis = away;
        }
        if (hx < ax0 + 20) axis = 1; else if (hx > ax1 - 20) axis = -1;
      } else {
        if (adx < wmin) axis = -dir; else if (adx > wmax) axis = dir;
        if (cfg.melee && stam < 28) axis = -dir;
      }
      // Low health and no potion: keep a wider distance from the bandits.
      if (!isBoss && !cfg.melee && hpFrac < 0.5 && potions === 0) { wmin += 60; wmax += 60; }
      if (!isBoss && !cfg.melee && hpFrac < 0.5 && potions === 0 && adx < wmin + 60) axis = -dir;
      // Ranged hero: any bandit in the face (not only the target) pushes the kiting away.
      if (!isBoss && !cfg.melee) {
        const close = all.filter(e => e !== target && Math.abs(e.x - hx) < 130);
        if (close.length) {
          const near = close.reduce((p, e) => Math.abs(e.x - hx) < Math.abs(p.x - hx) ? e : p, close[0]);
          axis = (hx - near.x) >= 0 ? 1 : -1;
        }
      }
      // Stay with the teammate during a fight (not in the boss arena): no move
      // that widens the gap beyond 150 px, so the party is never split up.
      if (!isBoss) {
        if (mates[0] && !mates[0].downed) {
          const mx = mates[0].x;
          if (axis > 0 && hx - mx > 150) axis = 0;
          else if (axis < 0 && mx - hx > 150) axis = 0;
        }
        // Do not chase far past the line where the last wave died. If the last
        // enemy stands out of reach beyond that line, creep the line forward.
        if (axis > 0 && hx > B.lineX + 180) {
          axis = 0;
          if (adx > cfg.primaryRange + 20) { B.holdT += dt; if (B.holdT > 1.5) { B.holdT = 0; B.lineX += 160; } }
          else B.holdT = 0;
        }
      }
      aim(target.x, target.y - 24, camX);
      doAbility(target, adx);
      const inReach = cfg.melee ? (adx <= cfg.primaryRange * 0.9) : (adx <= cfg.primaryRange);
      if (L.abilityArmed) setHeld('primary_attack', false);
      else if ((inReach || isBoss) && !(cfg.melee && stam < 28)) setHeld('primary_attack', true);
      else setHeld('primary_attack', false);
      moveAxis(axis);
    };

    const civObjective = (c) => {
      const cx = c.x;
      if ((c.ropeHp || 0) > 0) {
        const stopX = cx - (cfg.melee ? 42 : 34);
        if (Math.abs(hx - stopX) > 5) { walk(stopX, 4); return; }
        moveAxis(0);
        aim(cx, 320 - 26, camX);
        setHeld('primary_attack', true);
        return;
      }
      if ((c.state === 'freed' || c.phase === 'waiting' || c.phase === 'freed') && !c.claimedBy) {
        const side = hx < cx ? cx - 50 : cx + 50;
        if (Math.abs(hx - cx) > 58) { walk(side, 4); return; }
        moveAxis(0);
        if (now - B.lastInteract > 380) { B.lastInteract = now; tap('interact'); B.stats.interacts++; }
        return;
      }
      moveAxis(0);
    };

    const boxObjective = (c) => {
      const cx = c.x;
      if (c.openMethod === 'interact') {
        if (Math.abs(hx - cx) > 34) { walk(cx - 20, 4); return; }
        moveAxis(0);
        setHeld('interact', true);
        return;
      }
      const stopX = cx - (cfg.melee ? 42 : 36);
      if (Math.abs(hx - stopX) > 5) { walk(stopX, 4); return; }
      moveAxis(0);
      aim(cx, 320 - 26, camX);
      setHeld('primary_attack', true);
    };

    const explore = () => {
      setHeld('interact', false);
      if (cfg.heroId === 'healer') doAbility(null, 999);
      // Wait for the teammate before walking on alone.
      const em = mates[0];
      if (em && !em.downed && hx - em.x > 220) { moveAxis(0); return; }
      // The wave triggers sit in front of the next group: do not run deep into
      // the next camp. Work on the objects up to the line only, then creep.
      const lim = B.lineX + 260;
      const objs = [];
      for (const c of (d.civilians || [])) if (c.state !== 'rescued' && c.phase !== 'rewarded' && c.x <= lim) objs.push({ kind: 'civ', x: c.x, rec: c });
      for (const c of (d.containers || [])) if (c.alive && c.x <= lim) objs.push({ kind: 'box', x: c.x, rec: c });
      objs.sort((a, b) => a.x - b.x);
      for (const pk of (d.pickups || [])) {
        let useful = true;
        if (pk.kind === 'potion' && potions >= 3) useful = false;
        if (pk.kind === 'mana' && (L.mana || 0) >= (L.maxMana || 80) - 1) useful = false;
        if (pk.kind === 'future') useful = false;
        if (useful && pk.x <= lim + 60 && Math.abs(pk.x - hx) < 420) { objs.unshift({ kind: 'pickup', x: pk.x, rec: pk }); break; }
      }
      if (!objs.length) {
        if (hx < lim - 20) { B.holdT = 0; walk(Math.min(lim, hx + 250), 6); return; }
        // At the line with nothing to do: wait, then creep forward a little.
        moveAxis(0);
        B.holdT += dt;
        if (B.holdT > 2.5) { B.holdT = 0; B.lineX += 160; }
        return;
      }
      const o = objs[0];
      if (o.kind === 'pickup') { walk(o.x, 6); return; }
      if (o.kind === 'civ') { civObjective(o.rec); return; }
      boxObjective(o.rec);
    };

    if (adds.length || boss) {
      let target = boss;
      if (adds.length) {
        let best = 1e9; target = null;
        for (const e of adds) {
          const ax = Math.abs(e.x - hx);
          let dd = ax;
          if (String(e.enemyId).includes('archer') && ax < 470) dd -= 130;
          if (String(e.enemyId).includes('brute') || String(e.enemyId).includes('commander')) dd += 160;
          if (dd < best) { best = dd; target = e; }
        }
      }
      if (!target) { moveAxis(0); return; }
      setHeld('interact', false);
      fight(target, target === boss);
    } else {
      explore();
    }
  };
  B.timer = setInterval(B.tick, 20);
  return 'coop bot installed';
}
