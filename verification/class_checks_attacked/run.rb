# frozen_string_literal: true

# ruby run.rb CHECKOUT CASEFILE : one booted shop; each written parameter of the classes of SHOW, check, assumed
checkout, file = ARGV
CHECKOUT = File.expand_path(checkout)
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"; load file
Dir.mktmpdir do |top|
  dir = File.join(top, "shop"); FileUtils.mkdir_p(dir); Shop.copy(dir, database: true)
  File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n#{CONFIG if defined?(CONFIG)}", mode: "a")
  WRITE.each { |p, t| FileUtils.mkdir_p(File.dirname("#{dir}/#{p}")); File.write("#{dir}/#{p}", t) }
  ruby = {}
  if defined?(RUNNER)
    File.write("#{dir}/run_it.rb", RUNNER)
    out = Bundler.with_unbundled_env { IO.popen({"BUNDLE_GEMFILE"=>"#{dir}/Gemfile"}, ["bin/rails","runner","run_it.rb"], chdir: dir, err: [:child,:out], &:read) }
    File.delete("#{dir}/run_it.rb")
    out.lines.each { |l| l =~ /^TAKES (\S+) (.*)/ ? ruby[$1] = $2 : puts("RUBY " + l) }
  end
  _, _, err = Shop.sigfactory(dir, "rbs"); puts err[0, 1500]
  whys = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["interfaces"].to_h { |x| ["#{x["owner"].delete_prefix("::")}##{x["method"]}", x["reason"] || x["asks"].inspect] }
  JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"].each { |x| puts "WHY #{x["owner"]}##{x["name"] || x["method"]} #{x["type"]} #{x["reason"].to_s[0, 260]}" if ENV["WHY"] && x["owner"].to_s.match?(/#{ENV["WHY"]}/) }
  Dir["#{dir}/sig/sigfactory/**/*.rbs"].sort.each do |f|
    next unless SHOW.any? { File.basename(f).start_with?(_1) }
    _, _, ds = RBS::Parser.parse_signature(File.read(f))
    walk = ->(d, pre) { n = pre + d.name.to_s.delete_prefix("::"); d.members.each { |m| m.respond_to?(:members) ? walk.(m, "#{n}::") : (next unless m.is_a?(RBS::AST::Members::MethodDefinition); k = "#{n}##{m.name}"; t = m.overloads.map { |o| o.method_type.type.param_to_s }.join(" | "); t = "() -> #{m.overloads[0].method_type.type.return_type}" if t.empty?; puts format("%-4s %-34s %-60s %s", ruby[k] ? (t.include?("untyped") ? "ok" : "ASK!") : "", k, t, (ruby[k] ? "takes #{ruby[k]}; " : "") + whys[k].to_s[0, 110])) } }
    ds.each { |d| walk.(d, "") if d.respond_to?(:members) }
  end
  puts "CHECK"; _, out, = Shop.sigfactory(dir, "check", "--no-baseline"); puts out.lines.grep(/#{SHOW.join("|")}|callers/).map{_1[0,330]}
  puts "ASSUMED"; _, out, = Shop.sigfactory(dir, "assumed"); puts out.lines.grep(/is_a\?/)
end
