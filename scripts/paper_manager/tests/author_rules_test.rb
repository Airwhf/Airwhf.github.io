# Run: ruby scripts/paper_manager/tests/author_rules_test.rb
require_relative '../author_rules'

checks = 0
['刘志红', 'Zhihong Liu', 'Liu, Zhihong', 'Zhi-Hong Liu', 'Ｚｈｉｈｏｎｇ Ｌｉｕ',
 '张洋', 'Yang Zhang', 'Zhang, Yang', '王浩帆', 'Haofan Wang', 'Wang, Haofan'].each do |name|
  [{name: name, corresponding: false}, {'name'=>name, 'corresponding'=>false}, name].each do |author|
    raise "First author not recognized: #{name}" unless PaperManager::AuthorRules.team?([author])
    raise "Ordinary coauthor incorrectly included: #{name}" if PaperManager::AuthorRules.team?(['Another Author', author])
    checks += 2
  end
  [{name: name, corresponding: true}, {'name'=>name, 'corresponding'=>true}, "#{name}#", "#{name}*"].each do |author|
    raise "Corresponding author not recognized: #{name}" unless PaperManager::AuthorRules.team?(['Another Author', author])
    checks += 1
  end
end
['Z. Liu', 'Z. H. Liu', 'Zhihong Liu Jr.', 'Yiming Liu', 'H. Wang', 'Haolin Wang'].each do |name|
  raise "Ambiguous or different author included: #{name}" if PaperManager::AuthorRules.team?([{name: name, corresponding: true}])
  checks += 1
end
raise 'Empty author list included' if PaperManager::AuthorRules.team?([])
puts "Passed #{checks + 1} authorship checks."
