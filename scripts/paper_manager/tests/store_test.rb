# Run: ruby scripts/paper_manager/tests/store_test.rb
require 'tmpdir'
require_relative '../store'

CHECKS = []
def check(name)
  yield
  CHECKS << name
end
def assert(value, description = 'Assertion failed')
  raise description unless value
end
def rejects(status = 422)
  begin
    yield
  rescue PaperManager::Error => error
    assert(error.status == status, "Expected #{status}, got #{error.status}: #{error}")
    return
  end
  raise 'Expected a validation error'
end

def snapshot(root)
  Dir.glob("#{root}/{_publications,_data,assets}/**/*", File::FNM_EXTGLOB).select { |p| File.file?(p) }.to_h { |p| [p, File.binread(p)] }
end
Dir.mktmpdir('arscm-paper-store-') do |root|
  FileUtils.mkdir_p(File.join(root, '_data'))
  File.write(File.join(root, '_config.yml'), "baseurl: ''\n")
  File.write(File.join(root, '_data/research.yml'), [{id: 'remote-sensing', label: {zh: '气溶胶遥感'}}].to_json)
  File.write(File.join(root, '_data/group.yml'), "name: keep-me\n")
  store = PaperManager::Store.new(root)
  data = {'title'=>'Test: aerosol retrieval', 'journal'=>'Test Journal', 'date'=>'2026-11-21', 'language'=>'en', 'url'=>'10.12345/test', 'code_url'=>'https://example.org/code', 'area'=>'remote-sensing', 'team_paper'=>true, 'selected'=>true, 'publish_news'=>true, 'online_date'=>'2026-11-20', 'authors'=>[{'name'=>'Haofan Wang','corresponding'=>false},{'name'=>'Yang Zhang','corresponding'=>true}]}
  pdf = {filename:'example.pdf',bytes:"%PDF-1.4\n1 0 obj<</Type/Catalog>>endobj\n%%EOF\n".b}
  result = store.save(data, pdf); paper = result[:paper]; id = paper[:id]
  check('create + PDF + direction + team + selected + publication news') do
    assert(result[:created] && result[:news] && paper[:team_paper] && paper[:selected] && paper[:has_news])
    assert(File.binread(store.path(paper[:pdf].delete_prefix('/'))) == pdf[:bytes])
    assert(paper[:url] == 'https://doi.org/10.12345/test')
    assert(store.load_yaml('_data/news.yml', []).first['paper_id'] == id)
    assert(store.load_yaml('_data/group.yml', {})['name'] == 'keep-me')
  end
  source = store.find(id)
  front, _, = store.front_matter(source)
  front['title'] = 'Test: aerosol retrieval'; front['custom'] = 'keep custom'; front['links']['Correction'] = 'https://example.org/correction'
  File.write(source, front.to_yaml + "---\nPreserve existing body.\n")
  metadata = store.load_yaml('_data/publication_meta.yml', {}); metadata[id]['summary'] = {'zh'=>'保留摘要'}; File.write(store.path('_data/publication_meta.yml'), metadata.to_yaml)
  paper = store.get(id); old_revision = paper[:revision]
  update = JSON.parse(JSON.generate(paper)).merge('title'=>'Updated paper title', 'selected'=>false, 'team_paper'=>false, 'publish_news'=>false)
  result = store.save(update)
  check('edit preserves body, unknown fields, PDF and metadata; syncs existing news') do
    front, body, = store.front_matter(source)
    assert(front['custom'] == 'keep custom' && front['links']['Correction'])
    assert(body == "Preserve existing body.\n")
    assert(result[:paper][:pdf] == paper[:pdf] && result[:paper][:code_url] == paper[:code_url])
    assert(store.load_yaml('_data/publication_meta.yml', {})[id]['summary']['zh'] == '保留摘要')
    assert(store.load_yaml('_data/news.yml', []).first['title'] == 'Updated paper title')
    assert(!result[:created] && !result[:paper][:team_paper])
  end
  check('stale edit and duplicate DOI rejected without mutation') do
    before = snapshot(root)
    rejects(409) { store.save(update) }
    rejects(409) { store.save(data.merge('title'=>'Duplicate DOI')) }
    assert(before == snapshot(root))
  end
  valid = data.merge('url'=>'10.12345/second', 'title'=>'Second paper', 'publish_news'=>false)
  check('invalid input rejected without mutation') do
    before = snapshot(root)
    [{'date'=>'2026-02-30'}, {'area'=>'unknown'}, {'url'=>'javascript:alert(1)'}, {'authors'=>[]}, {'authors'=>[{'name'=>'<script>', 'corresponding'=>false}]}, {'team_paper'=>'true'}, {'authors'=>[{'name'=>'Same', 'corresponding'=>false},{'name'=>'same', 'corresponding'=>true}]}].each { |change| rejects { store.save(valid.merge(change)) } }
    rejects { store.save(valid, {filename:'fake.pdf', bytes:'not a pdf'}) }
    rejects { store.save(valid, {filename:'fake.html', bytes:pdf[:bytes]}) }
    rejects { store.save(valid, {filename:'huge.pdf', bytes:'%PDF-' + 'a' * PaperManager::Store::MAX_PDF}) }
    rejects { store.get('../outside') }
    assert(before == snapshot(root))
  end
  check('PDF replacement keeps original file and creates a fresh link') do
    current = store.get(id); old_pdf = current[:pdf]
    update = JSON.parse(JSON.generate(current)).merge('publish_news'=>true)
    replacement = store.save(update, pdf)[:paper]
    assert(old_pdf != replacement[:pdf] && File.file?(store.path(old_pdf.delete_prefix('/'))))
    assert(File.file?(store.path(replacement[:pdf].delete_prefix('/'))))
  end
  check('Chinese paper without news; re-edit does not duplicate news') do
    chinese = valid.merge('title'=>'中文测试论文', 'language'=>'zh', 'authors'=>[{'name'=>'王浩帆','corresponding'=>true}])
    result = store.save(chinese)
    assert(!result[:paper][:has_news] && result[:paper][:language] == 'zh')
    assert(store.load_yaml('_data/news.yml', []).size == 1)
    assert(store.all.size == 2)
  end
  check('partial write failure rolls back all publication/data/PDF changes') do
    before = snapshot(root)
    class << File
      alias_method :original_manager_test_rename, :rename
      def rename(source, destination)
        if destination.end_with?('/_data/publication_meta.yml')
          raise IOError, 'Simulated write failure'
        end
        original_manager_test_rename(source, destination)
      end
    end
    begin
      begin
        store.save(valid.merge('title'=>'Rollback paper', 'url'=>'10.12345/rollback'), pdf)
        raise 'Expected failure'
      rescue IOError
      end
    ensure
      class << File
        alias_method :rename, :original_manager_test_rename
        remove_method :original_manager_test_rename
      end
    end
    assert(before == snapshot(root))
    assert(Dir.glob(root + '/**/*.manager-*').empty?)
  end
  check('backups contain originals and mutation manifest') do
    manifests = Dir.glob(store.state_dir + '/backups/*/manifest.json')
    assert(manifests.size >= 5)
    assert(manifests.any? { |file| JSON.parse(File.read(file))['files'].any? { |entry| entry['existed'] && entry['path'].start_with?('_publications/') } })
  end
  check('online date is required for news and cannot fall back to print date') do
    before = snapshot(root)
    rejects { store.save(valid.merge('publish_news'=>true, 'online_date'=>'', 'date'=>'2026-10-20')) }
    assert(before == snapshot(root))
  end
  check('automatic team rule and manual overrides persist; news uses online date') do
    automatic = valid.merge('title'=>'Auto membership', 'url'=>'10.12345/auto', 'team_paper'=>false, 'team_paper_mode'=>'auto', 'publish_news'=>true, 'online_date'=>'2026-10-01', 'date'=>'2026-11-01')
    paper = store.save(automatic)[:paper]
    assert(paper[:team_paper] && paper[:team_paper_mode]=='auto')
    news = store.load_yaml('_data/news.yml', []).find { |n| n['paper_id']==paper[:id] }
    assert(news['date']=='2026-10-01' && news['date_basis']=='Online publication')
    change = JSON.parse(JSON.generate(paper)).merge('publish_news'=>true, 'team_paper_mode'=>'manual', 'team_paper'=>false, 'online_date'=>'2026-10-02', 'corresponding_manual'=>{'yangzhang'=>false})
    edited = store.save(change)[:paper]
    assert(!edited[:team_paper] && edited[:team_paper_mode]=='manual' && !edited[:authors].last[:corresponding])
    assert(edited[:corresponding_manual]['yangzhang']==false)
    assert(store.load_yaml('_data/news.yml', []).find { |n| n['paper_id']==paper[:id] }['date']=='2026-10-02')
  end
  check('Liu correspondence drives team/news eligibility while manual decisions persist') do
    assert(store.bootstrap[:team_names].include?('zhihongliu'))
    payload = valid.merge('title'=>'Liu correspondence', 'url'=>'10.12345/liu', 'team_paper'=>false, 'team_paper_mode'=>'auto', 'publish_news'=>true, 'authors'=>[{'name'=>'Another Author','corresponding'=>false},{'name'=>'Zhihong Liu','corresponding'=>true}])
    paper = store.save(payload)[:paper]
    assert(paper[:team_paper] && paper[:has_news] && paper[:team_paper_mode]=='auto')
    news = store.load_yaml('_data/news.yml', []).find { |n| n['paper_id']==paper[:id] }
    assert(news['date']==payload['online_date'])
    edit = ->(current, changes) { store.save(JSON.parse(JSON.generate(current)).merge('publish_news'=>true).merge(changes))[:paper] }
    paper = edit.call(paper, {'team_paper_mode'=>'manual', 'team_paper'=>false})
    assert(!store.get(paper[:id])[:team_paper] && paper[:team_paper_mode]=='manual')
    paper = edit.call(paper, {'team_paper_mode'=>'auto'})
    assert(paper[:team_paper])
    paper = edit.call(paper, {'corresponding_manual'=>{'zhihongliu'=>false}})
    assert(!paper[:team_paper] && !paper[:authors].last[:corresponding])
    paper = edit.call(paper, {'team_paper_mode'=>'manual', 'team_paper'=>true})
    assert(store.get(paper[:id])[:team_paper] && paper[:team_paper_mode]=='manual')
  end
  check('symlink destinations rejected') do
    File.symlink('/tmp', File.join(root, 'outside'))
    rejects { store.path('outside/file.md') }
  end
end
puts JSON.pretty_generate({passed: CHECKS.size, checks: CHECKS})
