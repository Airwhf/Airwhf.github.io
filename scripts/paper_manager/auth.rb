# frozen_string_literal: true
require 'openssl'
require 'base64'
require_relative 'store'

module PaperManager
  class Auth
    ITERATIONS = 600_000
    IDLE_SECONDS = 30 * 60
    MAX_SECONDS = 8 * 60 * 60
    LOCK_SECONDS = 5 * 60
    attr_reader :initial_password_path

    def initialize(store, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, reset: false)
      @store, @clock, @mutex = store, clock, Mutex.new
      @directory = store.path(File.join(store.state_dir, 'auth'))
      store.mkdir(@directory)
      File.chmod(0700, @directory)
      @credentials = store.path(File.join(@directory, 'password.json'))
      @initial_password_path = store.path(File.join(@directory, 'initial-password.txt'))
      @sessions, @failures, @blocked_until = {}, [], 0
      @mutex.synchronize do
        with_file_lock { create_password if reset || !File.exist?(@credentials) }
        credentials
      end
    end

    def with_file_lock
      File.open(@store.path(File.join(@directory, 'auth.lock')), File::RDWR | File::CREAT, 0600) do |file|
        file.flock(File::LOCK_EX)
        yield
      end
    end

    def credentials
      data = JSON.parse(File.read(@store.path(@credentials)))
      valid = data.is_a?(Hash) && data['algorithm'] == 'pbkdf2-sha256' && data['iterations'] == ITERATIONS && data['salt'].is_a?(String) && data['hash'].is_a?(String)
      valid &&= Base64.strict_decode64(data['salt']).bytesize == 32 && Base64.strict_decode64(data['hash']).bytesize == 32
      raise Error, '管理密码配置损坏，服务已拒绝访问。请在本机终端重置管理密码。' unless valid
      File.chmod(0600, @credentials)
      data
    rescue JSON::ParserError, ArgumentError, Errno::ENOENT
      raise Error, '无法读取管理密码配置，服务已拒绝访问。请在本机终端重置管理密码。'
    end

    def atomic_private_write(path, content)
      @store.path(path)
      temporary = @store.path(path + '.tmp-' + SecureRandom.hex(8))
      begin
        File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0600) { |f| f.write(content); f.flush; f.fsync }
        File.rename(temporary, path)
      ensure
        File.delete(temporary) if File.exist?(temporary)
      end
    end

    def digest(password, salt)
      OpenSSL::KDF.pbkdf2_hmac(password, salt: salt, iterations: ITERATIONS, length: 32, hash: 'SHA256')
    end

    def store_password(password, initial: false)
      salt = SecureRandom.random_bytes(32)
      data = {'algorithm'=>'pbkdf2-sha256', 'iterations'=>ITERATIONS, 'salt'=>Base64.strict_encode64(salt), 'hash'=>Base64.strict_encode64(digest(password, salt)), 'initial'=>initial}
      atomic_private_write(@credentials, JSON.generate(data))
    end

    def create_password
      password = SecureRandom.urlsafe_base64(24)
      atomic_private_write(@initial_password_path, password + "\n")
      store_password(password, initial: true)
    end

    def reset!
      @mutex.synchronize do
        with_file_lock { create_password }
        @sessions.clear; @failures.clear; @blocked_until = 0
      end
    end

    def fingerprint(data)
      Digest::SHA256.hexdigest(data['salt'] + data['hash'])
    end

    def check_password!(password, data)
      now = @clock.call
      raise Error.new('尝试次数过多，请 5 分钟后再试。', 429) if @blocked_until > now
      valid = password.is_a?(String) && password.length.between?(1, 128) && password.bytesize <= 512
      matches = valid && OpenSSL.fixed_length_secure_compare(digest(password, Base64.strict_decode64(data['salt'])), Base64.strict_decode64(data['hash']))
      unless matches
        @failures.reject! { |time| time <= now - LOCK_SECONDS }
        @failures << now
        @blocked_until = now + LOCK_SECONDS if @failures.size >= 5
        raise Error.new('密码不正确。', 401)
      end
      @failures.clear; @blocked_until = 0
    end

    def login(password, previous_token: nil)
      @mutex.synchronize do
        data = credentials
        check_password!(password, data)
        now = @clock.call
        @sessions.delete(previous_token)
        @sessions.delete_if { |_, s| expired?(s, now) }
        @sessions.shift while @sessions.size >= 20
        token = SecureRandom.hex(32)
        @sessions[token] = {csrf: SecureRandom.hex(32), created: now, seen: now, fingerprint: fingerprint(data)}
        token
      end
    end

    def expired?(session, now)
      now - session[:seen] >= IDLE_SECONDS || now - session[:created] >= MAX_SECONDS
    end

    def session(token)
      @mutex.synchronize do
        entry = @sessions[token]
        return nil unless entry
        data = credentials
        if expired?(entry, @clock.call) || entry[:fingerprint] != fingerprint(data)
          @sessions.delete(token)
          return nil
        end
        entry[:seen] = @clock.call
        {csrf: entry[:csrf], initial_password: data['initial'] == true}
      end
    end

    def logout(token)
      @mutex.synchronize { @sessions.delete(token) }
    end

    def change_password(current, password, confirmation)
      @mutex.synchronize do
        with_file_lock do
          check_password!(current, credentials)
          raise Error, '新密码请使用 15–128 个字符。' unless password.is_a?(String) && password.length.between?(15,128) && password.bytesize <= 512 && !password.strip.empty?
          raise Error, '两次输入的新密码不一致。' unless password == confirmation
          raise Error, '新密码需要与当前密码不同。' if password == current
          store_password(password)
          File.delete(@store.path(@initial_password_path)) if File.exist?(@initial_password_path)
          @sessions.clear
        end
      end
    end
  end
end
