# SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> [WRITER=<script>] ruby run.rb APP [NAMES]
# Writes each case into a fresh copy of the shop at APP, runs it in Ruby, then `sigfactory check` without and with the interfaces.
# WRITER runs in APP and writes sig/interface_parameters.rbs. Without it sigfactory writes the interfaces itself, with SIGFACTORY_INTERFACES=1.
require "fileutils"; require "json"; require "open3"
load File.join(__dir__, "cases.rb"); app = File.expand_path(ARGV[0]); CASES.select! { |name, _| ARGV.drop(1).include?(name) } if ARGV.size > 1
TREE = ENV.fetch("SIGFACTORY")
ENVS = { "BUNDLE_GEMFILE" => "#{TREE}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLER_VERSION" => nil }
sf = ->(*args, **more) { Open3.capture2e(ENVS.merge(more.transform_keys(&:to_s)), "bundle", "exec", "ruby", "-I#{TREE}/lib", "#{TREE}/exe/sigfactory", *args, chdir: app)[0] }
under = ->(name) { name.gsub(/([a-z0-9])([A-Z])/, '\1_\2').downcase }
unless ENV["AGAIN"]
  FileUtils.rm_rf(app); system("cp", "-a", ENV.fetch("SHOP"), app) or raise
  File.write(File.join(app, "app/models/gift_coupon.rb"), "class GiftCoupon < Coupon\n  def present_for = \"you\"\nend\n")
  order = File.join(app, "app/models/order.rb"); File.write(order, File.read(order).sub(/^  include Printable$/, "  def drop_it = self.coupon = nil\n\n  include Printable"))
  FileUtils.mkdir_p(File.join(app, "app/models/iface"))
  CASES.each { |name, (_, body)| File.write(File.join(app, "app/models/iface/#{under.(name)}.rb"), "module Iface\n  class #{name}\n#{body.gsub("\\\\", "\\").gsub('\#{', '#{').gsub(/^(?=.)/, "    ")}  end\nend\n") }
  File.write(File.join(app, "config/sigfactory.rb"), File.read(File.join(app, "config/sigfactory.rb")) + "\nSigfactory.infer_types = true\n")
end
File.write(File.join(app, "go.rb"), <<~R)
  c = Customer.create!(name: "a"); k = Coupon.create!(code: "a", percent: 3)
  Order.create!(customer: c, coupon: k, note: "12")
  ARGV.each { |n| begin; Iface.const_get(n).go; puts "RUBY \#{n} ok"; rescue Exception => e; puts "RUBY \#{n} \#{e.class}: \#{e.message.lines.first.strip[0, 90]}"; end }
R
log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bash", "-c", "bin/rails runner 'load \"db/schema.rb\"; load \"go.rb\"' #{CASES.keys.join(" ")}", chdir: app)
ruby = log.scan(/^RUBY (\S+) (.*)$/).to_h; warn log.lines.last(5).join if ruby.size < CASES.size
FileUtils.rm_f(File.join(app, "go.rb")); FileUtils.rm_f(File.join(app, "sig/interface_parameters.rbs"))
rbs = sf.("rbs"); warn rbs.lines.last(3).join
found = ->(text) { text.scan(%r{^app/models/iface/(\w+)\.rb:(\d+)(?::\d+)?:? (.*)$}).group_by(&:first).transform_values { |rows| rows.map { |_, line, say| "#{line}: #{say}" } } }
before = found.(File.write(File.join(app, "before.txt"), a = sf.("check", "--no-baseline")) && a)
own = ENV["WRITER"] ? {} : { SIGFACTORY_INTERFACES: "1" }
warn Open3.capture2e(ENVS, "bundle", "exec", "ruby", ENV.fetch("WRITER"), ".", chdir: app)[0].lines.last(3).join if own.empty?
warn sf.("rbs", **own).lines.last(3).join unless own.empty?
after = found.(File.write(File.join(app, "after.txt"), b = sf.("check", "--no-baseline", **own)) && b)
sigs = own.empty? ? File.read(File.join(app, "sig/interface_parameters.rbs")) : ""
decided = own.empty? ? [] : JSON.parse(File.read(File.join(app, ".sigfactory/results.json"))).fetch("interfaces")
CASES.each do |name, (family, _)|
  key = under.(name); old = before.fetch(key, []); fresh = after.fetch(key, []) - old; gone = old - after.fetch(key, [])
  typed = sigs.scan(/^(?:class|module) Iface::#{name}(?:::\w+)*\n(.*?)^end/m).flatten.join.scan(/_Needs_\w+ \w+|\w+: ::_Needs_\w+/).size
  mine = decided.select { _1["owner"].match?(/\A::Iface::#{name}(?:::|\z)/) }; typed += mine.count { _1["reason"].nil? }
  verdict = fresh.empty? ? (typed.zero? ? "untyped" : "quiet") : ruby[name] == "ok" ? "FALSE" : "true"
  puts format("%-8s %-10s %-22s typed %d, ruby %s", verdict, family, name, typed, ruby[name])
  fresh.each { puts "           + #{_1[0, 190]}" }; gone.each { puts "           - #{_1[0, 150]}" }
  mine.each { puts "           #{_1["method"]}(#{_1["parameter"]}): #{_1["reason"][0, 150]}" if _1["reason"] } if ENV["WHY"]
end
