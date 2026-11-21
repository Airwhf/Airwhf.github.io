require 'tmpdir'
require_relative '../news_store'
checks = []
def assert(value); raise 'Assertion failed' unless value; end
def rejects(status = 422)
  yield
  raise 'Expected rejection'
rescue PaperManager::Error => error
  assert(error.status == status)
end
def input(record); JSON.parse(JSON.generate(record)); end
Dir.mktmpdir('arscm-news-store-') do |root|
  FileUtils.mkdir_p(root + '/_data')
  File.write(root + '/_data/research.yml', [{'id'=>'remote-sensing'}].to_yaml)
  store = PaperManager::Store.new(root)
  data = {'title'=>'Team paper', 'journal'=>'Journal', 'date'=>'2026-11-20', 'online_date'=>'2026-10-01', 'language'=>'en', 'url'=>'10.1234/team', 'area'=>'remote-sensing', 'team_paper'=>true, 'selected'=>true, 'publish_news'=>true, 'authors'=>[{'name'=>'Haofan Wang', 'corresponding'=>false}]}
  team = store.save(data)[:paper]
  other = store.save(data.merge('title'=>'Coauthored paper', 'url'=>'10.1234/other', 'team_paper'=>false, 'online_date'=>''))[:paper]
  assert(!other[:has_news] && store.all_news.size == 1)
  checks << 'Non-team paper does not create news, even if requested; no online date required'
  news = store.all_news.first
  assert(news[:visible] && news[:date]=='2026-10-01')
  hidden = store.save_news(input(news).merge('published'=>false))[:item]
  assert(!hidden[:visible] && hidden[:title] == team[:title])
  rejects(409) { store.save_news(input(news)) }
  checks << 'Hide preserves record; stale news edits rejected'
  stale_paper = team
  rejects(409) { store.save(input(stale_paper).merge('publish_news'=>true)) }
  team = store.get(team[:id])
  store.save(input(team).merge('publish_news'=>true, 'title'=>'Revised team title', 'online_date'=>'2026-10-02'))
  synced = store.all_news.first
  assert(!synced[:visible] && synced[:title]=='Revised team title' && synced[:date]=='2026-10-02')
  rejects(409) { store.save_news(input(hidden).merge('published'=>true)) }
  checks << 'Paper edits sync news without re-enabling hidden records; cross-editor conflicts rejected'
  visible = store.save_news(input(synced).merge('published'=>true, 'featured'=>false, 'title'=>'Wrong title', 'date'=>'2000-01-01'))[:item]
  assert(visible[:visible] && !visible[:featured] && visible[:title]=='Revised team title' && visible[:date]=='2026-10-02')
  rejects(409) { store.save_news({'kind'=>'publication','paper_id'=>team[:id], 'published'=>true,'featured'=>true}) }
  checks << 'Publication metadata/date cannot diverge from paper; duplicate news rejected'
  team = store.get(team[:id]); store.save(input(team).merge('team_paper'=>false, 'publish_news'=>false, 'online_date'=>''))
  blocked = store.all_news.first
  assert(!blocked[:visible] && !blocked[:eligible])
  rejects { store.save_news(input(blocked).merge('published'=>true)) }
  assert(!store.save_news(input(blocked).merge('published'=>false))[:item][:visible])
  rejects { store.save_news({'kind'=>'publication','paper_id'=>other[:id], 'published'=>true,'featured'=>true}) }
  checks << 'Revoked team membership hides existing news and prevents new public news'
  update = {'kind'=>'update','title'=>'获得测试奖项','date'=>'2026-11-21','category_key'=>'award','body'=>"获奖说明\n第二行",'href'=>'','published'=>true,'featured'=>true}
  award = store.save_news(update)[:item]
  assert(award[:visible] && award[:category]=='获奖荣誉' && award[:href]=='')
  assert(store.save_news(input(award).merge('published'=>false))[:item][:visible]==false)
  checks << 'Manual award/event news supports optional link, text, hide and home selection'
  before = File.binread(root+'/_data/news.yml')
  [{'date'=>'2026-02-30'}, {'href'=>'javascript:alert(1)'}, {'title'=>'<script>'}, {'published'=>'yes'}, {'kind'=>'unknown'}, {'category_key'=>'invalid'}].each { |change| rejects { store.save_news(update.merge(change)) } }
  rejects { store.save_news(input(award).merge('kind'=>'publication', 'revision'=>store.get_news(award[:id])[:revision])) }
  assert(File.binread(root+'/_data/news.yml')==before)
  checks << 'Invalid date/link/HTML/category/type rejected without mutation'
  another = store.save(data.merge('title'=>'Draft paper','url'=>'10.1234/draft','publish_news'=>false,'online_date'=>''))[:paper]
  draft = store.save_news({'kind'=>'publication', 'paper_id'=>another[:id], 'published'=>false,'featured'=>true})[:item]
  assert(!draft[:visible] && draft[:date]=='')
  rejects { store.save_news(input(draft).merge('published'=>true)) }
  assert(Dir.glob(store.state_dir+'/backups/*/manifest.json').any?)
  checks << 'Missing online date allows hidden draft only; news changes are backed up'
end
puts JSON.pretty_generate({passed:checks.size,checks:checks})
