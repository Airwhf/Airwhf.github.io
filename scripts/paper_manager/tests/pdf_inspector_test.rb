require_relative '../pdf_inspector'
checks = []
def assert(value, message = 'Assertion failed'); raise message unless value; end
parser = PaperManager::PdfInspector.new
text = "Haofan Wang, Haolin Wang, Yang Zhang*\nAbstract\nBody.\n* Corresponding author.\nE-mail address: z@example.com (Y. Zhang).\nAvailable online 25 June 2024\n"
r = parser.analyze(text, ['Haofan Wang','Haolin Wang','Yang Zhang'])
assert(r[:corresponding].map { |a| a[:name] } == ['Yang Zhang'])
assert(r[:online_date]=='2024-06-25')
checks << 'Match marked author to correspondence footnote and complete online date'
r = parser.analyze("Haofan Wang*, Haolin Wang\n* These authors contributed equally.\nPublished 1 August 2024\nEmail: h@example.com (H. Wang).", ['Haofan Wang','Haolin Wang'])
assert(r[:corresponding].empty? && r[:online_date].empty?)
checks << 'Equal contributions, generic emails and print dates are not correspondence/online evidence'
r = parser.analyze("Haofan Wang, Haolin Wang\nCorresponding author.\nE-mail: x@example.com (H. Wang).", ['Haofan Wang','Haolin Wang'])
assert(r[:corresponding].empty?)
checks << 'Ambiguous initials do not identify either Wang'
r = parser.analyze("王浩帆，张洋\n通讯作者：张洋\n网络首发日期：2024年6月25日", ['王浩帆','张洋'])
assert(r[:corresponding].map { |a| a[:name] }==['张洋'] && r[:online_date]=='2024-06-25')
checks << 'Chinese correspondence and online date supported'
r = parser.analyze("Another Author, Zhihong Liu*\n* Corresponding author: Zhihong Liu\nAvailable online 25 June 2024", ['Another Author', 'Zhihong Liu'])
assert(r[:corresponding].map { |a| a[:name] }==['Zhihong Liu'])
assert(PaperManager::AuthorRules.team?([{'name'=>'Another Author','corresponding'=>false},{'name'=>r[:corresponding].first[:name],'corresponding'=>true}]))
r = parser.analyze("孙伟，刘志红\n通讯作者：刘志红", ['孙伟', '刘志红'])
assert(r[:corresponding].map { |a| a[:name] }==['刘志红'])
checks << 'Chinese and English Liu correspondence evidence feeds the expanded team rule'
r = parser.analyze('Available online 20 May 2024' + "\n" + 'First online 22 May 2024', [])
assert(r[:online_date].empty? && r[:online_candidates].size==2)
assert(parser.analyze('',[])[:corresponding].empty?)
checks << 'Conflicting dates and image-only PDFs require manual review'
begin
  parser.analyze('https://doi.org/10.1234/other',[],'10.1234/expected');raise 'Expected DOI mismatch rejection'
rescue PaperManager::Error => e
  assert(e.message.include?('不一致'))
end
checks << 'Reject mismatched PDF DOI'
assert(PaperManager::AuthorRules.team?([{'name'=>'Haofan Wang','corresponding'=>false}]))
assert(PaperManager::AuthorRules.team?([{'name'=>'Someone','corresponding'=>false},{'name'=>'张洋','corresponding'=>true}]))
assert(!PaperManager::AuthorRules.team?([{'name'=>'Haolin Wang','corresponding'=>true},{'name'=>'Yang Zhang','corresponding'=>false}]))
assert(!PaperManager::AuthorRules.team?([{'name'=>'H. Wang','corresponding'=>true}]))
checks << 'Team rule requires exact known first/corresponding author, not a coauthor or initials'
root = File.expand_path('../../..', __dir__)
store = PaperManager::Store.new(root)
expected = {
 '2024-pub-MEIAT-CMAQ'=>[['Yiming Liu'],'2024-05-22'],
 '2024-pub-Xian-ste'=>[['Yang Zhang'],'2024-07-06'],
 '2024-pub-xian-uc'=>[['Yang Zhang'],'2024-06-25'],
 '2021-pub-example-3'=>[['Yang Zhang'],'2021-10-06'],
 '2024-pub-lst-acp'=>[['Yiming Liu','Qi Fan'],''],
 '2024-pub-jin-acp'=>[['Yiming Liu','Qi Fan'],'']
}
expected.each do |id,(names,date)|
  paper = store.get(id); path = store.path(paper[:pdf].delete_prefix('/'))
  r = parser.inspect({filename:File.basename(path),bytes:File.binread(path)}, authors:JSON.parse(JSON.generate(paper[:authors])),doi:paper[:url])
  assert(r[:corresponding].map { |a| a[:name] }.sort==names.sort, id)
  assert(r[:online_date]==date, id)
  assert(r[:corresponding].all? { |a| a[:page]==1 && !a[:evidence].empty? })
end
checks << 'All six real PDFs match expected correspondents, with page evidence and explicit online dates'
puts JSON.pretty_generate({passed:checks.size, checks:checks})
