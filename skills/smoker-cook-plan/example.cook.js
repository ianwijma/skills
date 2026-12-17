/* Cook content for one cook plan page. Plain object, no code: the engine (cook-plan.js) does all the work.
   Text fields accept simple HTML (<b>, <br>, <em>). The weight drives everything: times, summary, examples, hints, rest length and text.
   Tokens work in EVERY text field (prep, setup, tips, hints, examples, probe hint, rule, stages) and follow the weight field on the page:
     {kg}              the current weight, e.g. 7.5
     {perkg:10 g}      N x the current weight, then the unit: 75 g at 7.5 kg (use for salt, rub, brine per kg)
     {dur:id}          length of that stage, e.g. {dur:serve} = the delay buffer
     {until:id}        time from grill-on to that stage
     {warnLow} {warnHigh}   the weight warning limits from `weight`
   Never type the weight, a stage length or a weight-based amount as a literal in text.
   This is the pork leg example. Copy it to data/<cook>-plan/<YYYY-MM>/cook.js and replace every value. */
window.COOK = {
  title: "Pork leg plan",                       // h1 on the page
  pageTitle: "Searwood pork leg plan",          // browser tab title
  eyebrow: "Weber Searwood XL 600",             // small line above the h1
  weightKg: 7.5,                                // default of the page weight field (URL ?weightKg=6 and the saved value win)
  search: "Phone-friendly cook plan for a skin-on rolled pork leg on a pellet grill rotisserie. Choose the grill start time or the serve time and the weight, and a timeline with clock times, grill settings and centre temperatures updates. The centre must reach 70°C and hold for 2 minutes. Includes skin prep, spit setup, probe placement, example schedules and troubleshooting.",
  intro: "Boneless pork leg on the spit, skin on.<br>Set a time and the weight.<br>The <b>centre temperature</b> decides the crisp and the pull.",
  hero: "hero.jpg",                             // image next to index.html, or "" for none
  heroAlt: "Weber Searwood XL 600 pellet grill",
  shareBase: "https://artifact.wijma.cloud/page/uxno89fs",  // https://<server>/page/<slug>, set after the first publish

  // Start values. planFrom: "eat" (plan back from the serve time) or "grillOn".
  defaults: { planFrom: "eat", grillOnTime: "06:00", eatTime: "16:30" },
  weight: { label: "Pork weight", min: 3, max: 9, step: 0.1, warnHigh: 8, warnLow: 5 },
  hints: {
    ok: "Estimates for a {kg} kg roll. Serve time includes {dur:serve} for delays.",
    low: "Estimates are weakest under {warnLow} kg. Trust the probes.",
    high: "Over {warnHigh} kg is outside this plan. Check your rotisserie's weight limit."
  },

  // Optional box under the summary. Only what is not obvious.
  check: { eyebrow: "Before the day", title: "📏 Dry-fit", lines: [
    "<b>Dry-fit the loaded spit:</b> grill cold, lid closed, turn it by hand. Pork touches the lid or walls? Trim it shorter."
  ] },

  // Prep cards: { title (start with an emoji), lines, why? }
  prep: { eyebrow: "1–2 days before cooking", title: "Skin prep", cards: [
    { title: "🧂 1–2 days before", lines: [
      "Rub the <b>inside of the roll and the cut ends</b> with your BBQ rub. Keep it off the skin.",
      "<b>Roll and tie</b> tight, skin outside, thin end tucked in. Tie every 2–3 cm. Trim the ends.",
      "Uncut skin: score 1 cm apart, into the fat, <b>not the meat</b>.",
      "Optional: pour boiling water over the skin. Pat dry.",
      "Rub on vinegar, then <b>salt the skin</b>. No oil.",
      "Rack, skin up, <b>uncovered on the bottom fridge shelf</b> (5°C / 41°F or colder) for 24–48 h."
    ], why: "dry skin crisps." },
    { title: "🌅 On cooking day", lines: [
      "Brush off wet salt. Pat the skin dry.",
      "<b>No oil yet.</b>",
      "Take the pork out just before loading.",
      "Empty heatproof drip tray under the spit. Apple or cherry pellets."
    ] }
  ] },

  // Probe diagram, always shown (no `probes` = 1 MEATER in the centre of a slab). 1 to 6 probes: at most 4 MEATER and 2 Searwood.
  // shape: "roll" | "slab" | "bird" | "pieces" (2-4 separate pieces such as wings or drumsticks, `pieces: 3`; `at` picks the piece, probe the 2 thickest).
  // onSpit adds rod and forks (roll, bird).
  // points: type = "meater" (wireless, default) | "searwood" (thin probe with a cable to the grill port); label; at = 0..1 along the length;
  //   angle = degrees around the meat (0 = from the top; a slab or pieces clamps to +/-60).
  probes: { eyebrow: "Before you put the pork on", shape: "roll", onSpit: true,
    hint: "Push each probe in to the safety line, handle out, clear of the rod and forks. <b>1:</b> thickest centre, decides. <b>2:</b> centre, 5 cm from 1: go by the <b>lower</b>. <b>3, 4:</b> 10 cm in from each end.",
    points: [
      { type: "meater", label: "Centre (decides)", at: 0.5,  angle: 0 },
      { type: "meater", label: "Centre check",     at: 0.55, angle: 60 },
      { type: "meater", label: "End",              at: 0.12, angle: -60 },
      { type: "meater", label: "End",              at: 0.88, angle: 150 } ] },

  timelineHint: "<b>Stop the motor</b> before you touch the spit.",

  // Time model, minutes from grill-on. A stage is at: N, or after: <id> + add (min) + perKg (min per kg), the added part capped by max.
  // Order of the list does not matter for display (sorted by time), but "after" must name an earlier entry.
  // Fields: id, name, emoji (one per step), grill (setting chip), probe (centre-temp chip), same (true: "Same setting" chip),
  // watch (true: dashed dot, look only), actions (one line each), why (only if it changes what Ian does),
  // tile (label in the summary strip), row (label in example cards), serve (true: the end; the serve time).
  stages: [
    { id: "start", at: 0, name: "Start the grill", emoji: "🔌", tile: "Grill start", grill: "SmokeBoost 80°C / 176°F",
      actions: ["Turn on the grill in SmokeBoost. Close the lid."] },
    { id: "on", after: "start", add: 15, name: "Put the pork on", emoji: "💨", same: true,
      actions: ["Fit the spit, start the motor, close the lid. SmokeBoost runs {dur:smoke}.", "Set MEATER alerts at 60°C and 70°C on probes 1 and 2."] },
    { id: "smoke", after: "on", add: 60, name: "Turn up to 175°C", emoji: "🔥", grill: "175°C / 350°F",
      actions: ["Turn SmokeBoost off. Set 175°C / 350°F."],
      why: "the centre must pass 60°C within about 4 h. Below that, bacteria make toxins." },
    { id: "early", after: "smoke", perKg: 14, name: "Watch for 60°C", emoji: "🌡️", watch: true, same: true,
      actions: ["An even roll can reach 60°C early. Done early? Rest it under loose foil."] },
    { id: "crisp", after: "smoke", perKg: 22, name: "Crisp the skin", emoji: "✨", tile: "Crisp skin", row: "Crisp the skin",
      grill: "Set 260°C / 500°F", probe: "60°C / 140°F",
      actions: ["At 60°C on the lower centre probe: stop the motor, wear gloves. Brush thin oil and a little salt on the skin. Foil the cut ends.", "Start the motor. Set 260°C / 500°F.", "After 20 min check the skin for burning."],
      why: "hot air crisps the skin." },
    { id: "pull", after: "crisp", add: 45, name: "Take the pork off", emoji: "🍖", tile: "Pork off", row: "Take pork off",
      grill: "Off", probe: "70°C / 158°F, held for 2 minutes",
      actions: ["Lowest centre probe holds 70°C / 158°F for 2 min. Then take the pork off.", "Rest it <b>{dur:rest}</b> under loose foil. No towels: they soften the crackling."],
      why: "rolled pork: cook it like mince." },
    { id: "rest", after: "pull", add: 30, perKg: 2, max: 45, name: "Rest ends", emoji: "⏳", watch: true, same: true, row: "Rest ends",
      actions: ["Slice. Keep the crackling apart so it stays crisp."] },
    { id: "serve", after: "rest", add: 30, name: "Serve", emoji: "🍽️", tile: "Serve", row: "Serve", serve: true }
  ],

  // Example cards. startAt = grill-on time, or eatAt = serve time. They use the current weight; weightKg on a card would fix it (avoid). show = stage ids.
  examples: [
    { title: "🍖 Whole roll, {kg} kg", startAt: "06:00", show: ["crisp", "pull", "rest", "serve"], note: "About {until:rest} to the end of the rest." },
    { title: "🕓 Serve at 16:00", eatAt: "16:00", show: ["crisp", "pull", "rest"] },
    { title: "🕔 Serve at 17:00", eatAt: "17:00", show: ["crisp", "pull", "rest"] },
    { title: "🎄 Christmas lunch, Friday 25 December", eatAt: "13:00", show: ["crisp", "pull", "rest"] }
  ],
  examplesNote: "Estimates. Each serve time includes {dur:serve} for delays.",

  // Probe target panels: t = temperature, n = what it means.
  probeTargets: { eyebrow: "MEATER probes 1 and 2, in the centre", title: "Centre temperatures", items: [
    { t: "5–60°C / 41–140°F", n: "Danger zone. Get the centre past 60°C within about 4 h." },
    { t: "60°C / 140°F", n: "Crisp the skin." },
    { t: "70°C / 158°F", n: "Lowest centre probe holds 70°C for 2 min. Then take the pork off." }
  ] },

  setup: { eyebrow: "Loading the pork", title: "Spit setup", cards: [
    { title: "⚖️ Centre and balance", lines: [
      "Skewer through the <b>centre</b>, end to end, clear of both grate walls (about 91 cm wide).",
      "<b>1 fork at each end</b>, pushed in deep. Tighten the screws.",
      "<b>Balance it</b> by hand. One side always drops? Move it closer to the spit.",
      "Trim loose twine. It burns and snags."
    ], why: "an off-centre roll stops the motor." }
  ] },

  tips: { eyebrow: "If it goes wrong", title: "Troubleshooting", cards: [
    { title: "🫧 Skin stays soft", lines: [
      "The centre decides, not the skin: hold <b>70°C / 158°F</b> for 2 min.",
      "Still soft? Take the pork off, cut the skin off in one sheet, crisp it on a metal tray in a 250°C / 480°F oven while the pork rests."
    ] },
    { title: "🔥 An end cooks too fast", lines: ["Stop the motor. Foil that end. Start the motor."] },
    { title: "⚠️ Skin starts to burn", lines: ["Lower the grill to <b>175°C / 350°F</b>. Stop the motor, wear gloves, foil the dark patch."] },
    { title: "⚙️ Spit slips or stops", lines: ["Stop the motor, wear gloves. Tighten the forks, rebalance by hand. Still too heavy? Trim the pork shorter."] }
  ] },

  rule: { eyebrow: "The rule", lines: [
    "Time sets the smoke and the rest. The centre temperature sets the crisp and the pull.",
    "Running late? Do not turn the heat up early. Serve later."
  ] }
};
