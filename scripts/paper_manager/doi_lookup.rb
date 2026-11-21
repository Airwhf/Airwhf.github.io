# frozen_string_literal: true
require 'net/http'
require 'timeout'
require_relative 'store'

module PaperManager
  # Read only: retrieve a single Crossref record; no publisher scraping or file writes.
  class DoiLookup
    MAX_RESPONSE = 2 * 1024 * 1024
    DATE_FIELDS = {'published-online'=>'在线发表日期', 'published-print'=>'正式出版日期', 'published'=>'发表日期', 'issued'=>'发表日期'}.freeze

    def normalize(value)
      raise Error, '请输入 DOI 编号或 doi.org 链接。' unless value.is_a?(String) && value.bytesize <= 2000
      doi = value.strip.sub(/\Adoi:\s*/i, '')
      if doi.match?(%r{\Ahttps?://}i)
        uri = URI.parse(doi)
        raise Error, '自动填写需要 DOI 编号或 doi.org 链接；其他原文链接请手动录入。' unless %w[doi.org dx.doi.org www.doi.org].include?(uri.host&.downcase) && !uri.userinfo
        doi = URI::DEFAULT_PARSER.unescape(uri.path.sub(%r{\A/}, ''))
      end
      raise Error, 'DOI 格式不正确，例如 10.5194/acp-24-11521-2024。' unless doi.match?(%r{\A10\.\d{4,9}/[^\s<>\x00-\x1f\x7f]+\z})
      doi.downcase
    rescue URI::InvalidURIError
      raise Error, 'DOI 链接格式不正确，请检查后重试。'
    end

    def lookup(value)
      doi = normalize(value)
      metadata(fetch(doi), doi)
    rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error
      raise Error.new('DOI 查询超时，请稍后重试，也可以继续手动填写。', 504)
    rescue SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
      raise Error.new('暂时无法连接 DOI 服务，请检查网络后重试。已填写的内容会保留。', 502)
    end

    def fetch(doi)
      # The host is fixed, and redirects are not followed. User input is only a path component.
      uri = URI('https://api.crossref.org/works/' + URI.encode_www_form_component(doi).gsub('+', '%20'))
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = 5
      http.read_timeout = 10
      http.write_timeout = 5
      http.max_retries = 0
      request = Net::HTTP::Get.new(uri.request_uri, {'Accept'=>'application/json', 'User-Agent'=>'ARSCM-Paper-Manager/1.0 (local publication metadata lookup)'})
      body = ''.b
      Timeout.timeout(18) do
        http.request(request) do |response|
          case response.code.to_i
          when 200
            response.read_body do |chunk|
              raise Error.new('DOI 服务返回的数据过大，请手动填写。', 502) if body.bytesize + chunk.bytesize > MAX_RESPONSE
              body << chunk
            end
          when 404
            raise Error.new('未找到该 DOI 的 Crossref 记录。请检查 DOI；新发表论文可能尚未收录，也可手动填写。', 404)
          when 429
            raise Error.new('DOI 服务暂时限流，请稍后重试。', 503)
          else
            raise Error.new('DOI 服务暂时不可用，请稍后重试或手动填写。', 502)
          end
        end
      end
      parsed = JSON.parse(body.force_encoding('UTF-8'))
      raise Error.new('DOI 服务返回的数据格式异常，请稍后重试。', 502) unless parsed.is_a?(Hash) && parsed['message'].is_a?(Hash)
      parsed['message']
    rescue JSON::ParserError, EncodingError
      raise Error.new('DOI 服务返回的数据格式异常，请稍后重试。', 502)
    end

    def plain(value)
      return '' unless value.is_a?(String)
      CGI.unescapeHTML(value).gsub(/<[^>]*>/, '').gsub(/[\x00-\x1f\x7f]/, ' ').gsub(/\s+/, ' ').strip
    end

    def first_text(value)
      plain(value.is_a?(Array) ? value.find { |v| v.is_a?(String) && !v.strip.empty? } : value)
    end

    def publication_date(work)
      partial = nil
      DATE_FIELDS.each do |key, label|
        parts = work[key].is_a?(Hash) && work[key]['date-parts'].is_a?(Array) ? work[key]['date-parts'].first : nil
        next unless parts.is_a?(Array) && parts.size.between?(1, 3) && parts.all? { |p| p.is_a?(Integer) } && parts[0].between?(1900, 2200)
        if parts.size == 3
          begin
            return {value: Date.new(*parts).iso8601, label: label, partial: nil}
          rescue Date::Error
            next
          end
        end
        next if parts.size == 2 && !parts[1].between?(1, 12)
        partial ||= {value: '', label: label, partial: parts.map.with_index { |p,i| i.zero? ? p.to_s : format('%02d',p) }.join('-')}
      end
      partial || {value: '', label: nil, partial: nil}
    end

    def metadata(work, doi)
      raise Error.new('DOI 服务返回了不匹配的记录，请手动核对。', 502) unless work.is_a?(Hash) && work['DOI'].to_s.downcase == doi.downcase
      notes = []
      title = first_text(work['title'])
      journal = first_text(work['container-title'])
      title = '' if title.size > 1000
      journal = '' if journal.size > 300
      notes << '未取得完整题名，请手动填写。' if title.empty?
      notes << '未取得期刊名称，请手动填写。' if journal.empty?
      original_authors = work['author']
      authors = original_authors.is_a?(Array) ? original_authors.map do |author|
        next unless author.is_a?(Hash)
        given, family = plain(author['given']), plain(author['family'])
        name = if !given.empty? && !family.empty? && (family + given).match?(/\A\p{Han}+\z/)
          family + given
        else
          [given, family].reject(&:empty?).join(' ')
        end
        name = plain(author['name']) if name.empty?
        next if name.empty? || name.size > 150
        {name: name, corresponding: false}
      end : []
      if authors.empty? || authors.include?(nil) || authors.size > 100
        authors = []
        notes << '作者信息不完整，请按论文原文填写完整作者列表。'
      end
      date = publication_date(work)
      online = publication_date({'published-online' => work['published-online']})
      if date[:value].empty?
        notes << (date[:partial] ? "来源仅提供#{date[:label]} #{date[:partial]}，请补全具体日期。" : '未取得发表日期，请手动填写；不会使用 DOI 注册日期代替。')
      end
      language = work['language'].to_s.downcase
      language = if language == 'en' || language.start_with?('en-')
        'en'
      elsif language == 'zh' || language.start_with?('zh-')
        'zh'
      end
      {doi: doi, url: 'https://doi.org/' + doi, title: title, journal: journal, authors: authors,
       online_date: online[:value], online_date_evidence: online[:value].empty? ? '' : "Crossref published-online: #{online[:value]}",
       date: date[:value], date_label: date[:label], language: language, source: 'Crossref',
       source_url: 'https://api.crossref.org/works/' + URI.encode_www_form_component(doi), notes: notes}
    end
  end
end
