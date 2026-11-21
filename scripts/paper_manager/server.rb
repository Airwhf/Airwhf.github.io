#!/usr/bin/env ruby
# frozen_string_literal: true
require 'webrick'
require 'optparse'
require_relative 'store'
require_relative 'news_store'
require_relative 'preview'
require_relative 'doi_lookup'
require_relative 'pdf_inspector'
require_relative 'auth'

module PaperManager
  class App
    MAX_REQUEST = Store::MAX_PDF + 1024 * 1024
    def initialize(root:, port:)
      @store = Store.new(root)
      @auth = Auth.new(@store)
      @port = port
      @assets = File.join(__dir__, 'web')
      @preview = Preview.new(@store.root, @store.state_dir)
      @base = @store.load_yaml('_config.yml', {})['baseurl'].to_s.sub(%r{/\z}, '')
      @server = WEBrick::HTTPServer.new(BindAddress: '127.0.0.1', Port: port, AccessLog: [], Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN), RequestTimeout: 30, MaxClients: 8)
      @server.mount_proc('/') { |request, response| handle(request, response) }
    end

    def start
      @preview.request
      puts "论文管理：http://127.0.0.1:#{@port}/admin/"
      puts "网站预览：http://127.0.0.1:#{@port}#{@base}/"
      puts "首次登录密码文件：#{@auth.initial_password_path}" if File.exist?(@auth.initial_password_path)
      $stdout.flush
      %w[INT TERM].each { |signal| trap(signal) { @server.shutdown } }
      @server.start
    end

    def json(response, value, status = 200)
      response.status = status
      response['Content-Type'] = 'application/json; charset=utf-8'
      response.body = JSON.generate(value)
    end

    def handle(request, response)
      response['X-Content-Type-Options'] = 'nosniff'
      response['Cache-Control'] = 'no-store'
      response['Referrer-Policy'] = 'same-origin'
      allowed_hosts = ["127.0.0.1:#{@port}", "localhost:#{@port}"]
      raise Error.new('仅允许从本机管理地址访问。', 403) unless allowed_hosts.include?(request['host'])
      if request.path.start_with?('/admin', '/api/')
        response['Content-Security-Policy'] = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'"
        response['X-Frame-Options'] = 'DENY'
        response['Cross-Origin-Resource-Policy'] = 'same-origin'
        public_auth = ['/admin/login', '/admin/login/', '/api/login', '/admin/assets/manager.css', '/admin/assets/auth.js'].include?(request.path)
        unless public_auth
          session = @auth.session(session_token(request))
          unless session
            if %w[GET HEAD].include?(request.request_method) && request.path.start_with?('/admin')
              response.status = 303
              response['Location'] = '/admin/login/?next=' + CGI.escape(request.unparsed_uri)
              response.body = ''
              return
            end
            raise Error.new('请先登录管理页。', 401)
          end
          request.instance_variable_set(:@manager_session, session)
        end
      end
      case [request.request_method, request.path]
      when ['GET', '/admin/login'], ['GET', '/admin/login/']
        static(response, File.join(@assets, 'login.html'))
      when ['POST', '/api/login']
        verify_origin(request, required: true)
        input = auth_input(request)
        token = @auth.login(input['password'], previous_token: session_token(request))
        session_cookie(response, token)
        json(response, {ok: true})
      when ['GET', '/api/session']
        json(response, request.instance_variable_get(:@manager_session))
      when ['POST', '/api/logout']
        verify_write(request)
        @auth.logout(session_token(request))
        session_cookie(response, '')
        json(response, {ok: true})
      when ['GET', '/admin/security'], ['GET', '/admin/security/']
        static(response, File.join(@assets, 'security.html'))
      when ['POST', '/api/password']
        verify_write(request)
        input = auth_input(request)
        @auth.change_password(input['current_password'], input['password'], input['confirmation'])
        session_cookie(response, '')
        json(response, {ok: true})
      when ['GET', '/admin'], ['GET', '/admin/']
        static(response, File.join(@assets, 'index.html'))
      when ['GET', '/admin/news'], ['GET', '/admin/news/']
        static(response, File.join(@assets, 'news.html'))
      when ['GET', '/api/news']
        json(response, {items: @store.all_news})
      when ['POST', '/api/news']
        verify_write(request)
        raise Error.new('新闻请求过大或格式无效。', 413) unless request['content-length'].to_s.match?(/\A\d+\z/) && request['content-length'].to_i <= 32_768 && !request['transfer-encoding']
        raise Error, '新闻请求格式无效。' unless request['content-type'].to_s.start_with?('application/json')
        result = @store.save_news(JSON.parse(request.body.to_s))
        result[:build] = @preview.request
        json(response, result, result[:created] ? 201 : 200)
      when ['GET', '/api/bootstrap']
        json(response, @store.bootstrap.merge(csrf: request.instance_variable_get(:@manager_session)[:csrf], preview: @preview.status))
      when ['GET', '/api/status']
        json(response, @preview.status)
      when ['POST', '/api/doi']
        verify_write(request)
        raise Error.new('DOI 请求过大或格式无效。', 413) unless request['content-length'].to_s.match?(/\A\d+\z/) && request['content-length'].to_i <= 8192 && !request['transfer-encoding']
        raise Error, 'DOI 请求格式无效。' unless request['content-type'].to_s.start_with?('application/json')
        input = JSON.parse(request.body.to_s)
        raise Error, 'DOI 请求格式无效。' unless input.is_a?(Hash)
        json(response, DoiLookup.new.lookup(input['doi']))
      when ['POST', '/api/analyze-pdf']
        verify_write(request)
        raise Error.new('PDF 请求过大或格式无效。', 413) unless request['content-length'].to_s.match?(/\A\d+\z/) && request['content-length'].to_i <= MAX_REQUEST && !request['transfer-encoding']
        raise Error, '请使用 PDF 上传表单。' unless request['content-type'].to_s.start_with?('multipart/form-data;')
        form = request.query
        input = JSON.parse(form['record'].to_s)
        raise Error, 'PDF 请求格式无效。' unless input.is_a?(Hash)
        part = form['pdf']
        upload = if part && !part.filename.to_s.empty?
          {filename: part.filename, bytes: part.to_s.b}
        elsif input['id']
          existing = @store.get(input['id'])
          relative = existing[:pdf].to_s.delete_prefix('/')
          raise Error, '这篇论文没有可读取的本地 PDF。' unless relative.start_with?('assets/pdf/')
          filename = @store.path(relative)
          raise Error, '只读取论文附件目录中的 PDF。' unless filename.start_with?(@store.path('assets/pdf') + '/') && File.extname(filename).downcase == '.pdf'
          raise Error, 'PDF 文件不存在或超过大小限制。' unless File.file?(filename) && File.size(filename) <= Store::MAX_PDF
          {filename: File.basename(filename), bytes: File.binread(filename)}
        end
        json(response, PdfInspector.new.inspect(upload, authors: input['authors'], doi: input['url']))
      when ['POST', '/api/papers']
        verify_write(request)
        raise Error.new('请使用浏览器表单上传文件。', 411) unless request['content-length'].to_s.match?(/\A\d+\z/) && !request['transfer-encoding']
        raise Error.new('上传内容过大，PDF 最大为 25 MB。', 413) if request['content-length'].to_i > MAX_REQUEST
        raise Error, '请使用论文表单保存。' unless request['content-type'].to_s.start_with?('multipart/form-data;')
        form = request.query
        record = JSON.parse(form['record'].to_s)
        part = form['pdf']
        upload = if part && !part.filename.to_s.empty?
          {filename: part.filename, bytes: part.to_s.b}
        end
        result = @store.save(record, upload)
        result[:build] = @preview.request
        json(response, result, result[:created] ? 201 : 200)
      when ['POST', '/api/rebuild']
        verify_write(request)
        json(response, {build: @preview.request})
      else
        if request.request_method == 'GET' && request.path.start_with?('/api/news/')
          json(response, @store.get_news(request.path.delete_prefix('/api/news/')))
        elsif request.request_method == 'GET' && request.path.start_with?('/api/papers/')
          json(response, @store.get(request.path.delete_prefix('/api/papers/')))
        elsif %w[GET HEAD].include?(request.request_method) && request.path.start_with?('/admin/assets/')
          name = request.path.delete_prefix('/admin/assets/')
          raise Error.new('文件不存在。', 404) unless %w[manager.css manager.js news.js auth.js].include?(name)
          static(response, File.join(@assets, name))
        elsif %w[GET HEAD].include?(request.request_method) && !request.path.start_with?('/api/', '/admin')
          public_page(request, response)
        else
          raise Error.new('没有找到该页面。', 404)
        end
      end
    rescue JSON::ParserError, WEBrick::HTTPStatus::BadRequest
      json(response, {error: '提交的数据格式无效，请重新填写。'}, 422)
    rescue Error => e
      json(response, {error: e.message}, e.status)
    rescue StandardError => e
      warn "Paper manager: #{e.class}: #{e.message}"
      json(response, {error: '保存或读取失败，文件更改已回滚。请检查终端信息后重试。'}, 500)
    end

    def verify_write(request)
      session = request.instance_variable_get(:@manager_session)
      raise Error.new('管理会话已更新，请重新登录后重试。', 403) unless session && request['x-csrf-token'] == session[:csrf]
      verify_origin(request)
    end

    def verify_origin(request, required: false)
      expected = "http://#{request['host']}"
      raise Error.new('请从本机管理页面提交。', 403) if (required || request['origin']) && request['origin'] != expected
      raise Error.new('请从本机管理页面提交。', 403) if request['sec-fetch-site'] && request['sec-fetch-site'] != 'same-origin'
    end

    def session_token(request)
      request.cookies.find { |cookie| cookie.name == "arscm_admin_#{@port}" }&.value
    end

    def session_cookie(response, token)
      response['Set-Cookie'] = "arscm_admin_#{@port}=#{token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=#{token.empty? ? 0 : Auth::MAX_SECONDS}"
    end

    def auth_input(request)
      raise Error.new('登录请求过大或格式无效。', 413) unless request['content-length'].to_s.match?(/\A\d+\z/) && request['content-length'].to_i <= 4096 && !request['transfer-encoding']
      raise Error, '请通过管理页表单提交。' unless request['content-type'].to_s.start_with?('application/json')
      input = JSON.parse(request.body.to_s)
      raise Error, '密码表单格式无效。' unless input.is_a?(Hash)
      input
    end

    def static(response, filename)
      raise Error.new('文件不存在。', 404) unless File.file?(filename)
      response['Content-Type'] = WEBrick::HTTPUtils.mime_type(filename, WEBrick::HTTPUtils::DefaultMimeTypes)
      response['Content-Type'] += '; charset=utf-8' if %w[.html .css .js].include?(File.extname(filename))
      response.body = File.binread(filename)
    end

    def public_page(request, response)
      directory = @preview.directory
      unless directory
        response.status = 503
        response['Content-Type'] = 'text/html; charset=utf-8'
        response.body = '<!doctype html><html lang="zh"><title>预览正在生成</title><p>网站预览正在生成，请稍后刷新，或返回<a href="/admin/">论文管理</a>查看状态。</p></html>'
        return
      end
      pathname = request.path
      if !@base.empty?
        if pathname == '/'
          response.status = 302
          response['Location'] = "#{@base}/"
          return
        end
        raise Error.new('页面不存在。', 404) unless pathname.start_with?(@base + '/')
        pathname = pathname.delete_prefix(@base)
      end
      parts = pathname.split('/')
      raise Error.new('页面不存在。', 404) if parts.any? { |p| p.start_with?('.') || p.include?('\\') || p.include?("\0") }
      target = File.expand_path('.' + pathname, directory)
      raise Error.new('页面不存在。', 404) unless target == directory || target.start_with?(directory + '/')
      if File.directory?(target) && !pathname.end_with?('/')
        response.status = 302
        response['Location'] = request.path + '/'
        return
      end
      target = File.join(target, 'index.html') if File.directory?(target)
      static(response, target)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = {port: 4010, root: File.expand_path('../..', __dir__)}
  OptionParser.new do |parser|
    parser.banner = '用法：ruby scripts/site.rb manage [--port 4010]'
    parser.on('--port PORT', Integer) { |value| options[:port] = value }
    parser.on('--root PATH', '用于隔离验证的仓库路径') { |value| options[:root] = File.expand_path(value) }
    parser.on('--reset-password', '重置管理密码并使现有登录失效') { options[:reset_password] = true }
  end.parse!
  abort '端口须位于 1024–65535。' unless options[:port].between?(1024, 65_535)
  begin
    if options.delete(:reset_password)
      auth = PaperManager::Auth.new(PaperManager::Store.new(options[:root]), reset: true)
      puts "管理密码已重置，现有会话已失效。新密码文件：#{auth.initial_password_path}"
      exit
    end
    PaperManager::App.new(**options).start
  rescue Errno::EADDRINUSE
    abort "端口 #{options[:port]} 已被占用。请使用 --port 指定其他端口。"
  rescue PaperManager::Error => e
    abort e.message
  end
end
