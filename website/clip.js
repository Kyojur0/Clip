(() => {
  const root = document.getElementById("afterglow"),
    q = (s) => root.querySelector(s),
    all = (s) => Array.from(root.querySelectorAll(s));
  const reduced = matchMedia("(prefers-reduced-motion:reduce)");
  const theme = { tone: "purple", moving: !reduced.matches };
  const surface = q(".web"),
    dim = q(".dim"),
    box = q(".box"),
    demo = q(".showcase"),
    cue = q(".live");
  const clamp = (v, min = 0, max = 1) => Math.max(min, Math.min(max, v));
  if (!/Mac|iPhone|iPad/i.test(navigator.platform || "")) all(".os").forEach((e) => (e.hidden = true));

  // The demo uses only local samples. It never touches the system clipboard.
  const pane = q(".popup"),
    editor = q(".editor"),
    list = q(".list"),
    rows = all(".cliprow"),
    tabs = all(".filters button"),
    rail = q(".glider"),
    mark = q(".highlight"),
    search = q(".query"),
    note = q(".pasted"),
    clear = q(".cleanup"),
    glass = q(".glass"),
    empty = q(".empty"),
    reopen = q(".again");
  for (const [file, name, age] of [
    ["aurora.webp", "Purple aurora", "12 min ago"],
    ["reactions/4.gif", "Chill frog", "14 min ago"],
    ["reactions/1.gif", "Love heart", "18 min ago"],
  ]) {
    const row = rows[2].cloneNode(true),
      img = row.querySelector("img");
    img.src = "./" + file;
    img.alt = name;
    row.dataset.age = age;
    row.setAttribute("aria-label", "Paste " + name);
    list.append(row);
    rows.push(row);
  }
  for (const row of rows.filter((r) => r.dataset.type === "Images")) {
    const img = row.querySelector("img");
    const size = () => {
      row.dataset.size = img.naturalWidth + " × " + img.naturalHeight;
      if (active === row) highlight(row);
    };
    img.addEventListener("load", size);
    if (img.complete && img.naturalWidth)
      row.dataset.size = img.naturalWidth + " × " + img.naturalHeight;
  }
  let order = [...rows],
    filtered = [],
    filter = 0,
    active = null,
    expanded = null,
    hover,
    emptyNow = false,
    owner,
    announce,
    point = null,
    anchor = null;

  const text = (row) => row.querySelector(".item")?.textContent || row.querySelector("img").alt;
  function motion(el, frames, duration = 300, ease = "cubic-bezier(.18,.78,.25,1)") {
    if (!theme.moving || reduced.matches) return;
    return el.animate(frames, { duration, easing: ease });
  }
  function layout() {
    if (pane.hidden || !picker.hidden) return;
    rail.style.width = tabs[filter].offsetWidth + "px";
    rail.style.transform = "translateX(" + tabs[filter].offsetLeft + "px)";
    if (!active || active.hidden) return;
    let h = active.offsetHeight,
      t = active.offsetTop;
    mark.style.height = h + "px";
    mark.style.transform = "translateY(" + t + "px)";
    const board = q(".board");
    if (t < board.scrollTop) board.scrollTop = t;
    else if (t + h > board.scrollTop + board.clientHeight) board.scrollTop = t + h - board.clientHeight;
  }
  function collapse() {
    clearTimeout(hover);
    hover = 0;
    if (expanded) {
      expanded.classList.remove("expanded");
      expanded = null;
    }
  }
  function highlight(row) {
    if (!row || row.hidden) return;
    if (row !== active) {
      collapse();
      active?.classList.remove("on");
    }
    if (active !== row) transform.selectedIndex = 0;
    active = row;
    actions();
    row.classList.add("on");
    q(".barinfo span").textContent =
      row.dataset.type === "Images"
        ? row.dataset.size || "Image"
        : row.dataset.type === "Links"
          ? new URL(text(row)).hostname
          : text(row).length + " characters";
    q(".barinfo span+span").textContent = row.dataset.age;
    layout();
  }
  function refresh() {
    collapse();
    list.classList.toggle("gallery", filter === 3);
    let needle = search.value.trim().toLowerCase();
    tabs.forEach((t, i) => t.setAttribute("aria-pressed", String(i === filter)));
    filtered = order.filter(
      (row) =>
        !emptyNow &&
        (!filter || tabs[filter].textContent === row.dataset.type) &&
        text(row).toLowerCase().includes(needle),
    );
    order.forEach((row) => {
      row.hidden = !filtered.includes(row);
      row.classList.remove("on");
      if (!row.hidden) row.querySelector("kbd").textContent = "⌘" + (filtered.indexOf(row) + 1);
    });
    q(".count").textContent = filtered.length;
    mark.hidden = list.hidden = !filtered.length;
    empty.hidden = !!filtered.length;
    q(".empty strong").textContent = emptyNow ? "Nothing copied yet" : "No matches";
    q(".empty button").textContent = emptyNow ? "Restore sample clips" : "Reset search";
    q(".titlegroup").hidden = !search.hidden;
    clear.textContent = search.hidden ? "Clear all" : "Done";
    clear.hidden = emptyNow && search.hidden;
    glass.disabled = emptyNow;
    if (filtered.length) highlight(filtered[0]);
    else {
      active = null;
      actions();
      q(".barinfo span").textContent = "";
      q(".barinfo span+span").textContent = "";
      layout();
    }
  }
  function reset(resetRows = false) {
    if (resetRows) {
      order = [...rows];
      order.forEach((row) => list.append(row));
      rows.forEach(
        (r, i) =>
          (r.dataset.age = [
            "Just now",
            "2 min ago",
            "5 min ago",
            "9 min ago",
            "12 min ago",
            "14 min ago",
            "18 min ago",
          ][i]),
      );
    }
    filter = 0;
    emptyNow = false;
    search.value = "";
    search.hidden = true;
    refresh();
  }
  // Navigation and viewport-relative popup placement.
  const menu = q(".menu"),
    nav = q(".navpop");
  function menuState(on) {
    nav.hidden = !on;
    menu.setAttribute("aria-expanded", String(on));
    if (on)
      motion(
        nav,
        [
          { opacity: 0, transform: "translateY(-5px) scale(.975)" },
          { opacity: 1, transform: "none" },
        ],
        187,
      );
  }
  menu.onclick = () => menuState(nav.hidden);
  root.addEventListener("click", (ev) => {
    if (!menu.contains(ev.target) && !nav.hidden) menuState(false);
  });
  root.addEventListener("pointermove", (ev) => {
    point = { x: ev.clientX, y: ev.clientY };
    if (!theme.moving || ev.pointerType === "touch" || reduced.matches || !dim.hidden) return;
    const sky = ev.target.closest(".hero,.second");
    if (!sky) return;
    const r = sky.getBoundingClientRect();
    sky.style.setProperty("--dx", ((ev.clientX - r.left) / r.width - 0.5) * 4.7 + "%");
    sky.style.setProperty("--dy", ((ev.clientY - r.top) / r.height - 0.5) * 4.9 + "%");
  });
  root.addEventListener("pointerleave", () => (point = null));
  all(".hero,.second").forEach((el) =>
    el.addEventListener("pointerleave", () => {
      el.style.setProperty("--dx", "0%");
      el.style.setProperty("--dy", "0%");
    }),
  );
  function eventPlace(e) {
    if (!e && point) return { ...point, byPointer: true };
    return { x: dim.clientWidth / 2, y: dim.clientHeight / 2 };
  }
  function position() {
    if (dim.hidden || !anchor) return;
    const obj = demo.hidden ? box : demo,
      w = obj.offsetWidth,
      h = obj.offsetHeight;
    const inset = 10;
    const x = clamp(
      anchor.byPointer ? anchor.x - w * 0.26 : (dim.clientWidth - w) / 2,
      inset,
      Math.max(inset, dim.clientWidth - w - inset),
    );
    const y = clamp(
      anchor.byPointer ? anchor.y - h * 0.27 : (dim.clientHeight - h) / 2,
      inset,
      Math.max(inset, dim.clientHeight - h - inset),
    );
    obj.style.left = Math.round(x) + "px";
    obj.style.top = Math.round(y) + "px";
    obj.style.transformOrigin = anchor.byPointer
      ? clamp(anchor.x - x, 0, w) + "px " + clamp(anchor.y - y, 0, h) + "px"
      : "50% 50%";
  }
  window.addEventListener("resize", position);
  function appear(el) {
    motion(
      el,
      [
        { opacity: 0.1, transform: "translateY(8px) scale(.88)" },
        { opacity: 1, transform: "translateY(-1px) scale(1.012)", offset: 0.7 },
        { opacity: 1, transform: "none" },
      ],
      299,
    );
  }
  function lockUI(e, source, kind) {
    owner = source.closest(".navpop") ? menu : source;
    anchor = eventPlace(e);
    menuState(false);
    dim.hidden = false;
    dim.dataset.kind = kind;
    surface.inert = true;
    dim.scrollTop = 0;
    box.hidden = kind !== "box";
    demo.hidden = kind === "box";
    motion(
      dim,
      [{ backgroundColor: "transparent" }, { backgroundColor: getComputedStyle(dim).backgroundColor }],
      153,
    );
  }
  function openDemo(e, source) {
    lockUI(e, source, "demo");
    showClips();
    const launch = source.dataset.launch;
    const target = modes.find((m) => m.textContent === launch);
    if (target) mode(target);
    if (launch === "Images") {
      reset(true);
      tabs[3].click();
    }
    if (launch === "multi" || launch === "case") {
      reset(true);
      if (launch === "multi") selection(true);
      else {
        transform.selectedIndex = 1;
        transform.focus();
      }
    }
  }
  function showClips() {
    editor.hidden = true;
    pane.hidden = false;
    mode(modes[0]);
    selection(false);
    search.hidden = true;
    search.value = "";
    filter = 0;
    refresh();
    position();
    appear(demo);
    const focus = active || q(".empty button");
    focus.focus({ preventScroll: true });
    cue.textContent = emptyNow
      ? "No sample clips left. Restore samples to try again."
      : "Choose a sample to paste into a note.";
  }
  all("[data-launch]").forEach((button) => (button.onclick = (e) => openDemo(e, button)));
  function dismiss() {
    clearTimeout(announce);
    collapse();
    surface.inert = false;
    dim.hidden = true;
    box.hidden = demo.hidden = true;
    cue.textContent = "";
    if (owner && owner.isConnected && owner !== root && owner !== surface)
      owner.focus({ preventScroll: true });
  }
  all(".shut,.x").forEach((el) => (el.onclick = dismiss));
  dim.addEventListener("click", (ev) => {
    if (ev.target === dim) dismiss();
  });
  all('a[href^="#"]').forEach((link) => link.addEventListener("click", () => menuState(false)));
  all("[data-info]").forEach(
    (el) =>
      (el.onclick = (ev) => {
        lockUI(ev, el, "box");
        position();
        appear(box);
        q(".x").focus({ preventScroll: true });
      }),
  );
  const modes = all(".modes button:not(.shut)"),
    picker = q(".picker"),
    field = q(".tools input"),
    groups = q(".groups"),
    tone = q(".tone"),
    catalog = q(".catalog");
  const multi = q(".multi"),
    transform = q(".transform"),
    separator = q(".separator"),
    insert = q(".insert");
  let selecting = false,
    chosen = [],
    library,
    loading;
  function actions() {
    multi.textContent = selecting ? "Cancel" : "Select";
    multi.disabled = emptyNow;
    separator.hidden = !selecting;
    transform.hidden = selecting;
    transform.disabled = !active || active.dataset.type === "Images";
    insert.disabled = selecting ? !chosen.length : !active;
    insert.textContent = selecting ? "Paste (" + chosen.length + ")" : "Paste ↵";
    filtered.forEach((row, i) => {
      const n = chosen.indexOf(row);
      if (selecting) row.setAttribute("aria-pressed", String(n >= 0));
      else row.removeAttribute("aria-pressed");
      row.querySelector("kbd").textContent = selecting ? (n >= 0 ? n + 1 : "○") : "⌘" + (i + 1);
    });
  }
  function selection(on) {
    selecting = on;
    chosen = [];
    transform.selectedIndex = separator.selectedIndex = 0;
    actions();
  }
  multi.onclick = () => selection(!selecting);
  insert.onclick = () => (selecting ? send(chosen) : paste(active));
  const reactions = [
    "Crying cat sad tears",
    "Love heart",
    "Happy duck dance",
    "Wow surprise",
    "Chill frog meme",
    "LOL funny laugh",
    "Cat love blush",
    "Yes party",
    "Sleepy cat meme",
    "Confused duck meme",
    "Love pink heart",
    "Funny frog",
    "Nope reaction",
    "Cat crying funny",
    "Duck love",
  ];
  const categories = [
    ["Trending", 2, ""],
    ["Reactions", 3, "reactions"],
    ["Memes", 4, "memes"],
    ["Love", 1, "love"],
    ["Cats", 0, "cat"],
    ["Funny", 5, "funny"],
    ["Celebration", 7, "party"],
    ["Chill", 8, "chill"],
  ];
  const sets = [
    [0, 3, 7, 12],
    [4, 8, 9],
    [1, 6, 10, 14],
    [2, 5, 11, 13],
  ];
  const sections = ["Discover", "Favourites", "Recent"];
  const stars = new Set(),
    recents = [];
  let group = 0,
    topic = null;
  const gifMode = () => picker.dataset.kind === "GIFs";
  const gifBar = q(".gifbar"),
    suggestions = q(".phrases");
  function makeButton(parent, title, click) {
    const b = document.createElement("button");
    b.textContent = title;
    b.onclick = click;
    parent.append(b);
    return b;
  }
  function reaction(i) {
    const img = new Image();
    img.src = "./reactions/" + i + ".gif";
    img.alt = reactions[i];
    syncReaction(img);
    return img;
  }
  function gifPanel() {
    const term = field.value.trim().toLowerCase();
    gifBar.replaceChildren();
    suggestions.replaceChildren();
    catalog.replaceChildren();
    catalog.scrollTop = 0;
    sections.forEach((name, i) => {
      const b = makeButton(gifBar, name, () => {
        group = i;
        topic = null;
        field.value = "";
        gifPanel();
      });
      b.setAttribute("aria-pressed", String(group === i));
    });
    const grid = document.createElement("div");
    catalog.append(grid);
    if (!term && group === 0 && topic === null) {
      grid.className = "topics";
      for (const [title, id, query] of categories) {
        const b = makeButton(grid, title, () => {
          topic = query;
          gifPanel();
        });
        b.prepend(reaction(id));
      }
      return;
    }
    const needle = term || topic || "";
    const ids =
      group === 1
        ? [...stars]
        : group === 2
          ? recents
          : reactions
              .map((_, i) => i)
              .filter((i) => {
                const words =
                  reactions[i] +
                  " " +
                  ["reactions", "memes", "love", "funny"][sets.findIndex((set) => set.includes(i))];
                return needle.split(" ").every((w) => words.toLowerCase().includes(w));
              });
    if (term)
      [
        "cat crying",
        "cat love",
        "cat funny",
        "sleepy cat",
        "happy duck",
        "duck love",
        "frog chill",
        "frog funny",
        "love heart",
        "wow surprise",
        "yes party",
        "funny",
        "meme",
      ]
        .filter((w) => w !== term && w.includes(term))
        .slice(0, 3)
        .forEach((w) =>
          makeButton(suggestions, w, () => {
            field.value = w;
            gifPanel();
            field.focus();
          }),
        );
    grid.className = "results";
    for (const i of ids) {
      const slot = document.createElement("div");
      grid.append(slot);
      const b = makeButton(slot, "", () => {
        const old = recents.indexOf(i);
        if (old >= 0) recents.splice(old, 1);
        recents.unshift(i);
        showNote(reaction(i));
      });
      b.append(reaction(i));
      b.className = "choosegif";
      const star = makeButton(slot, "", () => {
        if (stars.has(i)) stars.delete(i);
        else stars.add(i);
        if (group === 1) gifPanel();
        else updateStar();
      });
      function updateStar() {
        star.className = "gifstar";
        star.textContent = stars.has(i) ? "★" : "☆";
        star.setAttribute("aria-pressed", String(stars.has(i)));
        star.setAttribute("aria-label", (stars.has(i) ? "Unfavourite " : "Favourite ") + reactions[i]);
      }
      updateStar();
    }
    if (!ids.length)
      catalog.textContent =
        group === 1
          ? "Star a GIF to see it here."
          : group === 2
            ? "Your last GIF picks will appear here."
            : "No sample matches. Try “cat”.";
  }
  function render() {
    if (gifMode()) {
      topic = null;
      group = 0;
      gifPanel();
      return;
    }
    if (!library) return;
    const query = field.value.trim().toLowerCase();
    const sections = new Map();
    const fragment = document.createDocumentFragment();
    for (const entry of library) {
      const [kind, group, value, name] = entry;
      if (kind !== picker.dataset.kind || (query && !entry.join(" ").toLowerCase().includes(query)))
        continue;
      if (!sections.has(group)) {
        const heading = document.createElement("h4"),
          grid = document.createElement("div");
        heading.textContent = group;
        grid.className = "glyphs";
        fragment.append(heading, grid);
        sections.set(group, grid);
      }
      const button = document.createElement("button");
      button.textContent =
        (kind === "Emoji" && tone.selectedIndex && entry[4 + tone.selectedIndex]) || value;
      button.title = name || value;
      button.tabIndex = -1;
      sections.get(group).append(button);
    }
    groups.replaceChildren(
      new Option("Categories", ""),
      ...Array.from(sections.keys(), (g) => new Option(g)),
    );
    groups.disabled = !sections.size;
    catalog.replaceChildren(fragment);
    if (!sections.size) catalog.textContent = "No matches. Try another search.";
    catalog.scrollTop = 0;
  }
  async function mode(button) {
    collapse();
    modes.forEach((m) => m.setAttribute("aria-pressed", String(m === button)));
    picker.hidden = button === modes[0];
    if (picker.hidden) {
      layout();
      return;
    }
    picker.dataset.kind = button.textContent;
    groups.hidden = gifMode();
    gifBar.hidden = suggestions.hidden = !gifMode();
    tone.hidden = picker.dataset.kind !== "Emoji";
    field.value = "";
    field.placeholder = "Search " + picker.dataset.kind.toLowerCase();
    field.focus({ preventScroll: true });
    if (gifMode()) {
      render();
      return;
    }
    if (!library) {
      catalog.textContent = "Loading characters…";
      try {
        loading ??= fetch("./Resources/Characters.tsv")
          .then((r) => {
            if (!r.ok) throw Error();
            return r.text();
          })
          .then((data) =>
            data
              .trimEnd()
              .split("\n")
              .map((line) => line.split("\t")),
          );
        library = await loading;
      } catch {
        loading = null;
        catalog.textContent = "Couldn’t load characters. Select the tab to retry.";
        return;
      }
    }
    render();
  }
  modes.forEach((m) => (m.onclick = () => mode(m)));
  field.oninput = tone.onchange = render;
  groups.onchange = () => {
    catalog.querySelectorAll("h4")[groups.selectedIndex - 1]?.scrollIntoView({ block: "start" });
    groups.selectedIndex = 0;
  };
  catalog.onclick = (e) => {
    if (gifMode() || !e.target.matches("button")) return;
    const span = document.createElement("span");
    span.textContent = e.target.textContent;
    showNote(span);
  };
  function moveCharacter(e) {
    if (e.target.matches("select")) return;
    const buttons = Array.from(catalog.querySelectorAll("button:not(.gifstar)"));
    if (!buttons.length) return;
    if (e.target === field && e.key === "Enter") {
      e.preventDefault();
      buttons[0].click();
      return;
    }
    const step = gifMode()
      ? catalog.querySelector(".topics")
        ? 2
        : 3
      : picker.dataset.kind === "Kaomoji"
        ? 2
        : 8;
    const delta = { ArrowLeft: -1, ArrowRight: 1, ArrowDown: step, ArrowUp: -step }[e.key];
    if (!delta || (e.target === field && Math.abs(delta) === 1)) return;
    e.preventDefault();
    const i = buttons.indexOf(e.target);
    buttons[i < 0 ? 0 : clamp(i + delta, 0, buttons.length - 1)].focus();
  }
  function paste(row) {
    if (!row || row.hidden || pane.hidden) return;
    if (selecting) {
      chosen = chosen.includes(row) ? chosen.filter((r) => r !== row) : [...chosen, row];
      actions();
      return;
    }
    send([row]);
  }
  function send(items) {
    if (!items.length) return;
    const block = document.createElement("span");
    items.forEach((row, i) => {
      if (i) block.append(["\n", " ", ", "][separator.selectedIndex]);
      const photo = row.dataset.type === "Images";
      const el = document.createElement(photo ? "img" : "span");
      if (photo) {
        const source = row.querySelector("img");
        el.src = source.dataset.animated || source.src;
        syncReaction(el);
        el.alt = text(row);
      } else {
        const original = text(row);
        el.textContent = [
          original,
          original.toUpperCase(),
          original.toLowerCase(),
          original.toLowerCase().replace(/\b[a-z]/g, (c) => c.toUpperCase()),
          original,
        ][transform.selectedIndex];
        if (row.dataset.type === "Links" && !transform.selectedIndex) el.className = "p-link";
      }
      block.append(el);
    });
    order = [...items, ...order.filter((row) => !items.includes(row))];
    order.forEach((r) => list.append(r));
    rows.filter((r) => r.dataset.age === "Just now").forEach((r) => (r.dataset.age = "1 min ago"));
    items.forEach((r) => (r.dataset.age = "Just now"));
    showNote(block);
  }
  function showNote(block) {
    collapse();
    note.append(block);
    pane.hidden = true;
    editor.hidden = false;
    q(".erase").hidden = false;
    q(".confirm").style.visibility = "visible";
    note.scrollTop = note.scrollHeight;
    cue.textContent = "Pasted in the sample note.";
    position();
    motion(
      editor,
      [
        { opacity: 0.45, transform: "translateY(9px) scale(.96)" },
        { opacity: 1, transform: "none" },
      ],
      240,
    );
    motion(
      note.lastElementChild,
      [
        { opacity: 0, transform: "translateY(8px)" },
        { opacity: 1, transform: "none" },
      ],
      368,
    );
    reopen.focus({ preventScroll: true });
  }
  q(".erase").onclick = () => {
    note.replaceChildren();
    q(".erase").hidden = true;
    q(".confirm").style.visibility = "hidden";
    cue.textContent = "Sample note cleared";
    reopen.focus({ preventScroll: true });
  };
  reopen.onclick = showClips;
  rows.forEach((row) => {
    row.onpointermove = (ev) => {
      if (ev.pointerType === "touch") return;
      if (active !== row) highlight(row);
      if (row.dataset.type === "Images" && !expanded && !hover)
        hover = setTimeout(() => {
          if (active === row && !pane.hidden) {
            row.classList.add("expanded");
            expanded = row;
          }
        }, 250);
    };
    row.onpointerleave = collapse;
    row.onfocus = () => highlight(row);
    row.onclick = () => paste(row);
  });
  tabs.forEach(
    (tab, i) =>
      (tab.onclick = () => {
        filter = i;
        if (i === 3) {
          search.value = "";
          search.hidden = true;
        }
        refresh();
        motion(
          filtered.length ? list : empty,
          [
            { opacity: 0.6, translate: "0 4px" },
            { opacity: 1, translate: "0 0" },
          ],
          190,
        );
        cue.textContent = tabs[i].textContent + ", " + filtered.length + " results";
      }),
  );
  glass.onclick = () => {
    search.hidden = false;
    refresh();
    search.focus({ preventScroll: true });
  };
  search.oninput = () => {
    refresh();
    cue.textContent = filtered.length + " results";
  };
  clear.onclick = () => {
    if (!search.hidden) {
      search.hidden = true;
      search.value = "";
      refresh();
      glass.focus({ preventScroll: true });
    } else {
      emptyNow = true;
      selection(false);
      refresh();
      q(".empty button").focus({ preventScroll: true });
    }
  };
  q(".empty button").onclick = () => {
    reset(true);
    tabs[0].focus({ preventScroll: true });
  };
  document.addEventListener("keydown", (e) => {
    if (e.isComposing || e.defaultPrevented) return;
    const shortcut = e.altKey && e.code === "KeyV" && !e.metaKey && !e.ctrlKey;
    if (shortcut && e.repeat) {
      e.preventDefault();
      return;
    }
    if (shortcut) {
      e.preventDefault();
      if (dim.hidden)
        openDemo(null, root.contains(document.activeElement) ? document.activeElement : root);
      else if (!editor.hidden && box.hidden) showClips();
      else dismiss();
      return;
    }
    if (dim.hidden) {
      if (!nav.hidden && e.key === "Escape") {
        e.preventDefault();
        menuState(false);
        menu.focus({ preventScroll: true });
      }
      return;
    }
    if (e.key === "Escape") {
      e.preventDefault();
      if (!demo.hidden && !pane.hidden && !picker.hidden) {
        mode(modes[0]);
        modes[0].focus();
      } else if (!demo.hidden && !pane.hidden && selecting) {
        selection(false);
        multi.focus();
      } else if (!demo.hidden && !pane.hidden && (filter || !search.hidden)) {
        filter = 0;
        search.value = "";
        search.hidden = true;
        refresh();
        active?.focus({ preventScroll: true });
      } else dismiss();
      return;
    }
    if (e.key === "Tab") {
      const allowed = Array.from(
        dim.querySelectorAll(
          "input:not([disabled]),select:not([disabled]),button:not([disabled]):not([tabindex='-1']),a[href]",
        ),
      ).filter((el) => el.getClientRects().length);
      const i = allowed.indexOf(document.activeElement);
      if (i === -1 || (i === 0 && e.shiftKey) || (i === allowed.length - 1 && !e.shiftKey)) {
        e.preventDefault();
        allowed[e.shiftKey ? allowed.length - 1 : 0]?.focus({ preventScroll: true });
      }
      return;
    }
    if (demo.hidden || pane.hidden) return;
    if (!picker.hidden) {
      moveCharacter(e);
      return;
    }
    if (e.target.matches("select")) return;
    if (e.key === "Enter" && selecting && (e.target === search || e.target === active)) {
      e.preventDefault();
      send(chosen);
      return;
    }
    if (e.code === "Space" && selecting && e.target === active) {
      e.preventDefault();
      paste(active);
      return;
    }
    if (
      !emptyNow &&
      ((e.metaKey && e.key === "f") ||
        (search.hidden && e.key.length === 1 && e.key !== " " && !e.metaKey && !e.ctrlKey && !e.altKey))
    ) {
      e.preventDefault();
      if (!e.metaKey) search.value = e.key;
      glass.click();
      if (e.metaKey) search.select();
      return;
    }
    if (!filtered.length) return;
    if (
      filter === 3 &&
      e.target !== search &&
      ["ArrowDown", "ArrowUp", "ArrowLeft", "ArrowRight"].includes(e.key)
    ) {
      e.preventDefault();
      const delta = { ArrowDown: 2, ArrowUp: -2, ArrowLeft: -1, ArrowRight: 1 }[e.key];
      filtered[filtered.indexOf(active) + delta]?.focus();
      return;
    }
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      e.preventDefault();
      const i = filtered.indexOf(active),
        target = filtered[(i + (e.key === "ArrowDown" ? 1 : -1) + filtered.length) % filtered.length];
      highlight(target);
      if (e.target !== search) target.focus({ preventScroll: true });
      clearTimeout(announce);
      announce = setTimeout(() => (cue.textContent = text(target)), 130);
    } else if (e.key === "Enter" && (e.target === search || e.target.classList.contains("cliprow"))) {
      e.preventDefault();
      paste(active);
    } else if (e.code === "Space" && e.target === active && active.dataset.type === "Images") {
      e.preventDefault();
      if (expanded) collapse();
      else {
        expanded = active;
        expanded.classList.add("expanded");
      }
    } else if (e.metaKey && filtered[+e.key - 1]) {
      e.preventDefault();
      paste(filtered[+e.key - 1]);
    }
  });
  new ResizeObserver(layout).observe(list);
  new ResizeObserver(() => {
    layout();
    position();
  }).observe(pane);
  new ResizeObserver(position).observe(dim);
  reset();
  // Each feature card uses its own sample state.
  const find = q(".finder input"),
    examples = all(".result"),
    samples = examples.map((el) => el.querySelector("span").textContent);
  let userSearched = false,
    autoSearch = 0;
  function showExamples() {
    const needle = find.value.toLowerCase().trim();
    let n = 0;
    examples.forEach((el, i) => {
      const source = samples[i],
        pos = source.toLowerCase().indexOf(needle),
        label = el.querySelector("span");
      el.hidden = pos < 0 || n === 2;
      if (el.hidden) return;
      n++;
      label.replaceChildren();
      if (!needle) {
        label.textContent = source;
        return;
      }
      const mk = document.createElement("mark");
      mk.textContent = source.slice(pos, pos + needle.length);
      label.append(source.slice(0, pos), mk, source.slice(pos + needle.length));
    });
    q(".noresult").hidden = n !== 0;
  }
  find.onfocus = () => {
    userSearched = true;
    clearTimeout(autoSearch);
    find.select();
  };
  find.oninput = () => {
    userSearched = true;
    clearTimeout(autoSearch);
    showExamples();
  };
  showExamples();
  const pp = q(".preview-pic");
  let openPreview,
    manualPreview = false;
  pp.onpointerenter = (ev) => {
    if (ev.pointerType !== "touch") openPreview = setTimeout(() => pp.classList.add("bloom"), 250);
  };
  pp.onpointerleave = () => {
    clearTimeout(openPreview);
    pp.classList.remove("bloom");
  };
  pp.onclick = () => {
    manualPreview = true;
    clearTimeout(openPreview);
    const pressed = pp.getAttribute("aria-pressed") !== "true";
    pp.classList.remove("bloom");
    pp.setAttribute("aria-pressed", String(pressed));
    pp.setAttribute("aria-label", pressed ? "Shrink Mount Fuji preview" : "Expand Mount Fuji preview");
  };
  const quickKeys = all(".quick .keyset button"),
    quickCopy = ["Lake Kawaguchi", "https://maps.apple.com", "Tokyo → Fuji, 07:30"];
  let userQuick = false;
  function keypress(el) {
    motion(
      el,
      [
        { transform: "translateY(0)" },
        { transform: "translateY(4px)", offset: 0.35 },
        { transform: "translateY(4px)", offset: 0.65 },
        { transform: "translateY(0)" },
      ],
      345,
    );
  }
  function pressQuick(i) {
    const target = q(".mtext");
    keypress(q(".quick .keyset>kbd"));
    keypress(quickKeys[i]);
    quickKeys.forEach((el, j) => el.setAttribute("aria-pressed", String(i === j)));
    target.textContent = quickCopy[i];
    motion(
      target,
      [
        { transform: "translateY(4px)", opacity: 0.35 },
        { transform: "none", opacity: 1 },
      ],
      245,
    );
  }
  quickKeys.forEach(
    (el, i) =>
      (el.onclick = () => {
        userQuick = true;
        pressQuick(i);
      }),
  );
  const accents = {
    purple: [0, "#7041ee", "#7043df", "#b69afa"],
    blue: [-36, "#2e63df", "#1f63ce", "#91c5ff"],
    pink: [58, "#bf327b", "#be3274", "#fe99cf"],
    orange: [114, "#c94e18", "#b8440e", "#ffb47a"],
    mint: [-94, "#007e70", "#087d67", "#71e2c1"],
  };
  const appearance = q(".colour .miniwindow"),
    flip = q(".flip"),
    switcher = q(".playing");
  let darkSample = false,
    userStyle = false,
    privateTouch = false;
  function changeMode(dark) {
    darkSample = dark;
    appearance.classList.toggle("night", dark);
    flip.setAttribute("aria-pressed", String(dark));
    const moon = flip.firstElementChild,
      sun = flip.lastElementChild;
    moon.style.display = dark ? "none" : "";
    sun.hidden = !dark;
    flip.setAttribute(
      "aria-label",
      dark
        ? "Use light appearance for the sample clipboard"
        : "Use dark appearance for the sample clipboard",
    );
  }
  function paintAccent(tone) {
    const [hue, button, solid, soft] = accents[tone] || accents.purple;
    root.style.setProperty("--hue", hue + "deg");
    root.style.setProperty("--tone", solid);
    root.style.setProperty("--key", soft);
    root.style.setProperty("--violet", button);
    all("[data-tone]").forEach((el) =>
      el.setAttribute("aria-pressed", String(el.dataset.tone === tone)),
    );
  }
  // Freeze each local GIF on a single frame for Pause and Reduce Motion.
  function syncReaction(img) {
    if (!img.src.includes("/reactions/") && !img.dataset.animated) return;
    if (theme.moving && !reduced.matches) {
      if (img.dataset.animated) {
        img.src = img.dataset.animated;
        delete img.dataset.animated;
      }
      return;
    }
    if (img.dataset.animated) return;
    if (!img.complete) {
      img.addEventListener("load", () => syncReaction(img), { once: true });
      return;
    }
    if (!img.naturalWidth) return;
    const frame = document.createElement("canvas");
    frame.width = img.naturalWidth;
    frame.height = img.naturalHeight;
    frame.getContext("2d").drawImage(img, 0, 0);
    img.dataset.animated = img.src;
    img.src = frame.toDataURL();
  }
  function syncMotion() {
    all("img").forEach(syncReaction);
    root.classList.toggle("freeze", !theme.moving || reduced.matches);
    switcher.children[0].hidden = !theme.moving;
    switcher.children[1].hidden = theme.moving;
    switcher.children[2].textContent = theme.moving ? "Pause motion" : "Play motion";
    switcher.hidden = reduced.matches;
  }
  paintAccent(theme.tone);
  syncMotion();
  all("[data-tone]").forEach(
    (b) =>
      (b.onclick = () => {
        userStyle = true;
        theme.tone = b.dataset.tone;
        paintAccent(theme.tone);
      }),
  );
  flip.onclick = () => {
    userStyle = true;
    changeMode(!darkSample);
  };
  const stack = q(".stack"),
    power = q(".close-power");
  function quit(exited) {
    stack.classList.toggle("gone", exited);
    power.setAttribute("aria-label", exited ? "Restore privacy demo" : "Simulate quitting Clip");
    power.querySelector("span").textContent = exited ? "Replay" : "Simulate quit";
  }
  power.onclick = () => {
    privateTouch = true;
    quit(!stack.classList.contains("gone"));
  };
  function restoreTiles() {
    clearTimeout(autoSearch);
    if (!userSearched) {
      find.value = "Fuji";
      showExamples();
    }
    if (!userStyle) changeMode(false);
    if (!privateTouch) quit(false);
    if (!manualPreview) pp.classList.remove("bloom");
    if (!userQuick) pressQuick(2);
  }
  switcher.onclick = () => {
    theme.moving = !theme.moving;
    syncMotion();
    if (!theme.moving) {
      surface
        .getAnimations({ subtree: true })
        .filter((anim) => !anim.animationName)
        .forEach((a) => a.cancel());
      restoreTiles();
    } else all(".tile").forEach(scene);
  };
  reduced.addEventListener("change", (ev) => {
    theme.moving = !ev.matches;
    syncMotion();
    restoreTiles();
  });
  // Run each demonstration once on entry, and respect manual input.
  const fired = new WeakSet();
  function scene(tile) {
    if (!theme.moving || reduced.matches) return;
    const later = (fn, d) =>
      setTimeout(() => {
        if (theme.moving && !reduced.matches) fn();
      }, d);
    if (tile.classList.contains("access")) {
      const windowPanel = q(".access .miniwindow"),
        pointer = q(".access .fauxcursor");
      if (windowPanel.getAnimations().some((a) => a.playState === "running")) return;
      motion(
        windowPanel,
        [
          { opacity: 1, transform: "none" },
          { opacity: 0, transform: "translateY(8px) scale(.91)", offset: 0.16 },
          { opacity: 0, transform: "translateY(8px) scale(.91)", offset: 0.67 },
          { opacity: 1, transform: "scale(1.02)", offset: 0.9 },
          { opacity: 1, transform: "none" },
        ],
        1560,
        "ease-in-out",
      );
      motion(
        pointer,
        [
          { transform: "none" },
          { transform: "translate(-23px,30px)", offset: 0.48 },
          { transform: "none" },
        ],
        1950,
      );
      later(() => all(".access kbd").forEach(keypress), 688);
    } else if (tile.classList.contains("search-tile")) {
      const word = "Fuji";
      function run(i) {
        if (userSearched || !theme.moving) return;
        find.value = word.slice(0, i);
        showExamples();
        if (i < word.length) autoSearch = setTimeout(() => run(i + 1), 215);
      }
      later(() => run(0), 515);
    } else if (tile.classList.contains("preview")) {
      motion(
        q(".preview-pic .fauxcursor"),
        [{ transform: "translate(23px,14px)" }, { transform: "none" }],
        630,
      );
      later(() => {
        if (!manualPreview) pp.classList.add("bloom");
      }, 829);
      later(() => {
        if (!manualPreview && !pp.matches(":hover")) pp.classList.remove("bloom");
      }, 2390);
    } else if (tile.classList.contains("quick")) {
      [0, 1, 2].forEach((i) =>
        later(
          () => {
            if (!userQuick) pressQuick(i);
          },
          620 + i * 1100,
        ),
      );
    } else if (tile.classList.contains("colour")) {
      later(() => {
        if (!userStyle) changeMode(true);
      }, 850);
      later(() => {
        if (!userStyle) changeMode(false);
      }, 2660);
    } else if (tile.classList.contains("vault")) {
      later(() => {
        if (!privateTouch) quit(true);
      }, 1450);
      later(() => {
        if (!privateTouch) quit(false);
      }, 3630);
    }
  }
  const observer = new IntersectionObserver(
    (entries) =>
      entries.forEach((ent) => {
        if (ent.isIntersecting && !fired.has(ent.target)) {
          fired.add(ent.target);
          scene(ent.target);
          observer.unobserve(ent.target);
        }
      }),
    { threshold: 0.38 },
  );
  all(".tile").forEach((el) => observer.observe(el));
  q(".access .scene").onpointerenter = (ev) => {
    if (ev.pointerType !== "touch") scene(q(".access"));
  };
})();
