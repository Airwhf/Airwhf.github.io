#!/usr/bin/env ruby
# Resolve the installed Bundler entrypoint directly. Some Homebrew binstubs
# retain an obsolete Cellar path after a Ruby installation has moved.
require "rubygems"
require "rbconfig"

Dir.chdir(File.expand_path("..", __dir__))
entries = Gem.path.flat_map do |root|
  Dir.glob(File.join(root, "gems", "bundler-*", "exe", "bundle"))
end
entry = entries.max_by do |path|
  Gem::Version.new(path.match(%r{/bundler-([^/]+)/exe/bundle$})[1])
end
abort "未找到 Bundler，请先运行 gem install bundler。" unless entry

command = ARGV.shift || "serve"
unless %w[install build serve doctor manage].include?(command)
  abort "用法：ruby scripts/site.rb [install|build|serve|doctor|manage] [参数]"
end
arguments = if command == "manage"
  ["exec", "ruby", File.join(__dir__, "paper_manager/server.rb"), *ARGV]
elsif command == "install"
  ["install", *ARGV]
else
  ["exec", "jekyll", command, *ARGV]
end
exec RbConfig.ruby, entry, *arguments
