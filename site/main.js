"use strict";
(() => {
  const { Engine, Bodies, Body, Composite, Constraint, Events, Vector } = Matter;
  const $ = (query, root = document) => root.querySelector(query);
  const calm = matchMedia("(prefers-reduced-motion: reduce)");
  const canPoint = matchMedia("(hover: hover)");
  const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
  const STEP = 1 / 120;

  /** A value that chases its target the way something on a spring would. */
  class Spring {
    constructor(value, stiffness = 200, damping = 20) {
      Object.assign(this, { value, target: value, velocity: 0, stiffness, damping });
    }
    step() {
      this.velocity += ((this.target - this.value) * this.stiffness - this.velocity * this.damping) * STEP;
      this.value += this.velocity * STEP;
    }
    settle() { this.value = this.target; this.velocity = 0; }
  }

  const ICONS = {
    mail: '<rect x="4" y="6" width="16" height="12" rx="3"/><path d="m5 8 7 5.500L19 8"/>',
    chat: '<path d="M5 6h14a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1h-7l-4 3.500V16H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z"/>',
    web: '<circle cx="12" cy="12" r="8"/><path d="M4 12h16M12 4c5 5 5 11 0 16-5-5-5-11 0-16z"/>',
    terminal: '<path d="m6 8 4 4-4 4m6 0h6"/>',
    calendar: '<rect x="4.500" y="6" width="15" height="13" rx="3"/><path d="M5 10.500h14M9 4v3m6-3v3"/>',
    music: '<circle cx="8" cy="17" r="2.500"/><circle cx="17" cy="15.500" r="2.500"/><path d="M10.500 17V7l9-2v10.500"/>',
    notes: '<path d="M7 4h7l4 4v11a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM9 12h6m-6 4h4"/>',
    folder: '<path d="M4 7a1 1 0 0 1 1-1h4.500l2 2.500H19a1 1 0 0 1 1 1V17a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1z"/>',
    camera: '<path d="M5 8h3l1.500-2h5L16 8h3a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="12.700" r="3"/>',
    down: '<path d="M12 4v11m-4.500-4.500L12 15l4.500-4.500M5 20h14"/>',
    code: '<path d="m8 8-4 4 4 4m8-8 4 4-4 4m-2-10-4 12"/>',
    book: '<path d="M12 7c-2-1.500-5-2-8-1.500V18c3-.500 6 0 8 1.500 2-1.500 5-2 8-1.500V5.500C17 5 14 5.500 12 7zm0 0v12"/>',
    sliders: '<path d="M4 8h9m5 0h2M4 16h2m5 0h9"/><circle cx="15.500" cy="8" r="2.500"/><circle cx="8.500" cy="16" r="2.500"/>',
    moon: '<path d="M19 14.500A7.500 7.500 0 0 1 9.500 5 7.500 7.500 0 1 0 19 14.500z"/>',
    sound: '<path d="M5 10v4h3l4 3.500v-11L8 10zm10-.500a4 4 0 0 1 0 5m2.500-7.500a8 8 0 0 1 0 10"/>',
    gravity: '<circle cx="12" cy="12" r="4.500"/><path d="M8 14.500c-3 1.800-4.800 3.300-4.300 4 .8 1.200 6-1 11.500-4.900S24.500 5.700 23.700 4.500c-.500-.700-2.700-.2-5.700 1.200" transform="translate(-1.700 .5)"/>',
    throw: '<path d="M4 17C6 9 12 6 19 8m-4-3.500L19 8l-3.500 4"/>',
  };
  const svg = (name) => `<svg viewBox="0 0 24 24" aria-hidden="true">${ICONS[name]}</svg>`;

  /* ---------- Sound: a soft tick, off until asked for ---------- */

  const sound = {
    on: false, context: null, last: 0,
    tick(force) {
      const now = performance.now();
      if (!this.on || now - this.last < 35) return;
      this.last = now;
      this.context ??= new AudioContext();
      const { context } = this, start = context.currentTime;
      const tone = context.createOscillator(), volume = context.createGain();
      tone.frequency.setValueAtTime(520 + Math.random() * 260, start);
      tone.frequency.exponentialRampToValueAtTime(170, start + 0.05);
      volume.gain.setValueAtTime(clamp(force * 0.012, 0.01, 0.12), start);
      volume.gain.exponentialRampToValueAtTime(0.0001, start + 0.07);
      tone.connect(volume).connect(context.destination);
      tone.start(start);
      tone.stop(start + 0.08);
    },
  };

  /* ---------- The bar ---------- */

  const bar = {
    element: $(".bar"), glass: $(".glass"), list: $(".bar ul"),
    sizes: { tiny: 30, small: 42, medium: 54, large: 68 },
    size: "small", edge: innerWidth <= 800 ? "bottom" : "right", along: 0.5, max: 8,
    x: new Spring(0, 150, 15), y: new Spring(0, 150, 15), width: new Spring(60, 210, 22), height: new Spring(240, 210, 22),
    tilt: new Spring(0, 130, 11), squash: new Spring(0, 320, 13), items: [], drag: null, flying: false,
    /** 0 in sight, 1 past the edge. */
    sink: new Spring(0, 190, 26), hides: true, pointer: null, staysUntil: 0,

    screen: () => ({ width: document.documentElement.clientWidth, height: innerHeight }),

    addItem(li, from) {
      const item = { li, x: new Spring(from?.x ?? 0, 260, 19), y: new Spring(from?.y ?? 0, 260, 19), scale: new Spring(from ? 1.25 : 1, 300, 16) };
      li.addEventListener("pointerenter", () => { item.scale.target = 1.14; });
      li.addEventListener("pointerleave", () => { item.scale.target = 1; });
      this.items.push(item);
      this.layout();
    },

    get icon() {
      const { width, height } = this.screen(), n = this.items.length;
      const room = (this.edge === "left" || this.edge === "right" ? height : width) - 24;
      return Math.min(this.sizes[this.size], room / (n + (n - 1) * 0.24 + 0.64));
    },

    /** Works out where everything belongs. The springs do the travelling. */
    layout() {
      const { width, height } = this.screen(), n = this.items.length;
      const upright = this.edge === "left" || this.edge === "right";
      const size = this.icon, gap = size * 0.24, pad = size * 0.32, margin = 8;
      const length = n * size + (n - 1) * gap + 2 * pad, thick = size + 2 * pad;
      this.width.target = upright ? thick : length;
      this.height.target = upright ? length : thick;
      this.element.style.setProperty("--round", `${thick * 0.38}px`);
      this.items.forEach((item, index) => {
        item.li.style.width = item.li.style.height = `${size}px`;
        const place = (index - (n - 1) / 2) * (size + gap);
        item.home = upright ? { x: 0, y: place } : { x: place, y: 0 };
      });
      if (this.drag) return;
      const reach = (space) => clamp(this.along * space, length / 2 + margin, Math.max(space - length / 2 - margin, length / 2 + margin));
      this.x.target = { left: margin + thick / 2, right: width - margin - thick / 2 }[this.edge] ?? reach(width);
      this.y.target = { top: margin + thick / 2, bottom: height - margin - thick / 2 }[this.edge] ?? reach(height);
      if (calm.matches) this.settle();
    },

    stay(seconds) { this.staysUntil = Math.max(this.staysUntil, performance.now() + seconds * 1000); },

    /** Once a frame: whether anything needs the bar in sight. Touch screens can't point, so there it stays. */
    watch() {
      const wanted = !this.hides || !canPoint.matches || this.press || this.drag || this.flying
        || this.isPointedAt() || this.element.querySelector(":focus-visible");
      if (wanted) this.stay(0.35);
      const away = performance.now() > this.staysUntil;
      if (away === Boolean(this.sink.target)) return;
      this.sink.target = Number(away);
      if (calm.matches) this.sink.settle();
      const hint = $(".hint");
      hint.classList.toggle("sunk", away);
      hint.textContent = away ? "Point at this edge" : "Go on, throw me";
    },

    /** Out of sight, only its edge counts. In sight, all of it does. */
    isPointedAt() {
      if (!this.pointer) return false;
      const { width, height } = this.screen(), { x, y } = this.pointer;
      const upright = this.edge === "left" || this.edge === "right";
      const depth = { left: x, right: width - x, top: y, bottom: height - y }[this.edge];
      const along = upright ? Math.abs(y - this.y.value) : Math.abs(x - this.x.value);
      const half = (upright ? this.height : this.width).value / 2, thick = (upright ? this.width : this.height).value;
      return along < half + 10 && depth < (this.sink.target ? 14 : thick + 22);
    },

    settle() {
      for (const spring of [this.x, this.y, this.width, this.height, this.tilt, this.squash]) spring.settle();
      for (const item of this.items) { item.x.value = item.home.x; item.y.value = item.home.y; }
      this.flying = false;
    },

    moveTo(edge, along = this.along) {
      if (edge !== this.edge) $(".hint").classList.add("gone"); // It only fits where the bar began.
      this.edge = edge;
      this.along = along;
      this.stay(1.5);
      this.flying = true;
      Object.assign(this.x, { stiffness: 150, damping: 15 });
      Object.assign(this.y, { stiffness: 150, damping: 15 });
      const radio = $(`input[name=edge][value=${edge}]`);
      if (radio) radio.checked = true;
      this.layout();
    },

    /** Lands on the edge it was heading for, not just the nearest one. */
    release() {
      const { width, height } = this.screen();
      const x = this.x.value + this.x.velocity * 0.22, y = this.y.value + this.y.velocity * 0.22;
      const [edge] = [["left", x], ["right", width - x], ["top", y], ["bottom", height - y]].sort((a, b) => a[1] - b[1])[0];
      this.moveTo(edge, edge === "left" || edge === "right" ? y / height : x / width);
    },

    /** Throws the bar somewhere new. */
    toss() {
      const other = { left: "top", top: "right", right: "bottom", bottom: "left" }[this.edge];
      this.moveTo(other, 0.3 + Math.random() * 0.4);
      if (calm.matches) return;
      this.x.velocity += (Math.random() - 0.5) * 3000;
      this.y.velocity += (Math.random() - 0.5) * 3000;
    },

    step() {
      this.sink.step();
      if (this.width.value !== this.width.target) { this.width.step(); this.height.step(); }
      this.x.step();
      this.y.step();
      const { width, height } = this.screen();
      for (const [spring, half, space, axis] of [[this.x, this.width.value / 2, width, 1], [this.y, this.height.value / 2, height, -1]]) {
        const held = clamp(spring.value, half, Math.max(space - half, half));
        if (held !== spring.value && !this.drag) {
          const force = Math.abs(spring.velocity);
          if (force > 260) { this.squash.velocity -= axis * clamp(force * 0.0045, 0, 9); sound.tick(force / 90); }
          spring.value = held;
          spring.velocity *= -0.38;
        }
      }
      this.tilt.target = clamp(this.x.velocity * 0.007, -14, 14) * (this.drag ? 1 : 0.6);
      this.tilt.step();
      this.squash.step();
      this.items.forEach((item, index) => {
        // Each tile lags a little more than the last, so the row whips round behind the bar.
        const lag = 0.006 + index * 0.0022, most = this.icon * 0.3;
        item.x.target = item.home.x - clamp(this.x.velocity * lag, -most, most);
        item.y.target = item.home.y - clamp(this.y.velocity * lag, -most, most);
        item.x.step();
        item.y.step();
        item.scale.step();
      });
      if (this.flying && Math.hypot(this.x.velocity, this.y.velocity) < 30 && Math.hypot(this.x.target - this.x.value, this.y.target - this.y.value) < 2) this.flying = false;
    },

    draw() {
      const w = this.width.value, h = this.height.value, squash = clamp(this.squash.value, -0.2, 0.2);
      const { style } = this.element;
      const way = this.sink.value * ((this.edge === "left" || this.edge === "right" ? w : h) + 48);
      const out = { left: [-way, 0], right: [way, 0], top: [0, -way], bottom: [0, way] }[this.edge];
      style.width = `${w}px`;
      style.height = `${h}px`;
      style.transform = `translate3d(${this.x.value - w / 2 + out[0]}px, ${this.y.value - h / 2 + out[1]}px, 0) rotate(${this.tilt.value}deg) scale(${1 + squash}, ${1 - squash})`;
      for (const { li, x, y, scale } of this.items) {
        li.style.transform = `translate(-50%, -50%) translate(${x.value}px, ${y.value}px) scale(${scale.value})`;
      }
    },

    contains(x, y, slack = 14) {
      return this.sink.target === 0 && Math.abs(x - this.x.value) < this.width.value / 2 + slack && Math.abs(y - this.y.value) < this.height.value / 2 + slack;
    },

    listen() {
      const { element } = this;
      element.addEventListener("dragstart", (event) => event.preventDefault());
      element.addEventListener("pointerdown", (event) => {
        if (event.button !== 0) return;
        this.press = { id: event.pointerId, x: event.clientX, y: event.clientY };
        this.wasDragged = false;
      });
      document.documentElement.addEventListener("pointerleave", () => { this.pointer = null; });
      addEventListener("pointermove", (event) => {
        this.pointer = { x: event.clientX, y: event.clientY };
        if (event.pointerId !== this.press?.id) return;
        if (!this.drag) {
          if (Math.hypot(event.clientX - this.press.x, event.clientY - this.press.y) < 5) return;
          this.drag = { x: this.x.value - this.press.x, y: this.y.value - this.press.y };
          this.wasDragged = true;
          this.flying = false;
          element.setPointerCapture(event.pointerId);
          element.classList.add("held");
          $(".hint").classList.add("gone");
          Object.assign(this.x, { stiffness: 900, damping: 46 });
          Object.assign(this.y, { stiffness: 900, damping: 46 });
        }
        this.x.target = event.clientX + this.drag.x;
        this.y.target = event.clientY + this.drag.y;
      });
      const end = (event) => {
        if (event.pointerId !== this.press?.id) return;
        this.press = null;
        if (!this.drag) return;
        this.drag = null;
        element.classList.remove("held");
        this.release();
      };
      addEventListener("pointerup", end);
      addEventListener("pointercancel", end);
      // Letting go after a drag is not a click on the tile underneath.
      element.addEventListener("click", (event) => {
        if (!this.wasDragged) return;
        event.preventDefault();
        event.stopPropagation();
        this.wasDragged = false;
      }, true);
    },
  };

  /* ---------- The pile of tiles in the hero ---------- */

  const pile = {
    element: $(".pile"), hero: $(".hero"), tiles: [], solid: [], visible: true, held: null, gravity: true,
    engine: Engine.create({ enableSleeping: true, positionIterations: 8 }),
    names: ["mail", "chat", "web", "terminal", "calendar", "music", "notes", "folder", "camera"],

    start() {
      this.pusher = Bodies.rectangle(-500, -500, 100, 100, { isStatic: true, collisionFilter: { mask: 0 }, restitution: 0.4 });
      Composite.add(this.engine.world, this.pusher);
      this.build();
      this.fill();
      Events.on(this.engine, "collisionStart", ({ pairs }) => {
        for (const { bodyA, bodyB } of pairs) {
          const force = Vector.magnitude(Vector.sub(bodyA.velocity, bodyB.velocity));
          if (force > 3) sound.tick(force);
        }
      });
      new IntersectionObserver(([entry]) => { this.visible = entry.isIntersecting; }).observe(this.hero);
      if (calm.matches) for (let i = 0; i < 700; i++) Engine.update(this.engine, 1000 / 60);
    },

    /** The floor, the walls and the headline's words, which tiles can land on. */
    build() {
      const { world } = this.engine;
      Composite.remove(world, this.solid);
      const box = this.hero.getBoundingClientRect(), { width, height } = box;
      const fixed = (x, y, w, h, extra) => Bodies.rectangle(x, y, w, h, { isStatic: true, friction: 0.5, ...extra });
      this.solid = [
        fixed(width / 2, height + 90, width + 800, 200),
        fixed(-100, height / 2 - 1000, 200, height + 4000),
        fixed(width + 100, height / 2 - 1000, 200, height + 4000),
      ];
      if (!this.gravity) this.solid.push(fixed(width / 2, -100, width + 800, 200));
      for (const word of this.hero.querySelectorAll(".word")) {
        const r = word.getBoundingClientRect(), top = r.height * 0.2, h = r.height * 0.6;
        this.solid.push(fixed(r.left - box.left + r.width / 2, r.top - box.top + top + h / 2, r.width, h, { chamfer: { radius: h * 0.25 } }));
      }
      Composite.add(world, this.solid);
      for (const { body } of this.tiles) {
        if (body.position.x > width || body.position.y > height) Body.setPosition(body, { x: clamp(body.position.x, 60, width - 60), y: height * 0.5 });
        if (body.isSleeping) Matter.Sleeping.set(body, false);
      }
    },

    fill() {
      const { width } = this.hero.getBoundingClientRect(), small = width <= 800, count = small ? 9 : 16;
      for (let i = this.tiles.length; i < count; i++) {
        const size = (small ? 46 : 62) + ((i * 7) % 4) * (small ? 5 : 11);
        this.add(this.names[i % this.names.length], width * (0.12 + 0.76 * ((i * 0.618) % 1)), -90 - i * 85, size);
      }
    },

    add(name, x, y, size, velocity) {
      const element = document.createElement("div");
      element.className = "body";
      element.style.width = element.style.height = `${size}px`;
      element.innerHTML = `<div class="tile">${svg(name)}</div>`;
      const body = Bodies.rectangle(x, y, size, size, {
        chamfer: { radius: size * 0.27 }, restitution: 0.42, friction: 0.35, frictionAir: 0.008, density: 0.0012, angle: (Math.random() - 0.5) * 1.6,
      });
      if (velocity) Body.setVelocity(body, velocity);
      const tile = { name, element, body, size };
      this.tiles.push(tile);
      this.element.append(element);
      Composite.add(this.engine.world, body);
      element.addEventListener("pointerdown", (event) => this.grab(tile, event));
      return tile;
    },

    remove(tile) {
      Composite.remove(this.engine.world, tile.body);
      tile.element.remove();
      this.tiles.splice(this.tiles.indexOf(tile), 1);
    },

    point(event) {
      const box = this.hero.getBoundingClientRect();
      return { x: event.clientX - box.left, y: event.clientY - box.top };
    },

    grab(tile, event) {
      if (event.button !== 0 || this.held) return;
      const { body, element } = tile, pointA = this.point(event);
      Matter.Sleeping.set(body, false);
      const constraint = Constraint.create({
        pointA, bodyB: body, pointB: Vector.sub(pointA, body.position), length: 0, stiffness: 0.16, damping: 0.12,
      });
      Composite.add(this.engine.world, constraint);
      this.held = tile;
      element.setPointerCapture(event.pointerId);
      element.classList.add("held");
      const move = (next) => {
        Matter.Sleeping.set(body, false);
        constraint.pointA = this.point(next);
        bar.element.classList.toggle("over", bar.contains(next.clientX, next.clientY));
      };
      const end = (last) => {
        element.removeEventListener("pointermove", move);
        element.removeEventListener("pointerup", end);
        element.removeEventListener("pointercancel", end);
        element.classList.remove("held");
        bar.element.classList.remove("over");
        Composite.remove(this.engine.world, constraint);
        this.held = null;
        const speed = Vector.magnitude(body.velocity);
        if (speed > 38) Body.setVelocity(body, Vector.mult(body.velocity, 38 / speed));
        if (last.type === "pointerup" && bar.contains(last.clientX, last.clientY)) this.store(tile, last);
      };
      element.addEventListener("pointermove", move);
      element.addEventListener("pointerup", end);
      element.addEventListener("pointercancel", end);
    },

    /** Dropped on the bar: it moves in, and clicking it there lets it go again. */
    store(tile, event) {
      if (bar.items.length >= bar.max) return;
      this.remove(tile);
      const li = document.createElement("li"), button = document.createElement("button");
      button.type = "button";
      button.className = "tile";
      button.title = "Take it off the bar";
      button.innerHTML = `${svg(tile.name)}<span>Take ${tile.name} off the bar</span>`;
      li.append(button);
      bar.list.append(li);
      bar.addItem(li, { x: event.clientX - bar.x.value, y: event.clientY - bar.y.value });
      bar.squash.velocity += 1.6;
      sound.tick(8);
      button.addEventListener("click", () => {
        const box = this.hero.getBoundingClientRect(), item = bar.items.find((each) => each.li === li);
        const x = bar.x.value + item.x.value - box.left, y = bar.y.value + item.y.value - box.top;
        const inward = { left: [9, -5], right: [-9, -5], top: [0, 6], bottom: [0, -15] }[bar.edge];
        bar.items.splice(bar.items.indexOf(item), 1);
        li.remove();
        bar.layout();
        this.add(tile.name, x + inward[0] * 9, Math.min(y + inward[1] * 6, box.height - tile.size), tile.size, { x: inward[0], y: inward[1] });
      });
    },

    setGravity(on) {
      this.gravity = on;
      this.engine.gravity.y = on ? 1 : 0;
      this.build();
      for (const { body } of this.tiles) {
        Matter.Sleeping.set(body, false);
        body.frictionAir = on ? 0.008 : 0.002;
        if (!on) {
          Body.setVelocity(body, { x: (Math.random() - 0.5) * 5, y: -1 - Math.random() * 4 });
          Body.setAngularVelocity(body, (Math.random() - 0.5) * 0.06);
        }
      }
      if (this.hero.getBoundingClientRect().bottom < 200) $("#top").scrollIntoView();
    },

    rain() {
      for (const tile of [...this.tiles]) this.remove(tile);
      this.fill();
      $("#top").scrollIntoView();
    },

    /** While it moves, the bar is solid and shoves tiles about. At rest they fall past it. */
    step() {
      const box = this.hero.getBoundingClientRect(), moving = Boolean(bar.drag) || bar.flying;
      const next = { x: bar.x.value - box.left, y: bar.y.value - box.top };
      const { width: w, height: h } = this.pusherSize ?? { width: 100, height: 100 };
      if (Math.abs(w - bar.width.value) > 1 || Math.abs(h - bar.height.value) > 1) {
        Body.setAngle(this.pusher, 0);
        Body.scale(this.pusher, bar.width.value / w, bar.height.value / h);
        this.pusherSize = { width: bar.width.value, height: bar.height.value };
      }
      const before = this.pusher.position;
      Body.setPosition(this.pusher, next);
      Body.setVelocity(this.pusher, { x: clamp(next.x - before.x, -30, 30), y: clamp(next.y - before.y, -30, 30) });
      this.pusher.collisionFilter.mask = moving && !this.held ? 0xffffffff : 0;
      if (moving) for (const { body } of this.tiles) if (body.isSleeping) Matter.Sleeping.set(body, false);
      Engine.update(this.engine, 1000 / 60);
    },

    draw() {
      for (const { element, body, size } of this.tiles) {
        element.style.transform = `translate3d(${body.position.x - size / 2}px, ${body.position.y - size / 2}px, 0) rotate(${body.angle}rad)`;
      }
    },
  };

  /* ---------- The popup ---------- */

  const theme = {
    get dark() { return document.documentElement.dataset.theme === "dark"; },
    set dark(on) { document.documentElement.dataset.theme = on ? "dark" : "light"; },
  };
  // Follows the device, live. The page's own switch lasts until the device next changes.
  const deviceDark = matchMedia("(prefers-color-scheme: dark)");
  theme.dark = deviceDark.matches;
  deviceDark.addEventListener("change", () => {
    theme.dark = deviceDark.matches;
    for (const palette of palettes) palette.draw();
  });

  const repo = "https://github.com/sharat/floating-dock";
  const go = (place) => () => { place.startsWith("#") ? $(place).scrollIntoView() : location.assign(place); };
  const ENTRIES = [
    { name: "Install", kind: "Section", icon: "down", also: "download get dmg", run: go("#install") },
    { name: "Gravity", icon: "gravity", also: "physics float space", get: () => pile.gravity, set: (on) => pile.setGravity(on) },
    { name: "Dark Mode", icon: "moon", also: "light night theme appearance", get: () => theme.dark, set: (on) => { theme.dark = on; } },
    { name: "Sound", icon: "sound", also: "mute volume noise", get: () => sound.on, set: (on) => { sound.on = on; sound.tick(8); } },
    { name: "Throw the bar", kind: "Action", icon: "throw", also: "toss move edge", run: () => bar.toss() },
    { name: "Drop the tiles again", kind: "Action", icon: "folder", also: "reset rain pile", run: () => pile.rain() },
    { name: "Make it yours", kind: "Section", icon: "sliders", also: "settings size edge", run: go("#yours") },
    { name: "Source code", kind: "GitHub", icon: "code", also: "repository git", run: go(repo) },
    { name: "How it works", kind: "GitHub", icon: "book", also: "architecture docs", run: go(`${repo}/blob/main/docs/architecture.md`) },
  ];

  const palettes = [];
  class Palette {
    constructor(root, close = () => {}) {
      this.root = root;
      this.close = close;
      const id = `results-${root.dataset.palette}`;
      root.innerHTML = `<input type="text" role="combobox" aria-expanded="true" aria-controls="${id}" aria-label="Search this page"
        placeholder="Search this page" autocomplete="off" spellcheck="false"><ul id="${id}" role="listbox" aria-label="Results"></ul>
        <p class="empty" role="status" hidden>Nothing found. Try “gravity”.</p>`;
      this.input = $("input", root);
      this.list = $("ul", root);
      this.input.addEventListener("input", () => { this.selected = 0; this.draw(); });
      this.input.addEventListener("keydown", (event) => this.key(event));
      // Keeps the cursor in the search field when a row is clicked.
      this.list.addEventListener("mousedown", (event) => event.preventDefault());
      this.list.addEventListener("click", (event) => {
        const row = event.target.closest("li");
        if (row) { this.selected = [...this.list.children].indexOf(row); this.run(); }
      });
      this.reset();
      palettes.push(this);
    }

    reset() { this.input.value = ""; this.selected = 0; this.draw(); }

    draw() {
      const query = this.input.value.trim().toLowerCase();
      const score = ({ name, also }) => {
        const title = name.toLowerCase();
        return title.startsWith(query) ? 3 : title.includes(` ${query}`) ? 2 : `${title} ${also}`.includes(query) ? 1 : 0;
      };
      this.results = ENTRIES.map((entry) => [query ? score(entry) : 1, entry])
        .filter(([points]) => points).sort((a, b) => b[0] - a[0]).slice(0, 5).map(([, entry]) => entry);
      this.list.innerHTML = this.results.map((entry, index) => `
        <li role="option" id="${this.list.id}-${index}" aria-selected="${index === this.selected}">${svg(entry.icon)}
          <span class="name">${entry.name}</span>${entry.get
            ? `<span>${entry.get() ? "On" : "Off"}</span><span class="switch ${entry.get() ? "on" : ""}" aria-hidden="true"></span>`
            : `<span>${entry.kind}</span>`}<span class="number" aria-hidden="true">${index + 1}</span></li>`).join("");
      this.input.setAttribute("aria-activedescendant", this.results.length ? `${this.list.id}-${this.selected}` : "");
      $(".empty", this.root).hidden = this.results.length > 0;
    }

    key(event) {
      if (event.isComposing || event.metaKey || event.ctrlKey || event.altKey) return;
      const count = this.results.length, number = /^[1-9]$/.test(event.key) ? Number(event.key) : 0;
      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        this.selected = count ? (this.selected + (event.key === "ArrowDown" ? 1 : count - 1)) % count : 0;
        this.draw();
      } else if (event.key === "Enter") this.run();
      else if (number && number <= count) { this.selected = number - 1; this.run(); }
      else return;
      event.preventDefault();
    }

    run() {
      const entry = this.results[this.selected];
      if (!entry) return;
      if (!entry.get) { this.close(); return entry.run(); }
      entry.set(!entry.get());
      const row = this.list.children[this.selected], on = entry.get();
      $(".switch", row).classList.toggle("on", on);
      $(".switch", row).previousElementSibling.textContent = on ? "On" : "Off";
      for (const other of palettes) if (other !== this) other.draw();
    }
  }

  const copy = $(".copy");
  copy.addEventListener("click", async () => {
    await navigator.clipboard.writeText($(".command code").textContent);
    copy.textContent = "Copied";
    setTimeout(() => { copy.textContent = "Copy"; }, 1600);
  });

  /* ---------- Start ---------- */

  const overlay = $(".overlay");
  new Palette($("[data-palette=inline]"));
  const popup = new Palette($("[data-palette=overlay]"), () => overlay.close());
  const togglePopup = () => {
    if (overlay.open) return overlay.close();
    popup.reset();
    overlay.showModal();
    popup.input.focus();
  };
  overlay.addEventListener("click", (event) => { if (event.target === overlay) overlay.close(); });
  $("[data-search]").addEventListener("click", (event) => { event.preventDefault(); togglePopup(); });
  addEventListener("keydown", (event) => {
    const typing = event.target.matches?.("input[type=text]");
    const shortcut = (event.metaKey || event.ctrlKey) && event.shiftKey && event.code === "Backslash";
    if (shortcut || (event.key === "/" && !typing)) { event.preventDefault(); togglePopup(); }
  });

  const form = $(".yours form");
  form.addEventListener("submit", (event) => event.preventDefault());
  form.addEventListener("input", ({ target }) => {
    if (target.name === "edge") bar.moveTo(target.value, 0.5);
    if (target.name === "size") { bar.size = target.value; bar.stay(1.5); bar.layout(); }
    if (target.name === "hides") { bar.hides = target.checked; bar.element.classList.toggle("faint", !bar.hides); }
  });
  form.reset();

  for (const li of [...bar.list.children]) bar.addItem(li);
  bar.listen();
  const enter = () => {
    pile.start();
    const { width, height } = bar.screen();
    bar.moveTo(bar.edge, 0.5);
    bar.settle();
    if (!calm.matches) {
      // It arrives the way you will move it: thrown in from the far side.
      bar.x.value = width * 0.2;
      bar.y.value = height * 0.75;
      bar.x.velocity = 1500;
      bar.y.velocity = -1500;
      bar.flying = true;
    }
    bar.stay(4); // Long enough to be seen, before it goes.
    $(".hint").hidden = false;
    addEventListener("resize", () => { bar.layout(); pile.build(); });

    let last = performance.now(), owed = 0, owedPile = 0;
    const frame = (now) => {
      const passed = Math.min((now - last) / 1000, 0.05);
      last = now;
      owed += passed;
      owedPile += passed;
      for (; owed >= STEP; owed -= STEP) bar.step();
      bar.watch();
      bar.draw();
      for (; owedPile >= 1 / 60; owedPile -= 1 / 60) if (pile.visible) pile.step();
      if (pile.visible) pile.draw();
      requestAnimationFrame(frame);
    };
    requestAnimationFrame(frame);
  };
  // The headline's letters are solid, so wait until its font has set their size.
  Promise.race([document.fonts.load("600 1em Unbounded"), new Promise((done) => setTimeout(done, 1500))]).then(enter, enter);
})();
