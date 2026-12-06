(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  let papers = [], csrf = '', base = '', today = '', current = null, dirty = false, busy = false, pendingSwitch = null, pollTimer;
  let doiController = null, doiGeneration = 0, doiLoading = false, doiResult = null;
  const manualFields = new Set();
  let pdfController = null, pdfGeneration = 0, pdfLoading = false;
  // The bootstrap response supplies the same member aliases used by the server.
  let teamMode = 'auto', teamNames = new Set();
  let correspondingManual = {}, autoCorresponding = new Set();
  let onlineSource = '', onlineEvidence = '', pendingOnline = null, newsRequested = true;
  const authorKey = name => name.normalize('NFKC').toLocaleLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
  function updateSaveButton() { $('save').disabled = busy || doiLoading || pdfLoading; }
  function updateTeam() {
    const matches = authorValues().filter((author, index) => teamNames.has(authorKey(author.name)) && (index === 0 || author.corresponding));
    if (teamMode === 'auto') $('team_paper').checked = matches.length > 0;
    $('team-status').textContent = teamMode === 'manual' ? '当前为手动设置；自动识别不会覆盖你的选择。' : matches.length ? `自动判断：${matches.map(a => a.name).join('、')} 为第一作者或通讯作者。` : '自动判断：当前作者信息尚不满足团队文章条件；也可手动设置。';
    $('team-auto').hidden = teamMode !== 'manual';
    updateNews();
  }
  function renderOnlineStatus() {
    const sourceLabels = {crossref: 'DOI online 元数据', pdf: 'PDF 在线发表说明', manual: '手动填写', 'existing-news': '已有 online 发表记录'};
    $('online-status').textContent = $('online_date').value ? `日期来源：${sourceLabels[onlineSource] || '已填写日期'}${onlineEvidence ? '；' + onlineEvidence : ''}` : '尚未确认 online 日期，请查询 DOI、上传 PDF 或手动补充。';
  }
  function clearOnlineConflict() {
    pendingOnline = null; $('online-conflict').hidden = true; $('online_date').setCustomValidity('');
  }
  function setOnlineCandidate(date, source, evidence = '') {
    if (!date || manualFields.has('online_date')) return;
    if ($('online_date').value && $('online_date').value !== date) {
      pendingOnline = {date, source, evidence}; $('online-conflict').hidden = false;
      $('online-conflict-text').textContent = `新识别的 online 日期为 ${date}，当前日期为 ${$('online_date').value}，请选择采用哪一个。`;
      $('online_date').setCustomValidity('online 日期存在差异，请选择日期或手动核对。'); return;
    }
    $('online_date').value = date; if (!$('date').value && !manualFields.has('date')) $('date').value = date; onlineSource = source; onlineEvidence = evidence; clearOnlineConflict(); renderOnlineStatus();
  }
  const emptyAuthor = () => ({name: '', corresponding: false});
  function element(tag, className, value) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (value != null) node.textContent = value;
    return node;
  }
  async function api(path, options = {}) {
    const response = await window.adminFetch(path, {cache: 'no-store', ...options});
    const result = await response.json();
    if (!response.ok) throw new Error(result.error || '操作失败，请稍后重试。');
    return result;
  }
  function message(id, value) { $(id).textContent = value || ''; $(id).hidden = !value; }
  function changed() { dirty = true; $('save-state').textContent = '有未保存的修改'; message('notice', ''); }
  function authorValues() {
    return [...$('authors').children].map(row => ({name: row.querySelector('input[type=text]').value.trim(), corresponding: row.querySelector('input[type=checkbox]').checked}));
  }
  function renderAuthors(authors) {
    $('authors').replaceChildren();
    authors.forEach((author, index) => {
      const row = element('div', 'author-row');
      row.append(element('span', 'author-number', String(index + 1).padStart(2, '0')));
      const name = element('input'); name.type = 'text'; name.value = author.name; name.required = true; name.maxLength = 150; name.placeholder = '作者姓名'; name.setAttribute('aria-label', `第 ${index + 1} 位作者姓名`); row.append(name);
      const label = element('label', 'author-corresponding');
      const check = element('input'); check.type = 'checkbox'; check.checked = author.corresponding; check.setAttribute('aria-label', `第 ${index + 1} 位作者为通讯作者`);
      label.append(check, document.createTextNode('通讯作者')); row.append(label);
      const actions = element('div', 'author-actions');
      [['↑', '上移', -1], ['↓', '下移', 1], ['×', '删除', 0]].forEach(([symbol, text, offset]) => {
        const button = element('button', 'icon-button', symbol); button.type = 'button'; button.title = `${text}第 ${index + 1} 位作者`; button.setAttribute('aria-label', button.title);
        button.disabled = offset === -1 && index === 0 || offset === 1 && index === authors.length - 1 || offset === 0 && authors.length === 1;
        button.addEventListener('click', () => {
          const values = authorValues();
          if (offset) [values[index], values[index + offset]] = [values[index + offset], values[index]]; else values.splice(index, 1);
          manualFields.add('authors'); renderAuthors(values); changed(); $('authors').children[Math.min(index + offset, values.length - 1)].querySelector('input').focus();
        }); actions.append(button);
      }); row.append(actions); $('authors').append(row);
    });
    updateTeam();
  }
  const selectedAreas = () => [...$('areas').querySelectorAll('input:checked')].map(input => input.value);
  function validateAreas() {
    $('areas').querySelector('input')?.setCustomValidity(selectedAreas().length ? '' : '请至少选择一个研究方向标签。');
  }
  function updateNews() {
    const team = $('team_paper').checked;
    $('publish_news').disabled = !team || !!current?.has_news;
    $('publish_news').checked = team && (newsRequested || !!current?.has_news);
    $('online_date').required = $('publish_news').checked;
    $('news-hint').textContent = !team ? '非团队文章不生成公开发表动态；已有动态会自动隐藏。' : current?.has_news ? '已有发表动态会同步更新，可在新闻管理中设置显示或隐藏。' : '保存时同步文章信息及标签，新闻日期采用 online 日期。';
  }
  function renderList() {
    const query = $('paper-search').value.trim().toLocaleLowerCase();
    const visible = papers.filter(p => [p.title, p.journal, ...p.authors.map(a => a.name)].join(' ').toLocaleLowerCase().includes(query));
    $('paper-count').textContent = papers.length;
    $('list-status').textContent = query ? `找到 ${visible.length} 篇论文` : `共 ${papers.length} 篇，按发表日期排列`;
    $('paper-list').replaceChildren();
    visible.forEach(paper => {
      const button = element('button', 'paper-list-button'); button.type = 'button'; button.setAttribute('aria-current', String(paper.id === current?.id));
      button.append(element('h3', '', paper.title), element('p', '', `${paper.date} · ${paper.journal}`));
      if (paper.team_paper) button.append(element('span', 'paper-list-label', '团队文章'));
      button.addEventListener('click', () => switchTo(() => loadPaper(paper.id))); $('paper-list').append(button);
    });
    if (!visible.length) $('paper-list').append(element('p', 'muted', '没有匹配的论文。'));
  }
  function fill(paper) {
    cancelDoi(); cancelPdf(); manualFields.clear();
    current = paper.id ? paper : null;
    correspondingManual = {...(paper.corresponding_manual || {})};
    autoCorresponding = new Set((paper.authors || []).filter(a => a.corresponding && !(authorKey(a.name) in correspondingManual)).map(a => authorKey(a.name)));
    teamMode = paper.team_paper_mode || (paper.id ? 'manual' : 'auto');
    onlineSource = paper.online_date_source || ''; onlineEvidence = paper.online_date_evidence || '';
    if (current) {
      ['title','journal','date','language'].forEach(key => { if (paper[key]) manualFields.add(key); });
      if (onlineSource === 'manual') manualFields.add('online_date');
      if (paper.authors?.some(author => author.name)) manualFields.add('authors');
    }
    $('paper-form').reset(); $('pdf').setCustomValidity('');
    ['title','journal','date','url','language','code_url','online_date'].forEach(key => $(key).value = paper[key] || '');
    const paperAreas = paper.areas || (paper.area ? [paper.area] : []);
    $('areas').querySelectorAll('input').forEach(input => { input.checked = paperAreas.includes(input.value); }); validateAreas();
    ['selected','team_paper'].forEach(key => $(key).checked = !!paper[key]);
    newsRequested = !!paper.has_news || !paper.id;
    $('publish_news').checked = newsRequested;
    $('publish_news').disabled = !!paper.has_news;
    $('news-hint').textContent = paper.has_news ? '已有对应发表动态；保存时会同步更新题名、作者、期刊与标签。' : '保存时同步文章信息及标签，新闻日期采用 online 日期。';
    clearOnlineConflict(); renderOnlineStatus(); updateNews(); renderAuthors(paper.authors?.length ? paper.authors : [emptyAuthor()]);
    $('existing-pdf').hidden = !paper.pdf;
    if (paper.pdf) $('existing-pdf').href = /^https?:\/\//.test(paper.pdf) ? paper.pdf : base + '/' + paper.pdf.replace(/^\//, '');
    else $('existing-pdf').removeAttribute('href');
    $('pdf-analyze').hidden = !paper.pdf;
    $('pdf-state').textContent = paper.pdf ? '已关联 PDF；可上传新文件替换。' : '尚未选择文件';
    $('editor-title').textContent = paper.id ? '编辑论文' : '新增论文';
    $('editing-state').textContent = paper.id ? '已有记录' : '新记录';
    $('save-state').textContent = paper.id ? '已载入论文' : '准备保存';
    $('save').textContent = paper.id ? '保存修改' : '保存论文';
    dirty = false; message('error', ''); message('notice', ''); renderList();
  }
  function newPaper() { fill({date: '', online_date: '', language: 'en', authors: [emptyAuthor()]}); focusEditor(); }
  function focusEditor() { $('url').focus({preventScroll:true}); if (matchMedia('(max-width:720px)').matches) $('editor-title').scrollIntoView({block:'start'}); }
  async function loadPaper(id) {
    try { const paper = await api('/api/papers/' + encodeURIComponent(id)); fill(paper); focusEditor(); }
    catch (error) { message('error', error.message); $('error').focus(); }
  }
  function switchTo(action) {
    if (busy) return;
    if (!dirty) { action(); return; }
    pendingSwitch = action; $('discard-dialog').showModal(); $('keep-editing').focus();
  }
  function showPreview(status) {
    const labels = {idle: '预览待生成', building: '预览生成中…', ready: '预览已更新', error: '预览生成失败'};
    $('preview-status').textContent = labels[status.state] || '连接中'; $('preview-status').dataset.state = status.state;
    $('build-error').hidden = status.state !== 'error'; $('build-log').textContent = status.message || '';
    $('rebuild').disabled = status.state === 'building';
    clearTimeout(pollTimer);
    if (status.state === 'building' || status.state === 'idle') pollTimer = setTimeout(pollPreview, 1000);
  }
  async function pollPreview() {
    try { showPreview(await api('/api/status')); }
    catch (_) { $('preview-status').textContent = '服务连接中断'; $('rebuild').disabled = false; }
  }
  function cancelDoi() {
    doiGeneration += 1; doiController?.abort(); doiController = null; doiLoading = false; doiResult = null;
    $('doi-lookup').disabled = false; $('doi-lookup').textContent = '自动填写'; $('doi-replace').hidden = true;
    message('doi-status', ''); message('doi-error', '');
    updateSaveButton();
  }
  function applyDoi(force = false) {
    if (!doiResult) return;
    const imported = [], preserved = [];
    const labels = {title: '标题', journal: '期刊', date: '发表日期', language: '语言'};
    for (const [key, label] of Object.entries(labels)) {
      if (!force && manualFields.has(key)) { if (doiResult[key]) preserved.push(label); continue; }
      if (doiResult[key]) { $(key).value = doiResult[key]; imported.push(label); }
      else if (!current && key !== 'language') $(key).value = '';
    }
    if (force || !manualFields.has('authors')) {
      const correspondingNames = new Set(authorValues().filter(a => a.corresponding).map(a => a.name.toLocaleLowerCase()));
      if (doiResult.authors.length) {
        renderAuthors(doiResult.authors.map(author => ({...author, corresponding: correspondingNames.has(author.name.toLocaleLowerCase())})));
        imported.push('作者');
      } else if (!current) renderAuthors([emptyAuthor()]);
    } else if (doiResult.authors.length) preserved.push('作者');
    $('url').value = doiResult.url;
    setOnlineCandidate(doiResult.online_date, 'crossref', doiResult.online_date_evidence || '');
    updateTeam();
    changed();
    const parts = [imported.length ? `已填写${imported.join('、')}。` : '已取得 DOI 信息。'];
    parts.push('来源：Crossref。');
    if (imported.includes('发表日期') && doiResult.date_label) parts.push(`日期采用${doiResult.date_label}。`);
    if (preserved.length) parts.push(`已保留原有${preserved.join('、')}。`);
    parts.push(...doiResult.notes);
    message('doi-status', parts.join(''));
    $('doi-replace').hidden = preserved.length === 0;
    if ($('pdf').files.length || current?.pdf) analyzePdf();
  }
  async function lookupDoi() {
    if (busy || doiLoading) return;
    const doi = $('url').value.trim();
    cancelDoi();
    if (!doi) { message('doi-error', '请先输入 DOI 编号或 doi.org 链接。'); $('url').focus(); return; }
    const generation = doiGeneration;
    doiController = new AbortController(); doiLoading = true;
    $('doi-lookup').disabled = true; $('doi-lookup').textContent = '查询中…'; $('save').disabled = true;
    message('doi-status', '正在读取论文信息…');
    try {
      const result = await api('/api/doi', {method: 'POST', headers: {'X-CSRF-Token': csrf, 'Content-Type': 'application/json'}, body: JSON.stringify({doi}), signal: doiController.signal});
      if (generation !== doiGeneration) return;
      doiResult = result; applyDoi();
    } catch (error) {
      if (generation !== doiGeneration || error.name === 'AbortError') return;
      message('doi-status', ''); message('doi-error', error.message);
    } finally {
      if (generation === doiGeneration) {
        doiLoading = false; doiController = null; $('doi-lookup').disabled = false; $('doi-lookup').textContent = '自动填写';
        updateSaveButton();
      }
    }
  }
  function cancelPdf(clearAuto = false, clearDate = true) {
    pdfGeneration += 1; pdfController?.abort(); pdfController = null; pdfLoading = false;
    $('pdf-analyze').disabled = false; $('pdf-evidence').hidden = true;
    message('pdf-status', ''); message('pdf-error', '');
    if (clearAuto) {
      const values = authorValues().map(a => ({...a, corresponding: authorKey(a.name) in correspondingManual ? correspondingManual[authorKey(a.name)] : autoCorresponding.has(authorKey(a.name)) ? false : a.corresponding}));
      autoCorresponding.clear();
      // Keep the active text field and its focus intact when a name is edited.
      [...$('authors').children].forEach((row, index) => row.querySelector('input[type=checkbox]').checked = values[index].corresponding);
      if (clearDate && onlineSource === 'pdf' && !manualFields.has('online_date')) {
        $('online_date').value = ''; onlineSource = ''; onlineEvidence = ''; clearOnlineConflict(); renderOnlineStatus();
      }
      updateTeam();
    }
    updateSaveButton();
  }
  async function analyzePdf() {
    if (busy) return;
    const file = $('pdf').files[0];
    if (!file && !current?.pdf) return;
    cancelPdf(); const generation = pdfGeneration;
    const authorSignature = JSON.stringify(authorValues().map(a => a.name));
    pdfLoading = true; pdfController = new AbortController(); updateSaveButton(); $('pdf-analyze').disabled = true;
    message('pdf-status', '正在读取 PDF 中的通讯作者和 online 日期…');
    const body = new FormData(); body.append('record', JSON.stringify({id: current?.id, url: $('url').value, authors: authorValues()}));
    if (file) body.append('pdf', file);
    try {
      const result = await api('/api/analyze-pdf', {method:'POST', headers:{'X-CSRF-Token':csrf}, body, signal:pdfController.signal});
      if (generation !== pdfGeneration || JSON.stringify(authorValues().map(a => a.name)) !== authorSignature) return;
      const matched = new Set(result.corresponding.map(a => authorKey(a.name)));
      const values = authorValues().map(a => ({...a, corresponding: authorKey(a.name) in correspondingManual ? correspondingManual[authorKey(a.name)] : matched.has(authorKey(a.name))}));
      autoCorresponding = new Set(values.filter(a => a.corresponding && !(authorKey(a.name) in correspondingManual)).map(a => authorKey(a.name)));
      renderAuthors(values); updateTeam();
      const evidence = result.online_evidence ? `第 ${result.online_evidence.page} 页：${result.online_evidence.evidence}` : '';
      setOnlineCandidate(result.online_date, 'pdf', evidence);
      const parts = [result.corresponding.length ? `识别到通讯作者：${result.corresponding.map(a => a.name).join('、')}。` : '通讯作者尚待核对。'];
      if (Object.keys(correspondingManual).length) parts.push('手动通讯标记已保留。');
      if (result.online_date) parts.push(`PDF online 日期：${result.online_date}。`);
      parts.push(...result.notes); message('pdf-status', parts.join(''));
      $('pdf-evidence-list').replaceChildren();
      [...result.corresponding.map(a => ({...a, evidence:a.name+'：'+a.evidence})), ...result.online_candidates].forEach(item => $('pdf-evidence-list').append(element('li','',`第 ${item.page} 页 · ${item.evidence}`)));
      $('pdf-evidence').hidden = !$('pdf-evidence-list').children.length;
      changed();
    } catch (error) {
      if (generation !== pdfGeneration || error.name === 'AbortError') return;
      message('pdf-status',''); message('pdf-error',error.message);
    } finally {
      if (generation === pdfGeneration) { pdfLoading = false; pdfController = null; $('pdf-analyze').disabled = false; updateSaveButton(); }
    }
  }
  function record() {
    const data = {};
    ['title','journal','date','url','language','code_url','online_date'].forEach(key => data[key] = $(key).value.trim());
    data.areas = selectedAreas();
    ['selected','team_paper','publish_news'].forEach(key => data[key] = $(key).checked);
    data.authors = authorValues();
    data.team_paper_mode = teamMode; data.corresponding_manual = correspondingManual;
    data.online_date_source = onlineSource; data.online_date_evidence = onlineEvidence;
    if (current) { data.id = current.id; data.revision = current.revision; }
    return data;
  }
  $('paper-form').addEventListener('input', event => {
    changed();
    if (event.target.closest('#authors')) {
      manualFields.add('authors');
      const row = event.target.closest('.author-row');
      const key = authorKey(row.querySelector('input[type=text]').value.trim());
      if (event.target.type === 'checkbox' && key) {
        correspondingManual[key] = event.target.checked; autoCorresponding.delete(key);
      } else if (event.target.type === 'text') {
        cancelPdf(true, false); row.querySelector('input[type=checkbox]').checked = correspondingManual[key] === true;
      }
      updateTeam();
    }
    else if (['title','journal','date','language','online_date'].includes(event.target.id)) manualFields.add(event.target.id);
  });
  $('doi-lookup').addEventListener('click', lookupDoi);
  $('doi-replace').addEventListener('click', () => applyDoi(true));
  $('url').addEventListener('input', () => { cancelDoi(); cancelPdf(true); });
  $('url').addEventListener('keydown', event => { if (event.key === 'Enter') { event.preventDefault(); lookupDoi(); } });
  $('publish_news').addEventListener('change', () => { newsRequested = $('publish_news').checked; updateNews(); });
  $('online_date').addEventListener('input', () => { onlineSource = 'manual'; onlineEvidence = ''; clearOnlineConflict(); renderOnlineStatus(); });
  $('online-use-found').addEventListener('click', () => {
    const candidate = pendingOnline; if (!candidate) return;
    $('online_date').value = ''; manualFields.delete('online_date'); setOnlineCandidate(candidate.date, candidate.source, candidate.evidence); changed();
  });
  $('online-keep').addEventListener('click', () => { manualFields.add('online_date'); onlineSource = 'manual'; clearOnlineConflict(); renderOnlineStatus(); changed(); });
  $('team_paper').addEventListener('change', () => { teamMode = 'manual'; updateTeam(); });
  $('team-auto').addEventListener('click', () => { teamMode = 'auto'; updateTeam(); changed(); });
  $('pdf-analyze').addEventListener('click', analyzePdf);
  $('paper-search').addEventListener('input', renderList);
  $('areas').addEventListener('change', validateAreas);
  $('new-paper').addEventListener('click', () => switchTo(newPaper));
  $('add-author').addEventListener('click', () => { const values = authorValues(); if (values.length >= 100) return; manualFields.add('authors'); renderAuthors([...values, emptyAuthor()]); changed(); $('authors').lastElementChild.querySelector('input').focus(); });
  $('keep-editing').addEventListener('click', () => { pendingSwitch = null; $('discard-dialog').close(); });
  $('discard-changes').addEventListener('click', () => { $('discard-dialog').close(); const action = pendingSwitch; pendingSwitch = null; action?.(); });
  $('discard-dialog').addEventListener('cancel', () => { pendingSwitch = null; });
  $('pdf').addEventListener('change', () => {
    const file = $('pdf').files[0]; $('pdf').setCustomValidity('');
    if (file && (!/\.pdf$/i.test(file.name) || file.size > 25 * 1024 * 1024)) $('pdf').setCustomValidity('请选择不超过 25 MB 的 PDF 文件。');
    $('pdf-state').textContent = file ? `${file.name} · ${(file.size / 1024 / 1024).toFixed(2)} MB` : current?.pdf ? '保留已有 PDF' : '尚未选择文件';
    $('pdf').reportValidity();
    cancelPdf(true); $('pdf-analyze').hidden = !file && !current?.pdf;
    if (file && $('pdf').validity.valid) analyzePdf();
  });
  $('paper-form').addEventListener('submit', async event => {
    event.preventDefault(); if (busy || doiLoading || pdfLoading) return;
    busy = true; message('error', ''); message('notice', '');
    const data = new FormData(); data.append('record', JSON.stringify(record()));
    if ($('pdf').files[0]) data.append('pdf', $('pdf').files[0]);
    $('save').disabled = true; $('save').textContent = '正在保存…'; $('save-state').textContent = '保存中，请稍候';
    // Freeze only after serializing, so changes made during a request cannot be lost.
    $('paper-form').querySelectorAll('fieldset').forEach(fieldset => fieldset.disabled = true);
    try {
      const result = await api('/api/papers', {method: 'POST', headers: {'X-CSRF-Token': csrf}, body: data});
      papers = papers.filter(p => p.id !== result.paper.id).concat(result.paper).sort((a,b) => b.date.localeCompare(a.date) || b.id.localeCompare(a.id));
      fill(result.paper);
      message('notice', `${result.created ? '论文已添加' : '修改已保存'}${result.news ? '，发表动态已同步' : ''}。网站预览正在更新。`);
      $('save-state').textContent = '已保存到仓库';
      $('site-link').href = result.paper.team_paper ? `${base}/outputs/?view=all&q=${encodeURIComponent(result.paper.title)}` : `${base}/team/`;
      await pollPreview();
    } catch (error) { message('error', error.message); $('error').focus(); $('save-state').textContent = '未保存，请检查上方提示'; }
    finally { busy = false; $('paper-form').querySelectorAll('fieldset').forEach(fieldset => fieldset.disabled = false); $('save').disabled = false; $('save').textContent = current ? '保存修改' : '保存论文'; }
  });
  $('rebuild').addEventListener('click', async () => {
    $('rebuild').disabled = true;
    try { await api('/api/rebuild', {method: 'POST', headers: {'X-CSRF-Token': csrf}}); await pollPreview(); }
    catch (error) { message('error', error.message); $('rebuild').disabled = false; }
  });
  window.adminHasUnsavedChanges = () => dirty || busy;
  window.addEventListener('beforeunload', event => { if ((dirty || busy) && !window.adminLeaving) { event.preventDefault(); event.returnValue = ''; } });
  async function start() {
    $('save').disabled = true;
    try {
      const data = await api('/api/bootstrap'); papers = data.papers; teamNames = new Set(data.team_names || [...teamNames]); csrf = data.csrf; today = data.today; base = data.baseurl.replace(/\/$/, '');
      data.areas.forEach(area => {
        const label = element('label', 'area-option'); label.dataset.area = area.id;
        const input = element('input'); input.type = 'checkbox'; input.name = 'areas'; input.value = area.id;
        label.append(input, element('span', '', area.label)); $('areas').append(label);
      });
      $('site-link').href = base + '/'; fill({date: '', online_date: '', language:'en', authors:[emptyAuthor()]}); showPreview(data.preview); $('save').disabled = false;
      const requested = new URLSearchParams(location.search).get('paper'); if (requested) await loadPaper(requested);
    } catch (error) { message('error', '无法连接论文管理服务：' + error.message); $('list-status').textContent = '请确认终端中的管理服务正在运行。'; }
  }
  start();
})();
