# Run: ruby scripts/paper_manager/tests/doi_lookup_test.rb
require_relative '../doi_lookup'
checks = []
def assert(value)
  raise 'Assertion failed' unless value
end
def rejects
  begin
    yield
  rescue PaperManager::Error
    return
  end
  raise 'Expected a validation error'
end
lookup = PaperManager::DoiLookup.new
doi = '10.1234/example.test'
['10.1234/Example.Test', 'doi: 10.1234/Example.Test', 'https://doi.org/10.1234%2FExample.Test?ref=link', 'http://dx.doi.org/10.1234/Example.Test'].each { |value| assert(lookup.normalize(value) == doi) }
assert(lookup.normalize('https://doi.org/10.1234/a+b') == '10.1234/a+b')
checks << 'Normalize DOI, URL, prefix, escaped slash and literal plus'
[nil, [], 'https://example.org/10.1234/test', 'https://user@doi.org/10.1234/test', 'https://doi.org/10.1234/x%0D%0Atest', '10.1234/', 'not a doi'].each { |value| rejects { lookup.normalize(value) } }
checks << 'Reject invalid input and arbitrary websites'
work = {'DOI'=>doi,'title'=>['Aerosol <i>retrieval</i> &amp; O<sub>3</sub>'],'container-title'=>['Atmospheric Journal'],'author'=>[{'given'=>'Haofan','family'=>'Wang'},{'given'=>'Yang','family'=>'Zhang'}], 'published-online'=>{'date-parts'=>[[2026,5,12]]},'published-print'=>{'date-parts'=>[[2026,8,1]]}, 'language'=>'en'}
result = lookup.metadata(work,doi)
assert(result[:title]=='Aerosol retrieval & O3' && result[:journal]=='Atmospheric Journal')
assert(result[:authors].map { |a| a[:name] }==['Haofan Wang','Yang Zhang'])
assert(result[:authors].all? { |a| a[:corresponding]==false })
assert(result[:online_date]=='2026-05-12')
assert(result[:date]=='2026-05-12' && result[:date_label]=='在线发表日期')
checks << 'Import clean titles and ordered authors; prefer online publication date'
work['author']=[{'family'=>'王','given'=>'浩帆'},{'name'=>'Aerosol Research Consortium'}];work['language']='zh-CN'
result=lookup.metadata(work,doi)
assert(result[:authors].map { |a| a[:name] }==['王浩帆','Aerosol Research Consortium'] && result[:language]=='zh')
checks << 'Preserve Chinese names and collective authors'
partial={'DOI'=>doi,'published-print'=>{'date-parts'=>[[2024,8]]},'created'=>{'date-parts'=>[[2024,5,22]]}}
result=lookup.metadata(partial,doi)
assert(result[:online_date].empty?)
assert(result[:date].empty? && result[:notes].any? { |n| n.include?('2024-08') })
assert(result[:title].empty? && result[:authors].empty?)
checks << 'Never invent a day or use DOI registration dates'
invalid={'published-online'=>{'date-parts'=>[[2026,2,30]]}, 'published-print'=>{'date-parts'=>[[2026,3,20]]}}
assert(lookup.publication_date(invalid)[:value]=='2026-03-20')
['bad',{'date-parts'=>[nil]},{'date-parts'=>[['2026',1,1]]}].each { |value| assert(lookup.publication_date({'published'=>value})[:value]=='') }
checks << 'Invalid dates are skipped safely; complete publication fallback works'
result=lookup.metadata(work.merge('author'=>[{'given'=>'Haofan','family'=>'Wang'},{}]),doi)
assert(result[:authors].empty? && result[:notes].any? { |n| n.include?('作者信息不完整') })
rejects { lookup.metadata(work,'10.1234/different') }
checks << 'Incomplete author lists and mismatched DOI are not silently accepted'
timeout_lookup=PaperManager::DoiLookup.new
def timeout_lookup.fetch(_doi); raise Net::ReadTimeout; end
begin
  timeout_lookup.lookup(doi)
rescue PaperManager::Error => error
  assert(error.status==504 && error.message.include?('超时'))
end
checks << 'Network timeout becomes an actionable message'
assert(lookup.metadata({'DOI'=>doi, 'published-print'=>{'date-parts'=>[[2024,8,1]]}},doi)[:online_date].empty?)
checks << 'Print dates never populate the separate online date'
puts JSON.pretty_generate({passed:checks.size,checks:checks})
