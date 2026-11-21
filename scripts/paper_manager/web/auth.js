(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  let expired = false;
  function showExpired() {
    expired = true;
    if ($('login-form')) return;
    let banner = $('auth-expired');
    if (!banner) {
      banner = document.createElement('div'); banner.id = 'auth-expired'; banner.className = 'auth-session-notice'; banner.setAttribute('role', 'alert');
      banner.append(document.createTextNode('登录已过期。请在新窗口登录，返回此页后可继续保存当前内容。 '));
      const link = document.createElement('a'); link.href = '/admin/login/'; link.target = '_blank'; link.rel = 'noopener'; link.textContent = '重新登录'; banner.append(link);
      document.querySelector('.manager-header, .auth-panel')?.after(banner);
    }
    banner.hidden = false;
  }
  async function refreshSession() {
    if ($('login-form')) return;
    try {
      const response = await fetch('/api/session', {cache:'no-store'});
      if (response.status === 401) { showExpired(); return; }
      if (!response.ok) return;
      expired = false; if ($('auth-expired')) $('auth-expired').hidden = true;
    } catch (_) { /* Network failures are shown by the active editor. */ }
  }
  window.adminFetch = async (path, options = {}) => {
    const headers = new Headers(options.headers || {});
    if (!['GET','HEAD'].includes((options.method || 'GET').toUpperCase())) {
      const check = await fetch('/api/session', {cache:'no-store', signal: options.signal});
      if (check.status === 401) { showExpired(); throw new Error('请在新窗口登录，返回后重试；当前填写的内容已保留。'); }
      const session = await check.json();
      if (!check.ok) throw new Error(session.error || '无法验证管理会话。');
      headers.set('X-CSRF-Token', session.csrf);
    }
    const response = await fetch(path, {...options, headers, cache:'no-store'});
    if (response.status === 401) await refreshSession();
    return response;
  };
  function nextPage() {
    const value = new URLSearchParams(location.search).get('next');
    if (!value) return '/admin/';
    try { const target = new URL(value, location.origin); if (target.origin === location.origin && target.pathname.startsWith('/admin/') && !target.pathname.startsWith('/admin/login')) return target.pathname + target.search; } catch (_) {}
    return '/admin/';
  }
  const form = $('login-form') || $('password-form');
  if (form) form.addEventListener('submit', async event => {
    event.preventDefault(); $('auth-error').hidden = true; $('auth-submit').disabled = true;
    const login = !!$('login-form');
    const payload = {password:$('password').value};
    if (!login) { payload.current_password = $('current-password').value; payload.confirmation = $('confirmation').value; }
    try {
      const response = await (login ? fetch : window.adminFetch)(login ? '/api/login' : '/api/password', {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(payload),cache:'no-store'});
      const result = await response.json(); if (!response.ok) throw new Error(result.error || '操作失败，请重试。');
      form.reset(); window.adminLeaving = true; location.replace(login ? nextPage() : '/admin/login/?changed=1');
    } catch (error) { $('auth-error').textContent = error.message; $('auth-error').hidden = false; }
    finally { $('auth-submit').disabled = false; }
  });
  if ($('login-form') && new URLSearchParams(location.search).has('changed')) {
    const notice = document.createElement('p'); notice.className = 'notice'; notice.textContent = '密码已更新，请使用新密码登录。'; $('login-form').before(notice);
  }
  $('logout')?.addEventListener('click', async () => {
    if (window.adminHasUnsavedChanges?.() && !window.confirm('还有未保存的内容，确定退出登录吗？')) return;
    $('logout').disabled = true;
    try {
      const response = await window.adminFetch('/api/logout', {method:'POST'});
      if (!response.ok) throw new Error('退出失败，请重试。');
      window.adminLeaving = true; location.replace('/admin/login/');
    } catch (_) { if (expired) { window.adminLeaving = true; location.replace('/admin/login/'); } else { $('logout').disabled = false; window.alert('退出失败，请检查连接后重试。'); } }
  });
  if (!$('login-form')) window.addEventListener('focus', refreshSession);
})();
