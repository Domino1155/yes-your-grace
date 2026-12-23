() => {
  if (window.__m1bot && window.__m1bot.timer) clearInterval(window.__m1bot.timer);
  const B = window.__m1bot = {
    timer: 0, startedAt: 0, finished: false, endReason: '', capSec: 2700,
    held: {}, lastKey: 0, lastInteract: 0, lastPotion: 0, lastMsg: '', lastAim: '',
    events: [], lastSection: '', wasOverlay: '', wSp: 0, wCl: 0, rescued: 0, boxes: 0, bossPhase: '',
    stats: { potions: 0, deaths: 0, blocks: 0, jumps: 0, casts: 0, interacts: 0 },
    lastDowned: false, blockUntil: 0, stillX: 0, stillT: 0, backUntil: 0, backDir: 0, jumpCd: 0,
    cfg: null,
    elapsed() { return this.startedAt ? (Date.now() - this.startedAt) / 1000 : 0; },
    log(m) { if (m === this.lastMsg) return; this.lastMsg = m; this.events.push({ t: +this.elapsed().toFixed(1), m }); if (this.events.length > 600) this.events.shift(); },
  };
  const q = (o) => { (window.__realmbreakersTestQueue = window.__realmbreakersTestQueue || []).push(o); };
  const setHeld = (a, want) => { want = !!want; if (!!B.held[a] !== want) { B.held[a] = want; q({ op: 'action', action: a, pressed: want }); } };
  const tap = (a) => { q({ op: 'action', action: a, pressed: true }); q({ op: 'action', action: a, pressed: false }); };
  const releaseAll = () => { for (const a of Object.keys(B.held)) setHeld(a, false); };
  const keyTap = (kc) => { q({ op: 'key', keycode: kc, pressed: true }); q({ op: 'key', keycode: kc, pressed: false }); };
  const aim = (wx, wy, cam) => {
    const z = cam.zoom || 1;
    const x = Math.max(2, Math.min(638, (wx - cam.x) * z + 320));
    const y = Math.max(2, Math.min(358, (wy - cam.y) * z + 180));
    const k = Math.round(x * 2) + ',' + Math.round(y * 2);
    if (k !== B.lastAim) { B.lastAim = k; q({ op: 'motion', x, y }); }
  };

  B.tick = () => {
    if (B.finished) return;
    const S = window.__realmbreakers;
    if (!S || !S.screen) return;
    const d = S.data || {};
    const now = Date.now();
    if (S.screen === 'cutscene') {
      if (d.state === 'playing' && d.position > 0.4 && now - B.lastKey > 500) { B.lastKey = now; keyTap(80); }
      return;
    }
    if (S.screen !== 'mission') return;
    if (!B.startedAt) { B.startedAt = now; B.log('mission started'); }
    if (!B.cfg) {
      const sl = d.slots || {};
      B.cfg = {
        melee: !!(sl.primary && sl.primary.kind === 'melee_arc'),
        primaryRange: (sl.primary && sl.primary.range) || 100,
        abilityId: (sl.ability1 && sl.ability1.id) || '',
        abilityCost: (sl.ability1 && sl.ability1.manaCost) || 0,
        heroId: d.heroId || '',
      };
      B.log('bot hero=' + B.cfg.heroId + ' melee=' + B.cfg.melee + ' range=' + B.cfg.primaryRange);
    }
    if (B.elapsed() > B.capSec) { B.finished = true; B.endReason = 'time cap ' + B.capSec; releaseAll(); B.log('TIME CAP'); return; }
    if (d.overlay && d.overlay !== 'none') {
      releaseAll();
      if (d.overlay !== B.wasOverlay) { B.wasOverlay = d.overlay; B.log('overlay: ' + d.overlay); }
      if (d.overlay === 'success' || d.overlay === 'failed') { B.finished = true; B.endReason = d.overlay; }
      return;
    }
    if (d.briefing) return;
    if (d.story && d.story.active) {
      releaseAll();
      if (d.story.secondsLeft <= 4.5 && now - B.lastKey > 350) { B.lastKey = now; keyTap(80); }
      return;
    }
    const bc = d.bossCutscene || {};
    if (bc.active) {
      releaseAll();
      if (bc.time > 0.5 && now - B.lastKey > 500) { B.lastKey = now; keyTap(80); B.log('skip boss video ' + (bc.cutsceneId || '')); }
      return;
    }
    const cine = d.boss && d.boss.cinematic;
    if (cine && cine.active) {
      releaseAll();
      if (!cine.cutsceneActive && now - B.lastKey > 500) { B.lastKey = now; keyTap(80); B.log('skip boss cinematic'); }
      return;
    }
    if (d.paused) { releaseAll(); return; }
    const hero = d.hero;
    if (!hero) return;
    if (d.currentSection && d.currentSection !== B.lastSection) { B.lastSection = d.currentSection; B.log('section ' + d.currentSection); }
    // progress tracking
    const wSp = (d.waves || []).filter(w => w.spawned).length;
    const wCl = (d.waves || []).filter(w => w.cleared).length;
    if (wSp !== B.wSp) { B.wSp = wSp; B.log('wave spawned (' + wSp + ')'); }
    if (wCl !== B.wCl) { B.wCl = wCl; B.log('wave cleared (' + wCl + ')'); }
    const rcount = (d.rescue && d.rescue.rescued) || 0;
    if (rcount !== B.rescued) { B.rescued = rcount; B.log('civilians rescued ' + rcount); }
    const bcount = (d.containers || []).filter(c => c.opened).length;
    if (bcount !== B.boxes) { B.boxes = bcount; B.log('containers opened ' + bcount); }
    const bp = (d.boss && d.boss.phase) || '';
    if (bp && bp !== B.bossPhase) { B.bossPhase = bp; B.log('boss phase ' + bp + ' hp ' + (d.boss.hpRatio != null ? Math.round(d.boss.hpRatio * 100) : '?') + '%'); }

    if (hero.downed) {
      releaseAll();
      if (!B.lastDowned) { B.lastDowned = true; B.stats.deaths++; B.log('DOWNED x=' + Math.round(hero.position.x)); }
      return;
    }
    if (B.lastDowned) { B.lastDowned = false; B.log('revived'); }
    const cam = d.camera || { x: 320, y: 180 };
    const hx = hero.position.x;
    const cfg = B.cfg;
    const maxHp = hero.maxHp || 1;
    const hpFrac = hero.hp / maxHp;
    const stam = (hero.stats && hero.stats.stamina != null) ? hero.stats.stamina : 100;
    const cds = hero.cooldowns || {};

    // potion
    if (hpFrac < 0.45 && hero.potions > 0 && now - B.lastPotion > 900) {
      B.lastPotion = now; tap('use_potion'); B.stats.potions++; B.log('potion hp ' + Math.round(hero.hp) + ' potions left ' + (hero.potions - 1));
    }

    const all = (d.enemies || []).filter(e => e.alive && e.hp > 0 && e.x != null);
    const boss = all.find(e => e.enemyId === 'rusk') || null;
    const bossFight = !!(boss && (bp === 'fight' || bp === 'phase_2'));
    const adds = all.filter(e => e !== boss);

    // defensive block: block a telegraphed melee/aoe hit that is about to land close by
    let threat = false;
    let rangedThreat = false;
    for (const e of all) {
      if (!e.pendingAttack) continue;
      const dx = Math.abs(e.x - hx);
      const pa = String(e.pendingAttack);
      const ranged = pa.indexOf('shot') >= 0 || pa.indexOf('knife') >= 0 || pa.indexOf('flask') >= 0;
      if (!ranged) {
        if (e.telegraph >= 0.2 && dx < 165) { threat = true; break; }
      } else if (e.telegraph >= 0.75 && dx < 330) {
        // A raised block also stops arrows: hold it through the flight time.
        threat = true; rangedThreat = true;
      }
    }
    if (threat && stam >= 15) B.blockUntil = now + (rangedThreat ? 850 : 260);
    if (now < B.blockUntil) {
      if (!B.held.block) { B.stats.blocks++; B.log('block'); }
      setHeld('block', true); setHeld('move_left', false); setHeld('move_right', false); setHeld('primary_attack', false);
      return;
    }
    setHeld('block', false);

    const moveAxis = (axis) => {
      if (now < B.backUntil) axis = -B.backDir;
      if (!axis) { setHeld('move_left', false); setHeld('move_right', false); B.stillT = 0; B.stillX = hx; return; }
      setHeld('move_right', axis > 0); setHeld('move_left', axis < 0);
      if (Math.abs(hx - B.stillX) < 0.6) B.stillT += 0.02; else { B.stillT = 0; B.stillX = hx; }
      if (B.stillT > 0.35 && now - B.jumpCd > 320 && hero.onGround) { B.jumpCd = now; tap('jump'); B.stats.jumps++; }
      // Long back-off: short nudges only bounce against the side of stairs/decks.
      if (B.stillT > 1.8) { B.stillT = 0; B.backUntil = now + 1150; B.backDir = axis; B.jumpCd = 0; }
    };
    const walk = (tx, stop) => {
      const dx = tx - hx;
      if (Math.abs(dx) <= stop) { moveAxis(0); return true; }
      moveAxis(dx > 0 ? 1 : -1);
      return false;
    };

    const doAbility = (tgt, adx) => {
      if (!cfg.abilityId) return;
      const armed = !!hero.abilityArmed;
      let want = false;
      if (tgt) {
        const ready = !(cds[cfg.abilityId] > 0) && hero.mana >= cfg.abilityCost;
        if (ready) {
          switch (cfg.heroId) {
            case 'archer': want = adx >= 100 && adx <= 380; break;
            case 'healer': want = hpFrac < 0.70 && adx <= 120; break;
            case 'templar': want = hpFrac < 0.85 && adx >= 30 && adx <= 300; break;
            case 'berserker': want = adx <= 120; break;
            case 'mage': want = adx >= 100 && adx <= 300; break;
            default: want = adx <= 300;
          }
        }
      }
      if (armed && !want) { tap('use_ability'); return; }
      if (armed && want) { aim(tgt.x, tgt.y - 24, cam); tap('primary_attack'); B.stats.casts++; B.log('cast ' + cfg.abilityId); return; }
      if (want && !armed) { tap('use_ability'); }
    };

    const fight = (target, isBoss) => {
      const dx = target.x - hx;
      const adx = Math.abs(dx);
      const dir = dx >= 0 ? 1 : -1;
      let wmin = 150, wmax = 250;
      if (cfg.melee) { wmin = 12; wmax = 40; }
      else if (cfg.heroId === 'healer') { wmin = 110; wmax = 200; }
      else if (cfg.heroId === 'mage') { wmin = 160; wmax = 320; }
      if (isBoss) {
        if (cfg.heroId === 'berserker') { wmin = 12; wmax = 70; }
        else if (cfg.heroId === 'templar') { wmin = 30; wmax = 70; }
        else if (cfg.heroId === 'healer') { wmin = 110; wmax = 260; }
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
        // Melee and low stamina: step back out of reach to get the block back.
        if (cfg.melee && stam < 28) axis = -dir;
      }
      aim(target.x, target.y - 24, cam);
      doAbility(target, adx);
      const inReach = cfg.melee ? (adx <= cfg.primaryRange * 0.9) : (adx <= cfg.primaryRange);
      if (hero.abilityArmed) setHeld('primary_attack', false);
      else if ((inReach || isBoss) && !(cfg.melee && stam < 28)) setHeld('primary_attack', true);
      else setHeld('primary_attack', false);
      moveAxis(axis);
    };

    const civObjective = (c) => {
      const cx = c.x;
      const ropeDead = !c.ropeAlive || c.ropeHp <= 0;
      if (!ropeDead) {
        const stopX = cx - (cfg.melee ? 42 : 34);
        if (Math.abs(hx - stopX) > 5) { walk(stopX, 4); return; }
        moveAxis(0);
        aim(cx, 320 - 26, cam);
        setHeld('primary_attack', true);
        return;
      }
      if (c.anim === 'freed_idle' || c.phase === 'waiting') {
        const side = hx < cx ? cx - 50 : cx + 50;
        if (Math.abs(hx - cx) > 62) { walk(side, 4); return; }
        moveAxis(0);
        if (now - B.lastInteract > 350) { B.lastInteract = now; tap('interact'); B.stats.interacts++; }
        return;
      }
      moveAxis(0);
    };

    const boxObjective = (c) => {
      const cx = c.x;
      if (c.opening > 0) { moveAxis(0); return; }
      if (c.openMethod === 'interact') {
        if (Math.abs(hx - cx) > 8) { walk(cx - 2, 3); return; }
        moveAxis(0);
        if (now - B.lastInteract > 350) { B.lastInteract = now; tap('interact'); B.stats.interacts++; }
        return;
      }
      const stopX = cx - (cfg.melee ? 42 : 36);
      if (Math.abs(hx - stopX) > 5) { walk(stopX, 4); return; }
      moveAxis(0);
      aim(cx, 320 - 26, cam);
      setHeld('primary_attack', true);
    };

    const explore = () => {
      const objs = [];
      for (const c of (d.civilians || [])) if (c.state !== 'rescued') objs.push({ kind: 'civ', x: c.x, rec: c });
      for (const c of (d.containers || [])) if (!c.opened) objs.push({ kind: 'box', x: c.x, rec: c });
      objs.sort((a, b) => a.x - b.x);
      for (const pk of (d.pickups || [])) {
        let useful = true;
        if (pk.kind === 'potion' && hero.potions >= ((d.inventory && d.inventory.maxPotions) || 3)) useful = false;
        if (pk.kind === 'mana' && hero.mana >= (hero.maxMana || 80) - 1) useful = false;
        if (pk.kind === 'future') useful = false;
        if (useful && Math.abs(pk.x - hx) < 420) { objs.unshift({ kind: 'pickup', x: pk.x, rec: pk }); break; }
      }
      if (!objs.length) { walk(hx + 300, 0); return; }
      const o = objs[0];
      if (o.kind === 'pickup') { walk(o.x, 6); return; }
      if (o.kind === 'civ') { civObjective(o.rec); return; }
      boxObjective(o.rec);
    };

    if (adds.length || bossFight) {
      let target = boss;
      if (adds.length) {
        let best = 1e9; target = null;
        for (const e of adds) { const dd = Math.abs(e.x - hx); if (dd < best) { best = dd; target = e; } }
      }
      if (!target) { moveAxis(0); return; }
      fight(target, target === boss && bossFight);
    } else {
      explore();
    }
  };
  B.timer = setInterval(B.tick, 20);
  return 'bot installed';
}
