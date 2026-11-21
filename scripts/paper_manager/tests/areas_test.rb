require 'tmpdir'
require_relative '../news_store'
def assert(value); raise 'Assertion failed' unless value; end
Dir.mktmpdir('arscm-areas-') do |root|
  FileUtils.mkdir_p(root+'/_data')
  File.write(root+'/_data/research.yml', %w[remote-sensing air-quality modeling].map { |id| {'id'=>id} }.to_yaml)
  store = PaperManager::Store.new(root)
  payload = {'title'=>'Multi-area test', 'journal'=>'Journal', 'date'=>'2026-11-21', 'online_date'=>'2026-10-01', 'language'=>'en', 'url'=>'10.1234/multi', 'area'=>'remote-sensing', 'team_paper'=>true, 'selected'=>true, 'publish_news'=>true, 'authors'=>[{'name'=>'Haofan Wang','corresponding'=>false}]}
  paper = store.save(payload)[:paper]
  id = paper[:id]
  # Simulate the metadata used by all pre-existing records.
  meta = store.load_yaml('_data/publication_meta.yml', {}); meta[id].delete('areas'); meta[id]['area']='remote-sensing'
  File.write(root+'/_data/publication_meta.yml',meta.to_yaml)
  legacy = store.get(id)
  assert(legacy[:areas]==['remote-sensing'])
  update = JSON.parse(JSON.generate(legacy)).merge('areas'=>%w[modeling air-quality], 'publish_news'=>true)
  result = store.save(update)[:paper]
  assert(result[:areas]==%w[air-quality modeling])
  meta = store.load_yaml('_data/publication_meta.yml', {})[id]
  assert(meta['areas']==%w[air-quality modeling] && !meta.key?('area'))
  assert(store.all_news.first[:visible] && store.all_news.first[:date]=='2026-10-01')
  update = JSON.parse(JSON.generate(result)).merge('publish_news'=>true)
  before = File.read(root+'/_data/publication_meta.yml')
  [[], 'air-quality', nil, ['unknown'], [false], ['air-quality', 'unknown']].each do |invalid|
    begin
      store.save(update.merge('areas'=>invalid))
      raise 'Expected invalid areas to be rejected'
    rescue PaperManager::Error => e
      assert(e.status==422)
    end
  end
  assert(File.read(root+'/_data/publication_meta.yml')==before)
  deduped = store.save(update.merge('areas'=>%w[air-quality air-quality]))[:paper]
  assert(deduped[:areas]==['air-quality'])
  assert(store.all.size==1 && store.all_news.size==1)
end
puts 'Passed: legacy fallback, multi-tag roundtrip, canonical metadata, invalid/empty rejection, deduplication, unchanged news date and paper count.'
