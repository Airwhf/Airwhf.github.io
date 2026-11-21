# frozen_string_literal: true
require 'tmpdir'
require 'timeout'
require_relative 'doi_lookup'
require_relative 'author_rules'

module PaperManager
  class PdfInspector
    MAX_TEXT = 512 * 1024
    LABEL = /(?:Correspondence(?:\s+to)?|Corresponding\s+authors?|通讯作者|通信作者|联系作者)/i
    MONTH = '(?:January|February|March|April|May|June|July|August|September|October|November|December|Jan\.?|Feb\.?|Mar\.?|Apr\.?|Jun\.?|Jul\.?|Aug\.?|Sep\.?|Sept\.?|Oct\.?|Nov\.?|Dec\.?)'
    DATE = /(?:\d{1,2}\s+#{MONTH}\s+\d{4}|#{MONTH}\s+\d{1,2},?\s+\d{4}|\d{4}[-\/.]\d{1,2}[-\/.]\d{1,2}|\d{4}年\s*\d{1,2}月\s*\d{1,2}日)/i
    ONLINE = /(?:Available\s+online|(?:First\s+)?Published\s+online|Online\s+publication(?:\s+date)?|First\s+online|网络首发(?:日期|时间)?|在线发表(?:日期|时间)?)\s*[:：]?\s*(#{DATE})/i

    def self.executable
      candidates = [ENV['PAPER_MANAGER_PDFTOTEXT']]
      candidates += ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).map { |dir| File.join(dir, 'pdftotext') }
      candidates += Dir.glob(File.join(Dir.home, '.cache/codex-runtimes/*/dependencies/native/poppler/{poppler/bin,bin}/pdftotext')).sort
      candidates.compact.find { |file| File.file?(file) && File.executable?(file) }
    end

    def extract(bytes)
      exe = self.class.executable
      raise Error.new('尚未找到 PDF 文字提取工具。请安装 Poppler，或手动核对通讯作者与 online 日期。', 503) unless exe
      Dir.mktmpdir('arscm-paper-pdf-') do |dir|
        input, output, log = %w[paper.pdf text.txt extract.log].map { |name| File.join(dir, name) }
        File.binwrite(input, bytes)
        pid = Process.spawn(exe, '-f', '1', '-l', '4', '-layout', '-enc', 'UTF-8', input, output, out: File::NULL, err: log, pgroup: true)
        begin
          _, status = Timeout.timeout(12) { Process.wait2(pid) }
        rescue Timeout::Error
          begin; Process.kill('KILL', -pid); rescue Errno::ESRCH; end
          begin; Process.wait(pid); rescue Errno::ECHILD; end
          raise Error.new('PDF 解析超时，请换用文字版 PDF，或手动填写。', 504)
        end
        raise Error, 'PDF 无法读取，可能已加密或文件损坏；请换用可复制文字的 PDF。' unless status.success? && File.file?(output)
        raise Error, 'PDF 前几页的文字过多，请手动核对作者信息。' if File.size(output) > MAX_TEXT
        File.read(output, encoding: 'UTF-8').scrub.unicode_normalize(:nfkc).delete("\u00ad").tr("\u00a0", ' ')
      end
    rescue Errno::ENOENT, Errno::EACCES
      raise Error.new('PDF 文字提取工具无法运行，请检查 Poppler 安装。', 503)
    end

    def inspect(upload, authors:, doi: '')
      raise Error, '请选择 PDF 文件。' unless upload && upload[:bytes].is_a?(String)
      raise Error, 'PDF 最大为 25 MB。' if upload[:bytes].bytesize > Store::MAX_PDF
      raise Error, '请选择有效的 PDF 文件。' unless upload[:filename].to_s.downcase.end_with?('.pdf') && upload[:bytes].start_with?('%PDF-')
      raise Error, '作者列表格式无效。' unless authors.is_a?(Array) && authors.size <= 100 && authors.all? { |a| a.is_a?(Hash) && a['name'].is_a?(String) && a['name'].size <= 150 }
      result = analyze(extract(upload[:bytes]), authors.map { |a| a['name'].strip }.reject(&:empty?), doi)
      result[:sha256] = Digest::SHA256.hexdigest(upload[:bytes])
      result
    end

    def name_pattern(name)
      tokens = name.unicode_normalize(:nfkc).split(/\s+/).map { |part| Regexp.escape(part) }
      /(?<![\p{L}])#{tokens.join('\s+')} (?![\p{L}])/ix
    end

    def compact(value)
      value.gsub(/\s+/, ' ').strip[0, 500]
    end

    def analyze(text, names, expected = '')
      notes, found, dates = [], [], []
      pages = text.split("\f").first(4)
      normalized_expected = begin; DoiLookup.new.normalize(expected); rescue Error; nil; end
      pdf_doi = pages.first.to_s[%r{(?:https?://(?:dx\.)?doi\.org/|doi\s*:\s*)(10\.\d{4,9}/[^\s<>]+)}i, 1]&.sub(/[.,;]+\z/, '')&.downcase
      if normalized_expected && pdf_doi && normalized_expected != pdf_doi
        raise Error, "PDF 中的 DOI（#{pdf_doi}）与当前论文不一致，未应用识别结果。"
      end
      if text.gsub(/\s+/, '').length < 80
        notes << 'PDF 中没有足够的可提取文字，可能为扫描件；请手动核对通讯作者和 online 日期。'
      end
      pages.each_with_index do |page, page_index|
        # Search only front matter and explicit correspondence blocks; never infer from a general email list.
        lines = page.lines
        snippets = []
        lines.each_with_index do |line, index|
          next unless line.match?(LABEL)
          next unless line.match?(/^\s*(?:[*†‡✉]+\s*)?#{LABEL}[.:：\s]/i)
          block = [line]
          lines[(index + 1), 3].to_a.each do |next_line|
            break if next_line.strip.empty? || next_line.match?(/Received|Accepted|Published|https?:\/\/doi/i)
            block << next_line
          end
          snippets << [block.join, line]
        end
        snippets.each do |block, first_line|
          names.each do |name|
            if block.match?(name_pattern(name))
              found << {name: name, page: page_index + 1, evidence: compact(block), method: 'explicit-name'}
            end
          end
          # Initials are used only inside a labelled correspondence block, and only if unambiguous.
          block.scan(/\(([A-Z][\w.\s-]*\s+[A-Z][\p{L}'-]+)\)/).flatten.each do |short|
            candidates = names.select do |name|
              parts = name.split
              parts.size > 1 && AuthorRules.key(short) == AuthorRules.key(parts[0...-1].map { |part| part[0] }.join + parts.last)
            end
            found << {name: candidates.first, page: page_index + 1, evidence: compact(block), method: 'correspondence-initials'} if candidates.size == 1
          end
        end
        markers = snippets.filter_map { |_block, first| first[/^\s*([*†‡✉]+)\s*#{LABEL}/i, 1] }.join.chars.uniq
        header = page.split(/\bAbstract\b|摘要|H\s+I\s+G\s+H\s+L\s+I\s+G\s+H\s+T\s+S|A\s+R\s+T\s+I\s+C\s+L\s+E\s+I\s+N\s+F\s+O/i).first.to_s[0, 6500]
        positions = names.filter_map do |name|
          match = header.match(name_pattern(name))
          [name, match.begin(0), match.end(0)] if match
        end.sort_by { |entry| entry[1] }
        if positions.size >= [2, names.size].min && !markers.empty?
          positions.each_with_index do |(name, start, finish), index|
            stop = [positions[index+1]&.[](1) || finish+45, finish+45].min
            suffix = header[finish...stop]
            marker = suffix[/\A[\s,a-zA-Z0-9]*([*†‡✉])/, 1]
            next unless marker && markers.include?(marker)
            found << {name: name, page: page_index+1, evidence: compact(header[start...stop]) + "；#{marker} Corresponding author", method: 'matched-footnote'}
          end
        end
        page.scan(ONLINE) do
          match = Regexp.last_match
          date_text = match[1]
          begin
            date = if date_text.match?(/年/)
              Date.strptime(date_text.gsub(/\s/, ''), '%Y年%m月%d日')
            else
              Date.parse(date_text)
            end
            dates << {date: date.iso8601, page: page_index+1, evidence: compact(match[0])} if date.year.between?(1900,2200)
          rescue Date::Error
          end
        end
      end
      found.uniq! { |item| AuthorRules.key(item[:name]) }
      dates.uniq! { |item| item[:date] }
      notes << '未明确识别出通讯作者，请按原文手动勾选；未识别到不代表没有通讯作者。' if found.empty?
      notes << '未找到明确的 online 日期，请用 DOI 查询或按期刊原文补充。' if dates.empty?
      notes << 'PDF 中出现多个不同的 online 日期，请手动核对。' if dates.size > 1
      notes << '先导入或填写完整作者列表，再点击重新识别通讯作者。' if names.empty?
      {corresponding: found, online_date: dates.size == 1 ? dates.first[:date] : '', online_evidence: dates.size == 1 ? dates.first : nil,
       online_candidates: dates, doi: pdf_doi, notes: notes, pages_checked: pages.size}
    end
  end
end
