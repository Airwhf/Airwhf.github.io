/* Local interactions for the CUIT Atmospheric Remote Sensing and Chemical Modeling group. */
(() => {
  'use strict';
  const body = document.body;
  const route = body.dataset.referenceRoute;
  const lang = body.dataset.language || 'zh';
  const zh = lang === 'zh';
  const base = body.dataset.baseurl || '';
  const main = document.querySelector('main');
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const areas = JSON.parse(body.dataset.areas || '[]');
  const viewCache = new Map([[route, main.innerHTML]]);
  let view = route;
  let scope;
  let cleanups = [];
  let generation = 0;
  let dataPromise;
  let paperCardsPromise;
  const data = () => dataPromise ||= fetch(`${base}/assets/group/data.json`).then(r => {
    if (!r.ok) throw new Error('Data could not be loaded');
    return r.json();
  });
  const paperCards = () => paperCardsPromise ||= fetch(`${base}/assets/group/papers-${lang}.json`).then(r => {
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
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape') document.querySelectorAll('details[open]').forEach(el => {
      if (el.contains(document.activeElement)) el.querySelector('summary')?.focus();
      el.open = false;
    });
  });

  async function loadView(key, query = null) {
    const request = ++generation;
    const focused = document.activeElement;
    const focusGroup = ['.research-anchor-nav', '.paper-tabs-inner', '.outputs-mode-tabs-inner', '.outputs-count-grid']
      .find(selector => focused?.closest(selector));
    const focusIndex = focusGroup ? [...main.querySelectorAll(`${focusGroup} button`)].indexOf(focused) : -1;
    try {
      if (!viewCache.has(key)) {
        const response = await fetch(`${base}/assets/group/views/${key}-${lang}.html`);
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
      if (focusIndex >= 0) main.querySelectorAll(`${focusGroup} button`)[focusIndex]?.focus({preventScroll: true});
    } catch (error) {
      if (request !== generation) return;
      const message = document.createElement('p');
      message.className = 'replica-load-error';
      message.setAttribute('role', 'alert');
      message.textContent = zh ? '页面内容未能加载，请刷新后重试。' : 'Unable to load this view. Please refresh and try again.';
      main.prepend(message);
    }
  }

  function carousel(shell, prefix) {
    const track = shell.querySelector(`.${prefix}-list`);
    const items = [...track.children];
    const dots = [...shell.querySelectorAll(`.${prefix}-dot`)];
    let index = 0;
    const sync = (next) => {
      index = (next + items.length) % items.length;
      shell.dataset.activeIndex = index;
      items.forEach((item, i) => {
        item.inert = i !== index;
        item.setAttribute('aria-hidden', String(i !== index));
      });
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
    listen(shell, 'keydown', event => {
      if (event.key === 'ArrowRight' || event.key === 'ArrowLeft') {
        event.preventDefault(); go(index + (['ArrowRight', 'ArrowDown'].includes(event.key) ? 1 : -1));
      }
    });
  }

  function initTabs() {
    main.querySelectorAll('[role="tablist"]').forEach(tablist => {
      listen(tablist, 'keydown', event => {
        if (!['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Home', 'End'].includes(event.key)) return;
        const tabs = [...tablist.querySelectorAll('button[role="tab"]')];
        const index = tabs.indexOf(document.activeElement);
        if (index < 0) return;
        event.preventDefault();
        const next = event.key === 'Home' ? 0 : event.key === 'End' ? tabs.length - 1 :
          (index + (['ArrowRight', 'ArrowDown'].includes(event.key) ? 1 : -1) + tabs.length) % tabs.length;
        tabs[next].focus();
        tabs[next].click();
      });
    });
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
      listen(button, 'click', () => loadView(i ? `outputs-${i}` : 'outputs', `view=${['featured','all','statistics','projects','software'][i]}`));
    });
    [...main.querySelectorAll('.outputs-mode-tabs-inner button')].forEach((button, i) => {
      listen(button, 'click', () => loadView(i ? 'outputs-explore' : 'outputs', i ? 'mode=explore' : ''));
    });
    [...main.querySelectorAll('.outputs-count-item')].forEach((button, i) => {
      listen(button, 'click', () => loadView(['outputs-1','outputs-3','outputs-4'][i], `view=${['all','projects','software'][i]}`));
    });
    if (view === 'outputs-explore') {
      [...main.querySelectorAll('.research-explore-card')].forEach((button, i) => {
        listen(button, 'click', () => loadView('outputs-1', `view=all&area=${areas[i]}`));
      });
    }
  }

  async function initOutputs() {
    if (route !== 'outputs') return;
    const list = main.querySelector('.publication-compact-list');
    // Keep search submissions on the current statistics, projects or tools tab.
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
    if (selects[2] && payload.paper_directions.some(d => d.id === requestedArea)) selects[2].value = requestedArea;
    if (search) search.value = new URLSearchParams(location.search).get('q') || '';
    const paperTopic = paper => {
      const ids = paper.directions || [paper.direction];
      const topic = payload.paper_directions.filter(d => ids.includes(d.id)).map(area => {
        const label = area.label[lang];
        return `<a class="publication-topic" data-area="${escape(area.id)}" href="${base}${zh ? '' : '/en'}/outputs/?view=all&amp;area=${encodeURIComponent(area.id)}" aria-label="${escape(zh ? `查看${label}论文` : `View papers: ${label}`)}">${escape(label)}</a>`;
      }).join('');
      const team = paper.team_paper === true ? `<span class="publication-team-badge">${zh ? '团队文章' : 'Team paper'}</span>` : '';
      return `<div class="publication-labels">${topic}${team}</div>`;
    };
    const render = () => {
      const terms = (search?.value || '').toLocaleLowerCase().trim().split(/\s+/).filter(Boolean);
      let papers = payload.papers.filter(p => p.team_paper === true && (isAll || p.featured));
      papers = papers.filter(p => {
        const haystack = `${p.title} ${p.title_zh} ${p.authors} ${p.search_names || ""} ${p.journal} ${p.date}`.toLocaleLowerCase();
        return terms.every(term => haystack.includes(term)) &&
          (!checks[0]?.checked || p.featured) &&
          (!theme || theme.paper_ids.includes(p.id)) &&
          (!selects[1] || selects[1].value === 'All' || p.date.startsWith(selects[1].value)) &&
          (!selects[2] || selects[2].value === 'All' || (p.directions || [p.direction]).includes(selects[2].value));
      });
      papers.sort((a,b) => (selects[0]?.value === 'oldest' ? 1 : -1) * a.date.localeCompare(b.date));
      const pages = Math.max(1, Math.ceil(papers.length/perPage));
      page = Math.max(1,Math.min(page,pages));
      toolbar.querySelector('span').textContent = `${papers.length} ${zh ? '项结果' : 'results'}`;
      list.className = details ? (isAll ? 'list paper-list paper-list-bibliography paper-card-list' : 'paper-feature-list paper-list-featured paper-card-list') : 'publication-compact-list';
      list.innerHTML = papers.slice((page-1)*perPage,page*perPage).map(p => details && cards?.[p.id] ? cards[p.id] : `<article class="publication-compact-row"><time>${escape(p.date.slice(0,4))}</time><div><h3>${p.link || p.doi ? `<a href="${escape(p.link || `https://doi.org/${p.doi}`)}" target="_blank" rel="noopener noreferrer">${escape(p.title)}</a>` : escape(localized(p,'title'))}</h3><p>${escape(localized(p,'authors'))} · <em>${escape(localized(p,'journal'))}</em></p></div>${paperTopic(p)}</article>`).join('') || `<p class="replica-empty" role="status">${zh ? '没有找到匹配的论文，请调整筛选条件。' : 'No matching papers. Try another search or filter.'}</p>`;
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
    render();
  }

  function initNews() {
    const select = main.querySelector('.news-year-filter select');
    if (!select) return;
    listen(select, 'change', () => {
      main.querySelectorAll('.news-year-group').forEach(group => {
        group.hidden = select.value !== 'All' && group.dataset.year !== select.value;
      });
    });
  }

  function initialize() {
    scope = new AbortController();
    main.querySelectorAll('.custom-image-carousel-shell').forEach(el=>carousel(el,'custom-image-carousel'));
    main.querySelectorAll('.people-avatar-carousel').forEach(shell=>{
      const track=shell.querySelector('.people-avatar-track');
      listen(shell.querySelector('.people-avatar-arrow-prev'),'click',()=>track.scrollBy({left:-track.clientWidth*.8,behavior:reduced.matches?'instant':'smooth'}));
      listen(shell.querySelector('.people-avatar-arrow-next'),'click',()=>track.scrollBy({left:track.clientWidth*.8,behavior:reduced.matches?'instant':'smooth'}));
    });
    initTabs();initOutputs();initNews();
  }
  initialize();
  const params = new URLSearchParams(location.search);
  if(route==='research'&&areas.includes(params.get('area'))){const i=areas.indexOf(params.get('area'));if(i)loadView(`research-${i}`);}
  if(route==='outputs'){
    if(params.get('mode')==='explore'&&!params.has('area'))loadView('outputs-explore');
    else if(params.has('area'))loadView('outputs-1');
    else {const i=['featured','all','statistics','projects','software'].indexOf(params.get('view'));if(i>0)loadView(`outputs-${i}`);}
  }
})();
