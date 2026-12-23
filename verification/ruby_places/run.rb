# frozen_string_literal: true

# Holds what sigfactory says of a stored parameter to Ruby. Each form is a
# class of its own in a booted copy of the shop, with the def and the
# parameter asked about, and an expression that runs it with `value`.
# The expression runs with a value that answers `name` (Named) and with one
# that answers nothing (Bare).
#   needs  an interface: WRONG where the run with Bare ends
#   any    takes any value: WRONG where Bare is asked for a method it lacks
#   kept   an interface of what the object needs: WRONG where the run ends
#
#   SIGFACTORY=<checkout> SHOP=<base copy> ruby run.rb FORMS.rb APP [ONLY]
require "fileutils"
require "json"
require "open3"
load File.expand_path(ARGV.fetch(0))
app = File.expand_path(ARGV.fetch(1))
only = Regexp.new(ARGV[2] || "")
tree = ENV.fetch("SIGFACTORY")
# Names are the forms' own, since a name that one form makes risky takes the
# type from every def of it.
OWN = lambda do |source, at|
  source.gsub("CASE", "Case#{at}").gsub(/(?<![\w.])@(x|y|done|kept)\b/) { "@#{$1}#{at}" }.gsub(/\b(go2?|ask|again|fix|start|other)\b(?!:)/) { "#{$1}#{at}" }
        .gsub(/(?<=[^:]:|self\.|all\.|o\.|def |\)\.|made\.itself\.|@kept\.)x\b(?!:)/) { "x#{at}" }
end
forms = FORMS.select { |name, _| name.match?(only) }
FileUtils.rm_rf(app) if app.start_with?("/tmp/v2/")
FileUtils.mkdir_p(File.dirname(app))
system("cp", "-a", ENV.fetch("SHOP"), app) or raise
under = ->(name) { name.gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase }
put = ->(path, text) { FileUtils.mkdir_p(File.dirname(File.join(app, path))); File.write(File.join(app, path), text) }
put.("app/models/named.rb", "class Named\n  attr_accessor :name\n  def initialize = @name = \"a\"\nend\n")
forms.each_with_index do |(_, (_, code, _, files)), at|
  text = ->(source) { OWN.(source, at) }
  text.(code).scan(/^(?:class|module) .*?^end\n/m) { |one| put.("app/models/#{under.(one[/(?:class|module) (\w+)/, 1])}.rb", one) }
  (files || {}).each { |path, source| put.(text.(path).sub(/Case\d+/) { under.(_1) }, text.(source)) }
end
put.("config/sigfactory.rb", "#{File.read(File.join(app, "config/sigfactory.rb"))}\nSigfactory.infer_types = true\n")
env = { "SIGFACTORY_INTERFACES" => "1", "SIGFACTORY_HANDED_ON" => ENV.fetch("HANDED", "0"), "SIGFACTORY_STORED_PARAMETERS" => ENV.fetch("STORED", "1"), "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil }
rbs, status = Open3.capture2e(env, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn rbs.lines.last(status.success? ? 2 : 12).join
exit 1 unless status.success?
rows = JSON.parse(File.read(File.join(app, ".sigfactory/results.json"))).fetch("interfaces")
put.("tmp_go.rb", <<~T)
  class Bare; end
  JSON.parse(File.read("tmp_forms.json")).each_with_index { |code, at| [Named, Bare].each { |kind| r = begin; Timeout.timeout(5) { value = kind.new; eval(code) }; "ended"; rescue Exception => e; "\#{e.class} \#{e.message[0, 70]}"; end; puts "ROW \#{at} \#{kind} \#{r.tr("\\n", " ")}" } }
T
put.("tmp_forms.json", JSON.generate(forms.each_with_index.map { |(_, (_, _, run)), at| OWN.(run, at) }))
log = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "development" }, "bin/rails", "runner", "tmp_go.rb", chdir: app).first
ran = log.scan(/^ROW (\d+) (\w+) (.*)/).to_h { |at, kind, r| [[at.to_i, kind], r] }
warn log.lines.last(5).join if ran.empty?
counts = Hash.new(0)
forms.each_with_index do |(name, (key, _)), at|
  owner, method = OWN.(key, at).split("#")
  row = rows.find { _1["owner"] == "::#{owner}" && _1["method"] == method && _1["parameter"] == "x" }
  type = row && !row["asks"].empty? ? row["asks"].join(",") : row && row["type"]
  kind = if row.nil? then "norow" elsif row["any"] || row["reason"].to_s.start_with?("it takes any value") then "any" elsif type.nil? then "none" elsif row["kept"] then "kept" else "needs" end
  bare, named = ran[[at, "Bare"]].to_s, ran[[at, "Named"]].to_s
  asked = bare.start_with?("NoMethodError") && bare.include?("Bare")
  verdict = case kind
            when "needs", "kept" then bare == "ended" ? "WRONG" : "right"
            when "any" then asked ? "WRONG" : "right"
            else "-"
            end
  counts["#{kind} #{verdict}"] += 1
  written = Dir[File.join(app, "sig/sigfactory/**/*.rbs")].flat_map { |path| File.readlines(path) }.find { _1[/def (self\.)?(\S+): /, 2] == method }.to_s.strip[0, 110]
  puts format("%-6s %-5s %-26s bare: %-60s %s", verdict, kind, name, bare[0, 60], written)
  puts "          #{row["reason"]}" if row && row["reason"]
end
p counts
