# frozen_string_literal: true
module PaperManager
  module AuthorRules
    MEMBERS = %w[zhihongliu liuzhihong 刘志红 haofanwang wanghaofan 王浩帆 yangzhang zhangyang 张洋].freeze
    def self.key(name)
      name.to_s.unicode_normalize(:nfkc).downcase.gsub(/[^\p{L}\p{N}]/, '')
    end
    def self.team?(authors)
      authors.each_with_index.any? do |author, index|
        name = author.is_a?(Hash) ? (author['name'] || author[:name]) : author.to_s.sub(/[#*]\z/, '')
        corresponding = author.is_a?(Hash) ? (author['corresponding'] || author[:corresponding]) : author.to_s.match?(/[#*]\z/)
        MEMBERS.include?(key(name)) && (index.zero? || corresponding == true)
      end
    end
  end
end
