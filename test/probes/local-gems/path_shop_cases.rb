# frozen_string_literal: true

# The app runs a file of a local gem itself, long after the bundle
# was set up. Each file replaces a method that returns an integer.
SHOP = { "write" => {
  "app/models/cost_tag.rb" => "class CostTag\n  def amount = 1\nend\n",
  "app/models/size_tag.rb" => "class SizeTag\n  def measure = 2\nend\n",
  "vendor/manual/size.rb" => "class SizeTag\n  def measure = 'small'\nend\n",
  "vendor/packages/kit/lib/cost.rb" => "class CostTag\n  def amount = 'free'\nend\n",
  "vendor/packages/kit/kit.gemspec" => 'Gem::Specification.new { |s| s.name = "kit"; s.version = "1.0"; s.authors = ["A"]; s.summary = "Kit"; s.files = ["lib/cost.rb"] }',
  "lib/tasks/change.rake" => "task :change do\n  load 'vendor/manual/size.rb'\n  load 'vendor/packages/kit/lib/cost.rb'\nend\n"
}, "insert" => [
  ["Gemfile", 'gem "rails"', "gem \"kit\", path: \"vendor/packages/kit\", require: false\n"],
  ["Gemfile.lock", "GEM\n", "PATH\n  remote: vendor/packages/kit\n  specs:\n    kit (1.0)\n\n"],
  ["Gemfile.lock", "\n  logger (", "\n  kit (1.0)"],
  ["Gemfile.lock", "\n  rails (=", "\n  kit!"]
] }.freeze
CASES = [
  ["load of an app file under vendor", nil, "'small'", "SizeTag#measure"],
  ["load of a path gem", nil, "'free'", "CostTag#amount"]
].freeze
