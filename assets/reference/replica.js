/* ACEM public-page reproduction. All interactions run locally; no original app,
   administration, analytics, authentication or write endpoints are invoked. */
(() => {
  'use strict';
  const body = document.body;
  const route = body.dataset.referenceRoute;
  const lang = body.dataset.language || 'zh';
  const zh = lang === 'zh';
  const base = body.dataset.baseurl || '';
  const main = document.querySelector('main');
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const areas = ['lux-research-air-components', 'lux-research-greenhouse-gases', 'lux-research-climate-chemistry-ecosystem', 'lux-research-model-development'];
  const viewCache = new Map([[route, main.innerHTML]]);
  let view = route;
  let scope;
  let cleanups = [];
  let generation = 0;
  let dataPromise;
  let paperCardsPromise;
  const data = () => dataPromise ||= fetch(`${base}/assets/reference/data.json`).then(r => {
    if (!r.ok) throw new Error('Data could not be loaded');
    return r.json();
  });
  const paperCards = () => paperCardsPromise ||= fetch(`${base}/assets/reference/papers-${lang}.json`).then(r => {
    if (!r.ok) throw new Error('Paper details could not be loaded');
    return r.json();
  });
  const localized = (item, key) => (zh && item[`${key}_zh`]) || item[key] || '';
  const escape = (value) => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const listen = (el, type, callback, options = {}) => el?.addEventListener(type, callback, {...options, signal: scope.signal});

  document.querySelectorAll('[data-nav-route]').forEach(link => {
    const active = link.dataset.navRoute === route;
    link.classList.toggle('active', active);
    if (active) link.setAttribute('aria-current', 'page');
  });
  document.querySelectorAll('[data-language-toggle]').forEach(button => {
    button.addEventListener('click', () => {
      const path = location.pathname.slice(base.length).replace(/^\/en(?=\/)/, '');
      location.assign(`${base}${zh ? '/en' : ''}${path}${location.search}${location.hash}`);
    });
  });
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape') document.querySelectorAll('details[open]').forEach(el => { el.open = false; });
  });

  async function loadView(key, query = null) {
    const request = ++generation;
    try {
      if (!viewCache.has(key)) {
        const response = await fetch(`${base}/assets/reference/views/${key}-${lang}.html`);
        if (!response.ok) throw new Error('View could not be loaded');
        viewCache.set(key, await response.text());
      }
      if (request !== generation) return;
      scope?.abort();
      cleanups.forEach(fn => fn()); cleanups = [];
      view = key;
      main.innerHTML = viewCache.get(key);
      if (query !== null) history.replaceState(null, '', `${location.pathname}${query ? `?${query}` : ''}`);
      initialize();
    } catch (error) {
      if (request !== generation) return;
      const message = document.createElement('p');
      message.className = 'replica-load-error';
      message.setAttribute('role', 'alert');
      message.textContent = zh ? '页面内容未能加载，请刷新后重试。' : 'Unable to load this view. Please refresh and try again.';
      main.prepend(message);
    }
  }

  function carousel(shell, prefix, interval) {
    const track = shell.querySelector(`.${prefix}-list`);
    const items = [...track.children];
    const dots = [...shell.querySelectorAll(`.${prefix}-dot`)];
    let index = 0, hovered = false, onscreen = false;
    const sync = (next) => {
      index = (next + items.length) % items.length;
      shell.dataset.activeIndex = index;
      dots.forEach((dot, i) => {
        dot.classList.toggle(`${prefix}-dot-active`, i === index);
        dot.setAttribute('aria-label', `${zh ? '切换到第' : 'Show slide '}${i + 1}${zh ? '项' : ''}`);
        dot.setAttribute('aria-pressed', String(i === index));
      });
    };
    const go = (next) => {
      sync(next);
      track.scrollTo({left: items[index].offsetLeft - items[0].offsetLeft, behavior: reduced.matches ? 'instant' : 'smooth'});
    };
    sync(0); track.scrollLeft = 0;
    listen(shell.querySelector(`.${prefix}-arrow-prev`), 'click', () => go(index - 1));
    listen(shell.querySelector(`.${prefix}-arrow-next`), 'click', () => go(index + 1));
    dots.forEach((dot, i) => listen(dot, 'click', () => go(i)));
    listen(track, 'scroll', () => {
      const step = items[1] ? items[1].offsetLeft - items[0].offsetLeft : track.clientWidth;
      if (step) sync(Math.round(track.scrollLeft / step));
    }, {passive:true});
    listen(shell, 'mouseenter', () => { hovered = true; });
    listen(shell, 'mouseleave', () => { hovered = false; });
    listen(shell, 'keydown', event => {
      if (event.key === 'ArrowRight' || event.key === 'ArrowLeft') {
        event.preventDefault(); go(index + (event.key === 'ArrowRight' ? 1 : -1));
      }
    });
    const observer = new IntersectionObserver(entries => { onscreen = entries[0].isIntersecting; });
    observer.observe(shell); cleanups.push(() => observer.disconnect());
    const timer = setInterval(() => {
      if (onscreen && !hovered && !shell.contains(document.activeElement) && !document.hidden && !reduced.matches) go(index + 1);
    }, interval);
    cleanups.push(() => clearInterval(timer));
  }

  function initResearchCards() {
    const list = main.querySelector('.home-research-question-list');
    if (!list) return;
    const slots = [...list.querySelectorAll('.home-research-card-slot')];
    const mobile = window.matchMedia('(max-width: 760px)');
    const layout = () => {
      list.classList.toggle('home-research-overlay-capable', !mobile.matches);
      list.classList.toggle('home-research-inline-capable', mobile.matches);
    };
    layout(); listen(mobile, 'change', layout);
    const activate = (active) => {
      list.classList.toggle('has-active-card', Boolean(active));
      slots.forEach(slot => {
        const expanded = slot === active;
        slot.classList.toggle('is-active', expanded);
        slot.querySelector('.home-research-question-card').classList.toggle('is-expanded', expanded);
        slot.querySelector('button').setAttribute('aria-expanded', String(expanded));
        slot.querySelector('.home-research-default-topics').setAttribute('aria-hidden', String(expanded));
        slot.querySelector('.home-research-expanded-content').setAttribute('aria-hidden', String(!expanded));
      });
    };
    slots.forEach(slot => {
      listen(slot.querySelector('button'), 'click', () => activate(slot.classList.contains('is-active') ? null : slot));
      listen(slot, 'mouseenter', () => { if (!mobile.matches) activate(slot); });
      listen(slot, 'mouseleave', () => { if (!mobile.matches) activate(null); });
    });
    listen(document, 'keydown', event => { if (event.key === 'Escape') activate(null); });
  }

  function initTabs() {
    [...main.querySelectorAll('.research-anchor-link')].forEach((button, i) => {
      listen(button, 'click', () => loadView(i ? `research-${i}` : 'research', `area=${areas[i]}`));
    });
    if (route === 'research') {
      const active = [...main.querySelectorAll('.research-anchor-link')].findIndex(b => b.classList.contains('is-active'));
      const others = areas.map((_, i) => i).filter(i => i !== active);
      [...main.querySelectorAll('.research-explore-card')].forEach((button, i) => {
        listen(button, 'click', () => loadView(others[i] ? `research-${others[i]}` : 'research', `area=${areas[others[i]]}`));
      });
    }
    [...main.querySelectorAll('.team-tabs button')].forEach((button, i) => {
      listen(button, 'click', () => loadView(i ? `team-${i}` : 'team', `group=${['current','alumni','lab-life'][i]}`));
    });
    [...main.querySelectorAll('.paper-tabs-inner button')].forEach((button, i) => {
      listen(button, 'click', () => loadView(i ? `outputs-${i}` : 'outputs', `view=${['featured','all','statistics','projects','books'][i]}`));
    });
    [...main.querySelectorAll('.outputs-mode-tabs-inner button')].forEach((button, i) => {
      listen(button, 'click', () => loadView(i ? 'outputs-explore' : 'outputs', i ? 'mode=explore' : ''));
    });
    [...main.querySelectorAll('.outputs-count-item')].forEach((button, i) => {
      listen(button, 'click', () => loadView(['outputs-1','outputs-3','outputs-4'][i], `view=${['all','projects','books'][i]}`));
    });
    if (view === 'outputs-explore') {
      [...main.querySelectorAll('.research-explore-card')].forEach((button, i) => {
        listen(button, 'click', () => loadView('outputs-1', `view=all&area=${areas[i]}`));
      });
    }
  }

  async function initOutputs() {
    const list = main.querySelector('.publication-compact-list');
    // The shared search form stays on the current statistics/grants/books tab.
    if (!list) listen(main.querySelector('.outputs-classic-search'), 'submit', event => event.preventDefault());
    if (!list) return;
    const ownScope = scope;
    let payload;
    try { payload = await data(); } catch { return; }
    if (ownScope.signal.aborted) return;
    let page = 1, details = false, cards = null;
    const perPage = 10;
    const isAll = view === 'outputs-1';
    const search = main.querySelector('.outputs-classic-search-input');
    const selects = [...main.querySelectorAll('.output-filter-space select')];
    const checks = [...main.querySelectorAll('.output-filter-space input[type=checkbox]')];
    let pagination = main.querySelector('.public-pagination');
    const toolbar = main.querySelector('.publication-view-toolbar');
    const requestedArea = new URLSearchParams(location.search).get('area');
    const requestedTheme = new URLSearchParams(location.search).get('theme');
    const theme = payload.directions.flatMap(d => d.subthemes || []).find(t => t.slug === requestedTheme);
    if (selects[2] && areas.includes(requestedArea)) selects[2].value = requestedArea;
    if (search) search.value = new URLSearchParams(location.search).get('q') || '';
    const render = () => {
      const terms = (search?.value || '').toLocaleLowerCase().trim().split(/\s+/).filter(Boolean);
      let papers = payload.papers.filter(p => isAll || p.featured);
      papers = papers.filter(p => {
        const haystack = `${p.title} ${p.title_zh} ${p.authors} ${p.journal} ${p.date}`.toLocaleLowerCase();
        return terms.every(term => haystack.includes(term)) &&
          (!checks[0]?.checked || p.featured) &&
          (!checks[1]?.checked || p.badges?.includes('team')) &&
          (!theme || theme.paper_ids.includes(p.id)) &&
          (!selects[1] || selects[1].value === 'All' || p.date.startsWith(selects[1].value)) &&
          (!selects[2] || selects[2].value === 'All' || p.direction === selects[2].value);
      });
      papers.sort((a,b) => (selects[0]?.value === 'oldest' ? 1 : -1) * a.date.localeCompare(b.date));
      const pages = Math.max(1, Math.ceil(papers.length/perPage));
      page = Math.max(1,Math.min(page,pages));
      toolbar.querySelector('span').textContent = `${papers.length} ${zh ? '项结果' : 'results'}`;
      list.className = details ? (isAll ? 'list paper-list paper-list-bibliography paper-card-list' : 'paper-feature-list paper-list-featured paper-card-list') : 'publication-compact-list';
      list.innerHTML = papers.slice((page-1)*perPage,page*perPage).map(p => details && cards?.[p.id] ? cards[p.id] : `<article class="publication-compact-row"><time>${escape(p.date.slice(0,4))}</time><div><h3>${p.link || p.doi ? `<a href="${escape(p.link || `https://doi.org/${p.doi}`)}" target="_blank" rel="noopener noreferrer">${escape(localized(p,'title'))}</a>` : escape(localized(p,'title'))}</h3><p>${escape(localized(p,'authors'))} · <em>${escape(localized(p,'journal'))}</em></p></div>${p.featured ? `<span class="publication-compact-badge">${zh ? '精选' : 'Featured'}</span>` : ''}</article>`).join('') || `<p class="replica-empty" role="status">${zh ? '没有找到匹配的论文，请调整筛选条件。' : 'No matching papers. Try another search or filter.'}</p>`;
      if (!pagination) {
        pagination = document.createElement('div'); pagination.className = 'public-pagination';
        list.after(pagination);
      }
      pagination.hidden = pages <= 1;
      pagination.innerHTML = `<button type="button" aria-label="${zh?'上一页':'Previous page'}" ${page===1?'disabled':''}>←</button><span>${zh?`第 ${page} 页，共 ${pages} 页`:`Page ${page} of ${pages}`}</span><button type="button" aria-label="${zh?'下一页':'Next page'}" ${page===pages?'disabled':''}>→</button>`;
      const buttons = pagination.querySelectorAll('button');
      buttons[0].onclick=()=>{page--;render();};buttons[1].onclick=()=>{page++;render();};
    };
    listen(main.querySelector('.outputs-classic-search'), 'submit', event => {event.preventDefault();page=1;render();});
    listen(search, 'input', () => {page=1;render();});
    [...selects,...checks].forEach(el=>listen(el,'change',()=>{page=1;render();}));
    listen(main.querySelector('.publication-detail-toggle'), 'click', async event => {
      const button=event.currentTarget;
      button.disabled=true;
      try { cards ||= (await paperCards())[isAll ? 'all' : 'featured']; } catch { button.disabled=false;return; }
      if(ownScope.signal.aborted)return;
      button.disabled=false;
      details=!details;button.setAttribute('aria-pressed',String(details));
      button.innerHTML=`${zh?(details?'收起详细信息':'查看详细信息'):(details?'Hide details':'View details')}<span>${details?'−':'+'}</span>`;
      render();
    });
    // Keep the captured initial ordering until the visitor interacts, unless a query requires a filter.
    if(requestedArea || search?.value) render();
    if(pagination) {
      const buttons=pagination.querySelectorAll('button');
      listen(buttons[0],'click',()=>{page--;render();});listen(buttons[1],'click',()=>{page++;render();});
    }
  }

  async function initNews() {
    const filter = main.querySelector('.news-year-filter');
    if (!filter) return;
    const ownScope = scope;
    let payload;
    try { payload = await data(); } catch { return; }
    if (ownScope.signal.aborted) return;
    const cards = [...main.querySelectorAll('.news-card')];
    const featuredTitles = new Set(payload.news.filter(item => item.featured).map(item => localized(item, 'title').trim()));
    let selectedYear = 'All', featured = false;
    const apply = () => cards.forEach(card => {
      const date=card.querySelector('.news-date')?.textContent || '';
      const title=card.querySelector('h3')?.textContent.trim() || '';
      card.hidden=(selectedYear!=='All'&&!date.includes(selectedYear)) || (featured && !featuredTitles.has(title));
    });
    filter.querySelectorAll('details').forEach((details,index) => {
      details.querySelectorAll('button').forEach(option => listen(option,'click',()=>{
        details.querySelectorAll('button').forEach(b=>{b.setAttribute('aria-selected',String(b===option));b.classList.toggle('public-filter-option-selected',b===option);});
        details.querySelector('.public-filter-trigger-text').textContent=option.textContent;
        if(index===0) selectedYear=option.textContent.trim();
        details.open=false;apply();
      }));
    });
    listen(filter.querySelector('[role=checkbox]'),'click',event=>{
      featured=!featured;event.currentTarget.setAttribute('aria-checked',String(featured));
      event.currentTarget.classList.toggle('public-filter-toggle-active',featured);apply();
    });
  }

  function initialize() {
    scope = new AbortController();
    main.querySelectorAll('.custom-image-carousel-shell').forEach(el=>carousel(el,'custom-image-carousel',6000));
    main.querySelectorAll('.news-carousel-shell').forEach(el=>carousel(el,'news-carousel',6000));
    main.querySelectorAll('.people-avatar-carousel').forEach(shell=>{
      const track=shell.querySelector('.people-avatar-track');
      listen(shell.querySelector('.people-avatar-arrow-prev'),'click',()=>track.scrollBy({left:-track.clientWidth*.8,behavior:reduced.matches?'instant':'smooth'}));
      listen(shell.querySelector('.people-avatar-arrow-next'),'click',()=>track.scrollBy({left:track.clientWidth*.8,behavior:reduced.matches?'instant':'smooth'}));
    });
    initResearchCards();initTabs();initOutputs();initNews();
    // The reference has no public downloads; keep this button on the public library.
    listen(main.querySelector('.resource-advanced-button'),'click',()=>{
      const empty=main.querySelector('.resource-empty-state');
      empty?.setAttribute('tabindex','-1');empty?.focus();
    });
  }
  initialize();
  const params = new URLSearchParams(location.search);
  if(route==='research'&&areas.includes(params.get('area'))){const i=areas.indexOf(params.get('area'));if(i)loadView(`research-${i}`);}
  if(route==='team'){const i=['current','alumni','lab-life'].indexOf(params.get('group'));if(i>0)loadView(`team-${i}`);}
  if(route==='outputs'){
    if(params.get('mode')==='explore'&&!params.has('area'))loadView('outputs-explore');
    else if(params.has('area'))loadView('outputs-1');
    else {const i=['featured','all','statistics','projects','books'].indexOf(params.get('view'));if(i>0)loadView(`outputs-${i}`);}
  }
})();
