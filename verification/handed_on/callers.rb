# frozen_string_literal: true

# A caller of a parameter that is only handed on gets a line where the place
# itself refuses the value, and nowhere else. For each place and each value
# there is a method of its own with one caller, and the same call written at
# the place. "FALSE" is a line at the caller where the place has none, or
# where the call runs and the place takes the value.
#
#   SIGFACTORY=<checkout> SHOP=<base copy> ruby callers.rb APP PLACE
require "fileutils"
require "json"
require "open3"
PLACES = {
  "or" => ["", "Customer.create!(name: x || \"b\")"], "or list" => ["", "Customer.where(name: x || [\"b\"])"], "or record" => ["", "Order.new(customer: x || Customer.first)"],
  "name" => ["", "Customer.create!(name: x)"], "names" => ["", "Customer.where(name: x)"], "tidied" => ["def self.tidy!(all) = all.is_a?(Array) ? all.map!(&:to_s) : all\n  ", "(tidy!(x); Customer.where(name: x))"],
  "total" => ["", "Order.where(total: x)"], "status" => ["", "Order.where(status: x)"], "placed" => ["", "Order.where(placed_at: x)"], "sqrt" => ["", "Integer.sqrt(x)"], "day" => ["", "Date.parse(x)"],
  "file" => ["", "File.basename(x)"], "round" => ["", "1.5.round(x)"], "join" => ["", "[1].join(x)"], "flag" => ["", "x", "(tidy!(x) if full; Customer.where(name: x))"], "customer" => ["", "Order.where(customer: x)"], "percent" => ["", "Coupon.new(percent: x)"], "expires" => ["", "Coupon.new(expires_on: x)"],
}.freeze
VALUES = {
  "text" => '"a"', "symbol" => ":pending", "other symbol" => ":nowhere", "number" => "7", "float" => "1.5", "nil" => "nil", "true" => "true", "false" => "false", "texts" => '["a"]', "numbers" => "[1]", "mixed" => '["a", 1]', "empty" => "[]", "set" => 'Set["a"]',
  "number set" => "Set[1]", "range" => "(1..3)", "text range" => '("a".."c")', "hash" => "{ a: 1 }", "class" => "Customer", "customer" => "Customer.first!", "maybe customer" => "Customer.first", "coupon" => "Coupon.new", "order" => "Order.new", "gift" => "GiftCoupon.new",
  "relation" => "Customer.all", "name column" => "Customer.first!.name", "email column" => "Customer.first!.email", "date" => "Date.new(2026, 1, 1)", "time" => "Time.new(2026)", "now" => "Time.current", "datetime" => "DateTime.new(2026)", "today" => "Date.current", "object" => "Object.new",
  "text or number" => "(rand > 2 ? 7 : \"a\")", "number or symbol" => "(rand > 2 ? 7 : :paid)", "text or nil" => "[\"a\"].first", "big" => "BigDecimal(\"1\")", "rational" => "1r", "money" => "Money.new(1)", "upcase" => "UpcaseString.new", "safe text" => "ERB::Util.html_escape(\"a\")", "texty" => "TextyOne.new(\"a\")", "bare texty" => "TextyTwo.new",
  "listy" => "ListyOne.new", "path" => "Pathname(\"a\")", "id" => "Customer.first!.id", "params" => "ActionController::Parameters.new", "changed text" => "+\"a\"", "proc" => "-> { 1 }", "io" => "$stdout", "enumerator" => "[1].each", "lazy" => "[1].lazy", "status column" => "Order.new.status", "total column" => "Order.new.total", "placed column" => "Order.new.placed_at", "local" => "KEPT", "local list" => "KEPT_LIST", "changed" => "CHANGED",
  "instance" => "(@a = 7)", "size" => "\"a\".size", "to_s" => "7.to_s", "duration" => "1.day", "ago" => "1.day.ago", "struct" => "Struct.new(:a).new(1)", "map" => "[1].map(&:to_s)", "json" => "JSON.parse(\"[1]\")", "env" => "ENV[\"A\"]", "arel" => "Order.arel_table", "frozen list" => "%w[a b].freeze",
}.freeze
# What stands ahead of a value that needs a local.
AHEAD = { "KEPT" => "kept = 7\n    kept", "KEPT_LIST" => "kept = [1]\n    kept", "CHANGED" => "kept = 7\n    kept = kept.to_s\n    kept" }.freeze
app = File.expand_path(ARGV.fetch(0))
place = ARGV.fetch(1)
tree = ENV.fetch("SIGFACTORY")
FileUtils.rm_rf(app) if app.start_with?("/tmp/sf/")
FileUtils.mkdir_p(File.dirname(app))
system("cp", "-a", ENV.fetch("SHOP"), app) or raise
write = ->(path, text) { File.write(File.join(app, path), text) }
write.("app/models/texty_one.rb", "class TextyOne < String\nend\n")
write.("app/models/texty_two.rb", "class TextyTwo\n  def to_str = \"a\"\n  def to_s = \"a\"\n  def to_int = 4\n  def to_i = 4\n  def to_path = \"a\"\nend\n")
write.("app/models/listy_one.rb", "class ListyOne\n  def to_ary = [\"a\"]\n  def to_a = [\"a\"]\nend\n")
ahead, call, flagged = PLACES.fetch(place)
call = flagged if flagged
extra = flagged ? "def self.tidy!(all) = all.is_a?(Array) ? all.map!(&:to_s) : all\n  " : ahead
VALUES.values.each_with_index do |value, at|
  write.("app/models/taker#{at}.rb", "class Taker#{at}\n  #{extra}def self.give(x#{", full" if flagged}) = #{call}\nend\n")
  body = ->(target) { v = AHEAD.key?(value) ? value : nil; lead, last = v ? AHEAD[v].rpartition("\n").values_at(0, 2) : ["", value]; ["#{lead}\n    ", target.(last.strip)] }
  one = body.(->(v) { "Taker#{at}.give(#{v}#{", #{ENV.fetch("FLAG", "1")}" if flagged})" })
  two = body.(->(v) { call.gsub(/\bx\b/) { v }.sub("tidy!(", "Taker#{at}.tidy!(").sub(" if full", "") })
  write.("app/models/caller#{at}.rb", "class Caller#{at}\n  def self.go\n    #{one.join.strip}\n  end\nend\n")
  write.("app/models/direct#{at}.rb", "class Direct#{at}\n  def self.go\n    #{two.join.strip}\n  end\nend\n")
end
write.("config/sigfactory.rb", "#{File.read(File.join(app, "config/sigfactory.rb"))}\nSigfactory.infer_types = true\n")
env = { "SIGFACTORY_INTERFACES" => "1", "SIGFACTORY_HANDED_ON" => "1", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil }
go = ->(*given) { Open3.capture2e(env, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", *given, chdir: app).first }
warn go.("rbs").lines.last
lines = go.("check", "--no-baseline").lines.grep(%r{\Aapp/models/(?:caller|direct)\d+\.rb}).group_by { _1[%r{(caller|direct)\d+}] }
write.("tmp_go.rb", <<~T)
  Customer.create!(name: "a") if Customer.none?
  #{VALUES.size}.times { |at| %w[Caller Direct].each { |k| r = begin; Timeout.timeout(5) { ApplicationRecord.transaction { v = Object.const_get("\#{k}\#{at}").go; raise ActiveRecord::Rollback } }; "ran"; rescue Exception => e; e.class.name; end; puts "ROW \#{k} \#{at} \#{r}" } }
T
log = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "development" }, "bin/rails", "runner", "tmp_go.rb", chdir: app).first
ran = log.scan(/^ROW (\w+) (\d+) (\S+)/).to_h { |k, at, r| [[k, at.to_i], r] }
rows = JSON.parse(File.read(File.join(app, ".sigfactory/results.json"))).fetch("interfaces")
counts = Hash.new(0)
VALUES.each_with_index do |(name, _), at|
  row = rows.find { _1["owner"] == "::Taker#{at}" && _1["parameter"] == "x" }
  mine, direct = lines["caller#{at}"], lines["direct#{at}"]
  type = row && row["interface"]
  verdict = if mine then direct ? "both" : "FALSE"
            elsif type.nil? then "gone"
            else direct ? "quiet" : "neither"
            end
  verdict = "FALSE?" if verdict == "both" && ran[["Caller", at]] == "ran" && ENV["STRICT"]
  counts[verdict] += 1
  puts format("%-8s %-18s %-10s %-10s %s", verdict, name, ran[["Caller", at]], ran[["Direct", at]], (mine || direct)&.first.to_s.sub(/\A\S+ /, "").strip[0, 150]) unless %w[neither gone].include?(verdict) && !ENV["ALL"]
end
puts "#{place}: #{counts} type: #{rows.filter_map { _1["interface"] if _1["owner"].start_with?("::Taker") && _1["parameter"] == "x" }.tally.max_by(&:last)&.first.to_s[0, 160]}"
