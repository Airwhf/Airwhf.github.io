# frozen_string_literal: true
require 'yaml'
require 'json'
require 'date'
require 'digest'
require 'securerandom'
require 'fileutils'
require 'pathname'
require 'uri'
require 'cgi'
require_relative 'author_rules'

module PaperManager
  class Error < StandardError
    attr_reader :status
    def initialize(message, status = 422)
      super(message)
      @status = status
    end
  end

  class Store
    MAX_PDF = 25 * 1024 * 1024
    attr_reader :root, :state_dir

    def initialize(root)
      @root = File.realpath(root)
      @state_dir = path('.local/paper-manager')
      mkdir(@state_dir)
      @mutex = Mutex.new
    end

    def path(relative)
      target = File.expand_path(relative, root)
      raise Error, '文件路径不在仓库内。' unless target.start_with?(root + '/')
      current = root
      Pathname.new(target).relative_path_from(Pathname.new(root)).each_filename do |part|
        current = File.join(current, part)
        raise Error, '管理页不修改符号链接，请先检查对应文件。' if File.symlink?(current)
      end
      target
    end

    def mkdir(directory)
      path(directory)
      FileUtils.mkdir_p(directory)
    end

    def load_yaml(relative, fallback)
      filename = path(relative)
      return fallback unless File.exist?(filename)
      YAML.safe_load(File.read(filename), permitted_classes: [Date, Time], aliases: false) || fallback
    end

    def files
      Dir.glob(path('_publications/**/*.md')).sort.map { |filename| path(filename) }
    end

    def front_matter(filename)
      raw = File.binread(path(filename)).force_encoding('UTF-8')
      match = raw.match(/\A---[ \t]*\r?\n(.*?)^---[ \t]*(?:\r?\n|\z)(.*)\z/m)
      raise Error, "论文文件格式有误：#{File.basename(filename)}" unless match
      data = YAML.safe_load(match[1], permitted_classes: [Date, Time], aliases: false)
      raise Error, '论文头部必须是字段列表。' unless data.is_a?(Hash)
      [data, match[2], raw]
    end

    def plain(value)
      CGI.unescapeHTML(value.to_s.gsub(/<[^>]*>/, '')).strip
    end

    def publication_news(news, id)
      news.select { |n| n['paper_id'] == id && !n['journal'].to_s.empty? }
    end

    def revision(raw, meta, news)
      Digest::SHA256.hexdigest(raw + JSON.generate(meta || {}) + JSON.generate(news))
    end

    def record(filename, meta, news)
      data, _body, raw = front_matter(filename)
      id = File.basename(filename, '.md')
      linked = publication_news(news, id)
      date = data['date'].respond_to?(:strftime) ? data['date'].strftime('%Y-%m-%d') : data['date'].to_s[0, 10]
      links = data['links'] || {}
      historical_online = linked.find { |item| item['date_basis'] == 'Online publication' }&.fetch('date', nil)&.to_s
      online = data['online_date'].to_s.empty? ? historical_online.to_s : data['online_date'].to_s
      legacy_manual = (data['authors'] || []).select { |a| a.to_s.match?(/[#*]\z/) }.to_h { |a| [AuthorRules.key(a.to_s.sub(/[#*]\z/, '')), true] }
      areas = meta.dig(id, 'areas') || [meta.dig(id, 'area')].compact
      {
        id: id, title: plain(data['title']), journal: plain(data['pub']), date: date,
        language: data['language'] || 'en', url: links['DOI'] || links['Unsplash'] || '',
        code_url: links['Code'] || '', authors: (data['authors'] || []).map { |a| {name: a.to_s.sub(/[#*]\z/, ''), corresponding: a.to_s.match?(/[#*]\z/)} },
        selected: data['selected'] == true, team_paper: meta.dig(id, 'team_paper') == true,
        areas: areas, area: areas.first || '', pdf: links['PDF'], has_news: !linked.empty?,
        online_date: online, online_date_source: data['online_date_source'] || (historical_online ? 'existing-news' : ''),
        online_date_evidence: data['online_date_evidence'] || '',
        corresponding_manual: data.fetch('corresponding_overrides', legacy_manual),
        team_paper_mode: meta.dig(id, 'team_paper_mode') || 'manual',
        revision: revision(raw, meta[id], linked)
      }
    end

    def all
      meta = load_yaml('_data/publication_meta.yml', {})
      news = load_yaml('_data/news.yml', [])
      files.map { |filename| record(filename, meta, news) }.sort_by { |r| [r[:date].to_s, r[:id]] }.reverse
    end

    def find(id)
      validate_id(id)
      matches = files.select { |f| File.basename(f, '.md') == id }
      raise Error.new('没有找到这篇论文，请刷新列表。', 404) if matches.empty?
      raise Error.new('存在重复的论文文件名，请先处理重复记录。', 409) if matches.size > 1
      matches.first
    end

    def get(id)
      record(find(id), load_yaml('_data/publication_meta.yml', {}), load_yaml('_data/news.yml', []))
    end

    def bootstrap
      config = load_yaml('_config.yml', {})
      {papers: all, areas: load_yaml('_data/research.yml', []).map { |a| {id: a['id'], label: a.dig('label', 'zh') || a.dig('title', 'zh')} },
       team_names: AuthorRules::MEMBERS, today: Time.now.getlocal('+08:00').strftime('%Y-%m-%d'), baseurl: config['baseurl'].to_s}
    end

    def validate_id(id)
      raise Error, '论文编号无效。' unless id.is_a?(String) && id.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,149}\z/)
    end

    def field(input, key, max: 500, required: true)
      value = input[key]
      raise Error, "#{key} 字段无效。" unless value.nil? || value.is_a?(String)
      value = value.to_s.strip
      raise Error, '请填写论文标题、期刊、日期和作者等必填信息。' if required && value.empty?
      raise Error, "#{key} 内容过长或包含无效字符。" if value.length > max || value.match?(/[<>\x00-\x08\x0b\x0c\x0e-\x1f]/)
      value
    end

    def date_field(input, key)
      value = field(input, key, max: 10)
      raise Error, '日期请使用 YYYY-MM-DD 格式。' unless value.match?(/\A\d{4}-\d{2}-\d{2}\z/) && Date.iso8601(value).year.between?(1900, 2200)
      value
    rescue Date::Error
      raise Error, '请填写有效日期。'
    end

    def boolean(input, key)
      value = input[key]
      raise Error, "#{key} 必须为勾选状态。" unless [true, false].include?(value)
      value
    end

    def link(value, optional: false)
      value = value.to_s.strip
      return '' if optional && value.empty?
      value = "https://doi.org/#{value}" if value.match?(/\A10\.\d{4,9}\/\S+\z/)
      parsed = URI.parse(value)
      raise Error, '原文和代码链接须为有效的 http/https 地址；DOI 也可直接填写编号。' unless %w[https http].include?(parsed.scheme) && parsed.host && !parsed.userinfo && value.length <= 2000
      value
    rescue URI::InvalidURIError
      raise Error, '链接格式无效，请检查原文或代码地址。'
    end

    def doi_key(url)
      url.to_s.sub(%r{\Ahttps?://(?:dx\.)?doi\.org/}i, '').sub(/\Adoi:\s*/i, '').sub(%r{/\z}, '').downcase
    end

    def save(input, upload = nil)
      raise Error, '论文信息格式无效。' unless input.is_a?(Hash)
      with_write_lock { save_locked(input, upload) }
    end

    def with_write_lock
      @mutex.synchronize do
        File.open(File.join(state_dir, 'write.lock'), File::RDWR | File::CREAT, 0600) do |lock|
          lock.flock(File::LOCK_EX)
          yield
        end
      end
    end

    def save_locked(input, upload)
      id = input['id']
      existing_path = id.to_s.empty? ? nil : find(id)
      front, body, raw = existing_path ? front_matter(existing_path) : [{}, '', '']
      meta_path = path('_data/publication_meta.yml')
      news_path = path('_data/news.yml')
      group_path = path('_data/group.yml')
      originals = [meta_path, news_path, group_path].to_h { |f| [f, File.exist?(f) ? File.binread(f) : nil] }
      meta = load_yaml(meta_path, {})
      news = load_yaml(news_path, [])
      group = load_yaml(group_path, {})
      linked = existing_path ? publication_news(news, id) : []
      if existing_path && input['revision'] != revision(raw, meta[id], linked)
        raise Error.new('这篇论文已被修改。请先重新载入论文，再保存你的更改。', 409)
      end
      title = field(input, 'title', max: 1000)
      journal = field(input, 'journal', max: 300)
      date = date_field(input, 'date')
      language = field(input, 'language', max: 2)
      raise Error, '请选择中文或英文。' unless %w[zh en].include?(language)
      available_areas = load_yaml('_data/research.yml', []).map { |a| a['id'] }
      areas = input.key?('areas') ? input['areas'] : [field(input, 'area', max: 80)]
      raise Error, '请至少选择一个已有研究方向。' unless areas.is_a?(Array) && !areas.empty? && areas.size <= available_areas.size && areas.all? { |a| a.is_a?(String) && available_areas.include?(a) }
      areas = available_areas.select { |a| areas.include?(a) }
      url = link(field(input, 'url', max: 2000))
      code = link(field(input, 'code_url', max: 2000, required: false), optional: true)
      selected = boolean(input, 'selected')
      team = boolean(input, 'team_paper')
      requested_news = boolean(input, 'publish_news')
      online_date = input['online_date'].to_s.empty? ? '' : date_field(input, 'online_date')
      online_source = field(input, 'online_date_source', max: 30, required: false)
      online_source = 'manual' if online_source.empty? && !online_date.empty?
      raise Error, 'online 日期来源无效。' unless ['', 'manual', 'crossref', 'pdf', 'existing-news'].include?(online_source)
      online_evidence = field(input, 'online_date_evidence', max: 1000, required: false)
      team_mode = input.fetch('team_paper_mode', 'manual')
      raise Error, '团队标记模式无效。' unless %w[auto manual].include?(team_mode)
      authors = input['authors']
      raise Error, '请按顺序填写至少一位作者。' unless authors.is_a?(Array) && authors.size.between?(1, 100)
      names = authors.map do |author|
        raise Error, '作者信息格式无效。' unless author.is_a?(Hash)
        name = field(author, 'name', max: 150).sub(/[#*]\z/, '').strip
        raise Error, '每行请只填写一位作者。' if name.empty? || name.match?(/[\r\n#*]/)
        name + (boolean(author, 'corresponding') ? '#' : '')
      end
      overrides = input.fetch('corresponding_manual', {})
      raise Error, '通讯作者的手动标记无效。' unless overrides.is_a?(Hash) && overrides.size <= 100 && overrides.all? { |key, value| key.is_a?(String) && key.size <= 150 && [true, false].include?(value) }
      author_keys = names.map { |name| AuthorRules.key(name.sub(/[#*]\z/, '')) }
      overrides = overrides.select { |key, _| author_keys.include?(key) }
      names.map! do |name|
        plain_name = name.sub(/[#*]\z/, '')
        key = AuthorRules.key(plain_name)
        overrides.key?(key) ? plain_name + (overrides[key] ? '#' : '') : name
      end
      team = AuthorRules.team?(names) if team_mode == 'auto'
      publish_news = team && (requested_news || !linked.empty?)
      raise Error, '同步发表动态需要完整的 online 日期，请从 DOI、PDF 或期刊原文确认；不能用卷期日期代替。' if publish_news && online_date.empty?
      raise Error, '作者列表存在重复姓名，请检查。' if names.map { |n| n.delete('#').downcase }.uniq.size != names.size
      other = all.find { |p| p[:id] != id && (doi_key(p[:url]) == doi_key(url) || (p[:title].downcase == title.downcase && p[:date].to_s[0, 4] == date[0, 4])) }
      raise Error.new('这篇论文已经存在，请在列表中打开并编辑。', 409) if other
      if upload
        bytes = upload[:bytes]
        raise Error, 'PDF 最大为 25 MB。' if bytes.bytesize > MAX_PDF
        raise Error, '请选择有效的 PDF 文件。' unless upload[:filename].to_s.downcase.end_with?('.pdf') && bytes.b.start_with?('%PDF-'.b)
      end
      unless existing_path
        short_title = title.downcase.gsub(/[^a-z0-9]+/, '-').sub(/\A-/, '').sub(/-\z/, '')[0, 64].to_s.sub(/-\z/, '')
        short_title = 'paper' if short_title.empty?
        id = "#{date[0, 4]}-#{short_title}-#{SecureRandom.hex(3)}"
        existing_path = path("_publications/#{date[0, 4]}/#{id}.md")
        raise Error.new('生成的论文编号重复，请重试。', 409) if File.exist?(existing_path)
      end
      originals[existing_path] = raw.empty? ? nil : raw.b
      front['title'] = title unless plain(front['title']) == title
      front['date'] = "#{date} 00:00:00 +0800"
      front['pub_date'] = date[0, 4]
      front['pub'] = journal
      front['language'] = language
      front['authors'] = names
      front['selected'] = selected
      front['corresponding_overrides'] = overrides
      if online_date.empty?
        %w[online_date online_date_source online_date_evidence].each { |key| front.delete(key) }
      else
        front['online_date'] = online_date
        front['online_date_source'] = online_source
        front['online_date_evidence'] = online_evidence
      end
      links = front['links'] ||= {}
      primary = links.key?('DOI') || !links.key?('Unsplash') ? 'DOI' : 'Unsplash'
      links[primary] = url
      code.empty? ? links.delete('Code') : links['Code'] = code
      writes = {}
      if upload
        pdf_relative = "assets/pdf/#{id}-#{SecureRandom.hex(4)}.pdf"
        pdf_path = path(pdf_relative)
        originals[pdf_path] = nil
        writes[pdf_path] = upload[:bytes].b
        links['PDF'] = '/' + pdf_relative
      end
      meta[id] ||= {}
      meta[id]['areas'] = areas
      meta[id].delete('area')
      meta[id]['team_paper'] = team
      meta[id]['team_paper_mode'] = team_mode
      if publish_news || !linked.empty?
        if linked.empty?
          new_id = "#{id}-publication"
          new_id += "-#{SecureRandom.hex(3)}" if news.any? { |n| n['id'] == new_id }
          news.unshift({'id' => new_id, 'paper_id' => id, 'date' => online_date, 'featured' => true, 'category' => '论文发表', 'category_en' => 'Publication', 'date_basis' => 'Online publication'})
          linked = [news.first]
        end
        linked.each_with_index do |item, index|
          item['title'] = title
          item['journal'] = journal
          item['href'] = url
          item['article_language'] = language
          item['date'] = online_date unless online_date.empty?
          item['date_basis'] = 'Online publication'
        end
        news.sort_by! { |n| n['date'].to_s }.reverse!
        writes[news_path] = news.to_yaml
      end
      group['updated_at'] = Time.now.getlocal('+08:00').strftime('%Y-%m-%d')
      writes[existing_path] = front.to_yaml + "---\n" + body
      writes[meta_path] = meta.to_yaml
      writes[group_path] = group.to_yaml
      transact(writes, originals, id)
      {paper: get(id), created: raw.empty?, news: publish_news}
    end

    def transact(writes, originals, id)
      writes.each_key do |filename|
        current = File.exist?(filename) ? File.binread(filename) : nil
        raise Error.new('文件在保存过程中发生了变化，请重新载入后重试。', 409) unless current == originals[filename]
      end
      backup = File.join(state_dir, 'backups', "#{Time.now.getlocal('+08:00').strftime('%Y%m%d-%H%M%S')}-#{id}-#{SecureRandom.hex(3)}")
      mkdir(backup)
      writes.each_key do |filename|
        next unless originals[filename]
        target = File.join(backup, Pathname.new(filename).relative_path_from(Pathname.new(root)).to_s)
        mkdir(File.dirname(target))
        File.binwrite(target, originals[filename])
      end
      File.write(File.join(backup, 'manifest.json'), JSON.pretty_generate({paper: id, files: writes.keys.map { |f| {path: Pathname.new(f).relative_path_from(Pathname.new(root)).to_s, existed: !originals[f].nil?} }}))
      staged = {}
      applied = []
      begin
        writes.each do |filename, bytes|
          mkdir(File.dirname(filename))
          temporary = "#{filename}.manager-#{SecureRandom.hex(6)}"
          File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0644) { |f| f.binmode; f.write(bytes); f.flush; f.fsync }
          staged[filename] = temporary
        end
        writes.each_key do |filename|
          File.rename(staged.fetch(filename), filename)
          applied << filename
        end
      rescue StandardError
        applied.reverse_each do |filename|
          originals[filename] ? File.binwrite(filename, originals[filename]) : File.delete(filename)
        end
        raise
      ensure
        staged.each_value { |f| File.delete(f) if File.exist?(f) }
      end
    end
  end
end
