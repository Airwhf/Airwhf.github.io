# frozen_string_literal: true
require_relative 'store'

module PaperManager
  class Store
    NEWS_CATEGORIES = {'award' => ['获奖荣誉', 'Awards'], 'event' => ['学术活动', 'Events'], 'update' => ['团队动态', 'Group updates']}.freeze

    def news_record(item, papers)
      paper = papers.find { |p| p[:id] == item['paper_id'] }
      publication = !item['paper_id'].to_s.empty? || !item['journal'].to_s.empty?
      eligible = !publication || (paper && paper[:team_paper])
      online = paper && paper[:online_date]
      reason = if publication && !paper
        '关联论文不存在，暂不展示'
      elsif publication && !paper[:team_paper]
        '非团队文章，仅在成员个人介绍中展示'
      elsif item['published'] == false
        '已隐藏'
      else
        ''
      end
      {
        id: item['id'], kind: publication ? 'publication' : 'update', paper_id: item['paper_id'] || '',
        title: publication && paper ? paper[:title] : plain(item['title']),
        date: publication && !online.to_s.empty? ? online : item['date'].to_s,
        journal: paper ? paper[:journal] : item['journal'].to_s,
        href: publication && paper ? paper[:url] : item['href'].to_s,
        body: item['body'].to_s, category: item['category'].to_s,
        category_key: NEWS_CATEGORIES.find { |_, labels| labels.first == item['category'] }&.first || 'update',
        published: item['published'] != false, featured: item['featured'] != false,
        eligible: !!eligible, visible: !!eligible && item['published'] != false, hidden_reason: reason,
        revision: Digest::SHA256.hexdigest(JSON.generate(item) + (paper ? paper[:revision] : ''))
      }
    end

    def all_news
      papers = all
      load_yaml('_data/news.yml', []).map { |item| news_record(item, papers) }.sort_by { |item| [item[:date], item[:id].to_s] }.reverse
    end

    def get_news(id)
      validate_id(id)
      matches = all_news.select { |item| item[:id] == id }
      raise Error.new('没有找到这条新闻，请刷新列表。', 404) if matches.empty?
      raise Error.new('存在重复新闻编号，请先检查新闻数据。', 409) if matches.size > 1
      matches.first
    end

    def save_news(input)
      raise Error, '新闻信息格式无效。' unless input.is_a?(Hash)
      with_write_lock { save_news_locked(input) }
    end

    def save_news_locked(input)
      news_path, group_path = path('_data/news.yml'), path('_data/group.yml')
      originals = [news_path, group_path].to_h { |file| [file, File.exist?(file) ? File.binread(file) : nil] }
      news, papers = load_yaml(news_path, []), all
      id = input['id']
      previous = id.to_s.empty? ? nil : get_news(id)
      raise Error.new('这条新闻或关联论文已被修改，请重新载入后保存。', 409) if previous && previous[:revision] != input['revision']
      item = previous ? news.find { |n| n['id'] == id }.dup : {}
      kind = field(input, 'kind', max: 20)
      raise Error, '请选择论文发表或其他动态。' unless %w[publication update].include?(kind)
      raise Error, '已有新闻的类型不能更改，请新增对应类型的新闻。' if previous && previous[:kind] != kind
      published, featured = boolean(input, 'published'), boolean(input, 'featured')
      if kind == 'publication'
        paper_id = field(input, 'paper_id', max: 150)
        paper = papers.find { |p| p[:id] == paper_id }
        raise Error, '请选择已保存的团队文章。' unless paper
        unless paper[:team_paper]
          raise Error, '非团队文章不能在新闻中展示；请先在论文管理中核对团队归属。' unless previous && previous[:paper_id] == paper_id && !published
        end
        raise Error.new('这篇论文已有发表动态，请编辑已有条目。', 409) if news.any? { |n| n['paper_id'] == paper_id && n['id'] != id }
        online = paper[:online_date].to_s
        raise Error, '关联论文缺少 online 日期，请先在论文管理中补充。' if published && online.empty?
        date = online.empty? ? (previous ? previous[:date] : '') : date_field({'date' => online}, 'date')
        item.merge!('paper_id'=>paper_id, 'title'=>paper[:title], 'journal'=>paper[:journal], 'href'=>paper[:url], 'article_language'=>paper[:language], 'date'=>date, 'date_basis'=>'Online publication', 'category'=>'论文发表', 'category_en'=>'Publication')
      else
        category = field(input, 'category_key', max: 20)
        raise Error, '请选择动态类别。' unless NEWS_CATEGORIES.key?(category)
        item.merge!('title'=>field(input, 'title', max: 1000), 'date'=>date_field(input, 'date'), 'body'=>field(input, 'body', max: 3000, required: false), 'href'=>link(field(input, 'href', max: 2000, required: false), optional: true), 'category'=>NEWS_CATEGORIES[category][0], 'category_en'=>NEWS_CATEGORIES[category][1])
      end
      item['id'] = id = "news-#{SecureRandom.hex(8)}" unless previous
      item['published'], item['featured'] = published, featured
      news = news.reject { |n| n['id'] == id }.push(item).sort_by { |n| n['date'].to_s }.reverse
      group = load_yaml(group_path, {})
      group['updated_at'] = Time.now.getlocal('+08:00').strftime('%Y-%m-%d')
      transact({news_path=>news.to_yaml, group_path=>group.to_yaml}, originals, id)
      {item: get_news(id), created: previous.nil?}
    end
  end
end
