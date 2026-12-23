# frozen_string_literal: true

# Holds the type that a handed-on parameter gets to what Ruby does. Each form
# is a method `give(x)` in a class of its own in a booted copy of the shop.
# For every value it notes whether the value fits the written type, whether the
# run ended, and what reached the place (a spy ahead of the callee says it).
# "WRONG" is a value that the written type refuses, whose run ended, and that
# reached the place as a value the place itself takes, or never reached it.
#
#   SIGFACTORY=<checkout> SHOP=<base copy> ruby run.rb FORMS.rb APP [ONLY]
require "fileutils"
require "json"
require "open3"

load File.expand_path(ARGV.fetch(0))
app = File.expand_path(ARGV.fetch(1))
only = Regexp.new(ARGV[2] || "")
tree = ENV.fetch("SIGFACTORY")
forms = FORMS.select { |name, _| name.match?(only) }
FileUtils.rm_rf(app) if app.start_with?("/tmp/sf/")
raise "#{app} is there" if File.exist?(app)

FileUtils.mkdir_p(File.dirname(app))
system("cp", "-a", ENV.fetch("SHOP"), app) or raise
unders = ->(name) { name.gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase }
PLACES.each_with_index do |(_, call), at|
  File.write(File.join(app, "app/models/place#{at}_giver.rb"), "class Place#{at}Giver\n  def self.give(x) = #{call}\nend\n")
end
forms.each_with_index do |(_, (_, body, more)), at|
  text = ->(source) { source.gsub("CASE", "Case#{at}") }
  File.write(File.join(app, "app/models/case#{at}_giver.rb"), "class Case#{at}Giver\n#{text.(body).gsub(/^(?=.)/, "  ")}\nend\n")
  text.(more.to_s).scan(/^(?:class|module) .*?^end\n/m) { |one| File.write(File.join(app, "app/models/#{unders.(one[/(?:class|module) (\w+)/, 1])}.rb"), one) }
end
File.write(File.join(app, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
switches = { "SIGFACTORY_INTERFACES" => "1", "SIGFACTORY_HANDED_ON" => "1", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil }
rbs, status = Open3.capture2e(switches, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn rbs.lines.last(3).join
abort "rbs failed" unless status.success?
rows = JSON.parse(File.read(File.join(app, ".sigfactory/results.json"))).fetch("interfaces")
read = lambda do |file|
  text = File.read(File.join(app, "sig/sigfactory/#{file}.rbs"))
  text[/def self\.give: \((.*?) x(?:, .*?)?\) [?{\-]/, 1] || text[/def self\.give: (.*)/, 1]
end
types = { places: PLACES.size.times.map { read.("place#{_1}_giver") }, forms: forms.each_with_index.map { |_, at| read.("case#{at}_giver") }, place: forms.map { |_, (place, _)| PLACES.keys.index(place) } }
File.write(File.join(app, "tmp_types.json"), JSON.generate(types))
runner = File.expand_path("inside.rb", __dir__)
log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "development", "RBSLIB" => `cd #{tree} && BUNDLE_GEMFILE=#{tree}/Gemfile bundle exec ruby -e 's = Gem.loaded_specs["rbs"]; print s.full_require_paths.join(":")'` }, "bin/rails", "runner", runner, "tmp_types.json", chdir: app)
back = log.scan(/ROW (\{.*?"error":(?:null|"[^"]*")\})/).map { JSON.parse(_1[0]) }
warn log.lines.grep_v(/^ROW /).last(6).join if back.empty? || log.include?("rror")
PLACES.each_with_index { |(name, _), at| puts "place #{name}: #{types[:places][at]}" }
counts = Hash.new(0)
forms.each_with_index do |(name, _), at|
  type = types[:forms][at]
  mine = back.select { _1["at"] == at }
  bad = mine.select { |r| r["fits"] == false && r["ended"] && (r["reached"].empty? || r["reached"].all?) }
  loose = mine.select { |r| r["fits"] == false && r["ended"] && !r["reached"].empty? && !r["reached"].all? }
  why = rows.find { _1["owner"] == "::Case#{at}Giver" && _1["method"] == "self.give" && _1["parameter"] == "x" }&.fetch("reason", nil)
  verdict = type.nil? || type.start_with?("untyped", "?untyped") ? "none" : bad.empty? ? "right" : "WRONG"
  verdict = "norun" if verdict == "right" && mine.none? { _1["ended"] }
  counts[verdict] += 1
  puts format("%-6s %-46s %-60s %s%s", verdict, name, type.to_s[0, 60], bad.map { |r| "#{r["value"]}#{"(never reached)" if r["reached"].empty?}" }.join(", "), why ? " (#{why[0, 100]})" : "")
  puts "         callee converts: #{loose.map { _1["value"] }.join(", ")}" if ENV["LOOSE"] && !loose.empty?
end
p counts
