(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  let items = [], papers = [], areas = [], csrf = '', current = null, dirty = false, busy = false, pending = null, pollTimer, loadGeneration = 0;
  const el = (tag, text, cls = '') => { const node = document.createElement(tag); node.textContent = text; node.className = cls; return node; };
  const message = (id, text) => { $(id).textContent = text || ''; $(id).hidden = !text; };
  async function api(path, options = {}) {
    const response = await window.adminFetch(path, {cache: 'no-store', ...options}); const data = await response.json();
    if (!response.ok) throw new Error(data.error || '操作失败，请稍后重试。'); return data;
  }
  const selectedPaper = () => papers.find(p => p.id === $('paper_id').value);
  function changed() { dirty = true; message('notice', ''); $('save-state').textContent = '有未保存的修改'; }
  function renderList() {
    const query = $('news-search').value.trim().toLocaleLowerCase(), filter = $('news-filter').value;
    const visible = items.filter(n => [n.title, n.journal, n.category].join(' ').toLocaleLowerCase().includes(query) && (filter === 'all' || n.visible === (filter === 'visible')));
    $('news-count').textContent = items.length;
    $('list-status').textContent = `展示中 ${items.filter(n => n.visible).length} 条，共 ${items.length} 条`;
    $('news-list').replaceChildren();
    for (const item of visible) {
      const button = el('button', '', 'paper-list-button'); button.type = 'button'; button.setAttribute('aria-current', String(current?.id === item.id));
      button.append(el('h3', item.title), el('p', `${item.date} · ${item.category}`), el('span', item.visible ? '展示中' : item.hidden_reason || '已隐藏', `paper-list-label ${item.visible ? 'status-visible' : 'status-hidden'}`));
      button.addEventListener('click', () => switchTo(() => load(item.id))); $('news-list').append(button);
    }
    if (!visible.length) $('news-list').append(el('p', '没有匹配的新闻。', 'muted'));
  }
  function renderPaperOptions() {
    const selected = current?.paper_id || $('paper_id').value;
    $('paper_id').replaceChildren(new Option('请选择已保存的团队文章', ''));
    papers.filter(p => p.team_paper || p.id === selected).forEach(p => {
      const existing = items.find(n => n.paper_id === p.id && n.id !== current?.id);
      const option = new Option(`${p.title}${!p.team_paper ? '（非团队文章）' : existing ? '（已有新闻）' : ''}`, p.id);
      option.disabled = !!existing || (!p.team_paper && p.id !== current?.paper_id); $('paper_id').append(option);
    });
    $('paper_id').value = selected;
  }
  function updateView() {
    const publication = $('kind').value === 'publication', paper = selectedPaper();
    $('publication-fields').hidden = !publication; $('update-fields').hidden = publication;
    $('paper_id').required = publication; $('paper_id').disabled = !publication;
    ['title', 'date', 'category_key', 'body', 'href'].forEach(id => { $(id).disabled = publication; });
    $('title').required = $('date').required = !publication;
    $('kind').disabled = !!current;
    const ineligible = publication && !!paper && !paper.team_paper;
    $('published').disabled = ineligible;
    if (ineligible) $('published').checked = false;
    $('linked-paper').hidden = !paper;
    if (paper) {
      $('linked-title').textContent = paper.title;
      $('linked-authors').textContent = `第一作者：${paper.authors[0]?.name || '尚未填写'}`;
      $('linked-journal').textContent = paper.journal;
      $('linked-date').textContent = paper.online_date || '尚未填写';
      $('edit-paper').href = '/admin/?paper=' + encodeURIComponent(paper.id);
      const paperAreas = paper.areas || (paper.area ? [paper.area] : []);
      $('linked-labels').replaceChildren();
      areas.filter(area => paperAreas.includes(area.id)).forEach(area => { const label = el('span', area.label, 'area-label'); label.dataset.area = area.id; $('linked-labels').append(label); });
      if (paper.team_paper) $('linked-labels').append(el('span', '团队文章', 'team-label'));
    }
    let warning = '';
    if (publication && paper && !paper.team_paper) warning = '这篇论文不属于团队文章，只在成员个人介绍中展示。此新闻记录可以保留为隐藏状态。';
    else if (publication && paper && !paper.online_date) warning = '请先到论文管理中补充 online 日期，再展示这条发表动态。';
    else if (publication && !papers.some(p => p.team_paper)) warning = '请先在论文管理中添加并标记团队文章。';
    message('paper-warning', warning);
    $('paper_id').setCustomValidity(publication && paper && $('published').checked && !paper.online_date ? '请先补充关联论文的 online 日期。' : '');
    $('visibility-status').textContent = ineligible ? '非团队论文的发表动态不会出现在首页或新闻页。' : !$('published').checked ? '这条记录将保留在管理页，网站不展示。' : $('featured').checked ? '在新闻页展示，并按日期参与首页最新动态排序。' : '仅在新闻页展示，不进入首页最新动态。';
  }
  function fill(item = null) {
    current = item; $('news-form').reset();
    $('kind').value = item?.kind || 'publication';
    ['title','date','body','href'].forEach(id => { $(id).value = item?.[id] || ''; });
    $('category_key').value = item?.category_key || 'update';
    $('published').checked = item ? item.published && item.eligible : true;
    $('featured').checked = item?.featured ?? true;
    $('paper_id').value = item?.paper_id || ''; renderPaperOptions();
    $('editor-title').textContent = item ? '编辑新闻' : '新增新闻'; $('editing-state').textContent = item ? '已有记录' : '新记录';
    $('save').textContent = item ? '保存修改' : '保存新闻'; $('save-state').textContent = item ? '已载入新闻' : '准备保存';
    message('error', ''); message('notice', ''); dirty = false; updateView(); renderList();
  }
  async function load(id) {
    const generation = ++loadGeneration; busy = true; $('save').disabled = true;
    try {
      const [item, boot, news] = await Promise.all([api('/api/news/' + encodeURIComponent(id)), api('/api/bootstrap'), api('/api/news')]);
      if (generation !== loadGeneration) return;
      papers = boot.papers; areas = boot.areas; items = news.items; fill(item);
      if (matchMedia('(max-width:720px)').matches) $('editor-title').scrollIntoView({block:'start'});
    } catch (error) { message('error', error.message); }
    finally { busy = false; $('save').disabled = false; }
  }
  function switchTo(action) {
    if (busy) return;
    if (!dirty) { action(); return; }
    pending = action; $('discard-dialog').showModal(); $('keep-editing').focus();
  }
  function showPreview(status) {
    const labels = {idle:'预览待生成', building:'预览生成中…', ready:'预览已更新', error:'预览生成失败'};
    $('preview-status').textContent = labels[status.state] || '连接中'; $('preview-status').dataset.state = status.state;
    $('build-error').hidden = status.state !== 'error'; $('build-log').textContent = status.message || ''; $('rebuild').disabled = status.state === 'building';
    clearTimeout(pollTimer); if (['idle','building'].includes(status.state)) pollTimer = setTimeout(pollPreview, 1000);
  }
  async function pollPreview() { try { showPreview(await api('/api/status')); } catch (_) { $('preview-status').textContent = '服务连接中断'; $('rebuild').disabled = false; } }
  $('news-form').addEventListener('input', changed);
  $('news-form').addEventListener('change', updateView);
  $('news-search').addEventListener('input', renderList); $('news-filter').addEventListener('change', renderList);
  $('new-news').addEventListener('click', () => switchTo(() => fill()));
  $('keep-editing').addEventListener('click', () => { pending = null; $('discard-dialog').close(); });
  $('discard-changes').addEventListener('click', () => { const action = pending; pending = null; $('discard-dialog').close(); action?.(); });
  $('discard-dialog').addEventListener('cancel', () => { pending = null; });
  $('news-form').addEventListener('submit', async event => {
    event.preventDefault(); if (busy) return;
    const record = {id:current?.id, revision:current?.revision, published:$('published').checked, featured:$('featured').checked};
    ['kind','paper_id','title','date','body','href','category_key'].forEach(id => { record[id] = $(id).value; });
    busy = true; $('save').disabled = true; $('save-state').textContent = '正在保存…'; message('error','');
    $('news-form').querySelectorAll('fieldset').forEach(field => field.disabled = true);
    try {
      const result = await api('/api/news', {method:'POST',headers:{'Content-Type':'application/json','X-CSRF-Token':csrf},body:JSON.stringify(record)});
      items = (await api('/api/news')).items; fill(result.item);
      message('notice', `新闻已保存${result.item.visible ? '，网站预览正在更新。' : '为隐藏状态，网站不展示。'}`); $('save-state').textContent = '已保存到仓库'; await pollPreview();
    } catch (error) { message('error', error.message); $('error').focus(); $('save-state').textContent = '未保存，请检查提示'; }
    finally { busy = false; $('news-form').querySelectorAll('fieldset').forEach(field => field.disabled = false); $('save').disabled = false; updateView(); }
  });
  $('rebuild').addEventListener('click', async () => { $('rebuild').disabled = true; try { const result = await api('/api/rebuild', {method:'POST',headers:{'X-CSRF-Token':csrf}}); await pollPreview(); } catch (error) { message('error',error.message); $('rebuild').disabled = false; } });
  window.adminHasUnsavedChanges = () => dirty || busy;
  window.addEventListener('beforeunload', event => { if ((dirty || busy) && !window.adminLeaving) { event.preventDefault(); event.returnValue = ''; } });
  async function start() {
    try { const [boot, news] = await Promise.all([api('/api/bootstrap'), api('/api/news')]); papers = boot.papers; areas = boot.areas; csrf = boot.csrf; items = news.items; $('site-link').href = boot.baseurl.replace(/\/$/,'') + '/news/'; fill(); $('save').disabled = false; showPreview(boot.preview); }
    catch (error) { message('error', '无法连接新闻管理服务：' + error.message); }
  }
  start();
})();
