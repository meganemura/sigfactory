# frozen_string_literal: true
# Holds the interface of a parameter to Ruby. A form is [name, source, "Q#go", parameter, expression with `value`].
# Each form is a plain project of its own. The expression runs with a Named (answers name) and a Bare (answers nothing).
#   ruby -Ilib irun.rb FORMS.rb [ONLY]    (from the checkout, in its bundle; SIGFACTORY_* from the environment)
require "json"; require "tmpdir"; require "fileutils"; require "timeout"; require "stringio"
tree = Dir.pwd
load File.expand_path(ARGV[0]); only = Regexp.new(ARGV[1] || "")
ENV["SIGFACTORY_INTERFACES"] ||= "1"; ENV["SIGFACTORY_CHECKER"] ||= "scarp"
require File.join(tree, "lib/sigfactory")
Sigfactory::Contracts.shipped
%i[results_supported? with_fixes_supported? exact_joins_supported?].each { Sigfactory::ScarpProject.public_send(_1) } if Sigfactory::ScarpProject.available?
command = lambda do |root, *args|
  out = File.join(root, "out.txt")
  pid = fork do
    $stdout.reopen(out, "a"); $stderr.reopen($stdout); Dir.chdir(root); ARGV.replace(args)
    $PROGRAM_NAME = File.join(tree, "exe/sigfactory"); load $PROGRAM_NAME
  end
  Process.wait(pid); $?.success?
end
NAMED = "class Bare; end\nclass Named; def name = \"a\"; end\n"
counts = Hash.new(0)
FORMS.each do |name, source, key, parameter, run, extra|
  next unless name.match?(only)
  Dir.mktmpdir("irun") do |root|
    FileUtils.mkdir_p(["lib", "config"].map { File.join(root, _1) })
    File.write(File.join(root, "probe.gemspec"), %(Gem::Specification.new { |s| s.name = "probe" }\n))
    File.write(File.join(root, "lib/probe.rb"), source)
    ok = command.(root, "init")
    File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    ok &&= command.(root, "rbs")
    unless ok then puts "ERROR  #{name}\n#{File.readlines(File.join(root, "out.txt")).last(4).join}"; counts["ERROR"] += 1; next end
    owner, side, method = key.partition(/[#.]/).then { [_1[0], _1[1], _1[2]] }
    rows = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
    named = "#{"self." if side == "."}#{method}"
    row = (rows["interfaces"] || []).find { _1["owner"] == "::#{owner}" && _1["method"] == named && _1["parameter"] == parameter }
    seen = []
    ran = [%w[Named Named.new], %w[Bare Bare.new], ["Nil", "nil"], ["Same", extra || "nil"]].to_h do |kind, make|
      r, w = IO.pipe
      pid = fork do
        r.close; $stdout.reopen(File::NULL); $stderr.reopen(File::NULL)
        took = []; tp = TracePoint.new(:call) { |t| next unless t.method_id == method.to_sym && t.path.end_with?("lib/probe.rb"); n = t.parameters; v = n.map { |k, nm| next if nm.nil? || %i[* ** &].include?(nm) || k == :block; x = t.binding.local_variable_get(nm); x = (k == :rest ? x.map(&:class) : k == :keyrest ? x.values.map(&:class) : [x.class]); "#{nm}=#{x.join("/")}" }; took << v.compact.join(" ") }
        said = begin; Timeout.timeout(5) { eval(NAMED, TOPLEVEL_BINDING); load File.join(root, "lib/probe.rb"); b = Object.new.instance_eval { binding }; b.local_variable_set(:value, eval(make, TOPLEVEL_BINDING)); tp.enable { eval(run, b) } }; "ended"; rescue Exception => e; "#{e.class} #{e.message.lines.first.strip[0, 80]}"; end
        w.write(said + "|||" + took.uniq.join(" ; ")); w.close; exit!(0)
      end
      w.close; said = r.read; Process.wait(pid); said, took = said.split("|||", 2); seen << took if said == "ended"; [kind, said.to_s]
    end
    asks = row ? row["asks"] : []
    typed = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].flat_map { File.readlines(_1) }.select { _1 =~ /def #{Regexp.escape(named)}: / }.map(&:strip).join(" ;; ")
    kind = row.nil? ? "norow" : row["any"] || row["reason"].to_s.start_with?("it takes any value") || row["type"] == "top" ? "any" : asks.empty? ? "none" : "needs"
    asked = ran["Bare"].start_with?("NoMethodError") && ran["Bare"].include?("Bare")
    verdict = kind == "needs" && ran["Bare"] == "ended" ? "WRONG" : kind == "any" && asked ? "WRONG" : %w[needs any].include?(kind) ? "right" : "-"
    counts["#{kind} #{verdict}"] += 1
    puts format("%-5s %-5s %-34s bare: %-42s named: %-20s %s", verdict, kind, name, ran["Bare"][0, 42], ran["Named"][0, 20], typed[0, 150])
    puts "        took (ended): #{seen.compact.uniq.join(" | ")[0, 150]}" if ENV["TOOK"]
    puts "        why: #{row["reason"][0, 170]}" if row && row["reason"] && kind != "any"
    puts "        #{JSON.generate(row)}" if ENV["ROW"]
    puts File.read(File.join(root, "out.txt")), Dir[File.join(root, "sig/sigfactory/**/*.rbs")].map { File.read(_1) } if ENV["SHOW"]
  end
end
p counts
