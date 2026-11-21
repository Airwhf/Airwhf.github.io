require 'tmpdir'
require_relative '../auth'
def assert(value); raise 'Assertion failed' unless value; end
def rejects(status)
  yield
  raise 'Expected rejection'
rescue PaperManager::Error => e
  assert(e.status == status)
end
checks = []
Dir.mktmpdir('arscm-auth-test-') do |root|
  now = 0.0
  store = PaperManager::Store.new(root)
  auth = PaperManager::Auth.new(store, clock: -> { now })
  password = File.read(auth.initial_password_path).strip
  credentials = File.join(store.state_dir, 'auth/password.json')
  assert(password.size >= 32 && !File.read(credentials).include?(password))
  assert((File.stat(credentials).mode & 0777) == 0600 && (File.stat(auth.initial_password_path).mode & 0777) == 0600)
  assert((File.stat(File.dirname(credentials)).mode & 0777) == 0700)
  checks << 'Random initial password; salted hash only in credentials; restrictive file permissions'
  first = auth.login(password); second = auth.login(password)
  assert(first != second && auth.session(first)[:csrf] != auth.session(second)[:csrf])
  auth.logout(first); assert(!auth.session(first) && auth.session(second))
  checks << 'Independent random sessions and CSRF tokens; logout invalidates the session'
  now += PaperManager::Auth::IDLE_SECONDS
  assert(!auth.session(second))
  session = auth.login(password)
  16.times { now += 1799; auth.session(session) }
  now += 20; assert(!auth.session(session))
  checks << 'Idle timeout and absolute expiration enforced on server'
  5.times { rejects(401) { auth.login('wrong') } }
  rejects(429) { auth.login(password) }
  now += PaperManager::Auth::LOCK_SECONDS
  assert(auth.session(auth.login(password)))
  checks << 'Repeated failures trigger cooldown; login recovers after cooldown'
  token = auth.login(password)
  rejects(422) { auth.change_password(password, 'short', 'short') }
  rejects(422) { auth.change_password(password, 'a-long-test-password-one', 'a-long-test-password-two') }
  new_password = SecureRandom.urlsafe_base64(24)
  auth.change_password(password, new_password, new_password)
  assert(!auth.session(token) && !File.exist?(auth.initial_password_path))
  rejects(401) { auth.login(password) }
  assert(auth.session(auth.login(new_password)))
  reloaded = PaperManager::Auth.new(store)
  assert(reloaded.session(reloaded.login(new_password)))
  checks << 'Password change persists, invalidates old password/sessions, removes initial credential file'
  old_session = auth.login(new_password)
  reset = PaperManager::Auth.new(store, reset: true)
  assert(!auth.session(old_session))
  reset_password = File.read(reset.initial_password_path).strip
  assert(reset.session(reset.login(reset_password)))
  checks << 'Local reset invalidates sessions in already-running services'
  File.write(credentials, '{}')
  rejects(422) { PaperManager::Auth.new(store) }
  recovered = PaperManager::Auth.new(store, reset: true)
  assert(recovered.session(recovered.login(File.read(recovered.initial_password_path).strip)))
  checks << 'Corrupt credentials fail closed; explicit local reset recovers'
end
puts JSON.pretty_generate({passed:checks.size,checks:checks})
