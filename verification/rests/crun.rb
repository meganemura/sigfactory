# frozen_string_literal: true
# What `sigfactory check` says of right code. A form is [name, source, expression]; the expression has to end.
#   ruby -Ilib crun.rb FORMS.rb [ONLY]
require "tmpdir"; require "fileutils"; require "timeout"
tree = Dir.pwd
load File.expand_path(ARGV[0]); only = Regexp.new(ARGV[1] || "")
ENV["SIGFACTORY_CHECKER"] ||= "scarp"
require File.join(tree, "lib/sigfactory"); Sigfactory::Contracts.shipped
command = lambda do |root, *args|
  out = File.join(root, "#{args[0]}.txt")
  pid = fork do
    $stdout.reopen(out, "w"); $stderr.reopen($stdout); Dir.chdir(root); ARGV.replace(args)
    $PROGRAM_NAME = File.join(tree, "exe/sigfactory"); load $PROGRAM_NAME
  end
  Process.wait(pid); [$?.success?, File.read(out)]
end
FORMS.each do |name, source, run|
  next unless name.match?(only)
  Dir.mktmpdir("crun") do |root|
    FileUtils.mkdir_p(["lib", "config"].map { File.join(root, _1) })
    File.write(File.join(root, "probe.gemspec"), %(Gem::Specification.new { |s| s.name = "probe" }\n))
    File.write(File.join(root, "lib/probe.rb"), source)
    command.(root, "init"); File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    ok, said = command.(root, "rbs")
    puts "ERROR #{name}: #{said.lines.last(3).join}" unless ok
    ok, said = command.(root, "check")
    r, w = IO.pipe
    pid = fork { r.close; w.write(begin; load File.join(root, "lib/probe.rb"); Timeout.timeout(5) { TOPLEVEL_BINDING.eval(run) }.inspect[0, 40]; rescue Exception => e; "RAISED #{e.class} #{e.message.lines.first.strip[0, 70]}"; end); w.close; exit!(0) }
    w.close; ran = r.read; Process.wait(pid)
    puts format("%-7s %-34s runs: %s", ok ? "silent" : "REFUSED", name, ran)
    puts Dir[File.join(root, "sig/sigfactory/**/*.rbs")].flat_map { File.readlines(_1) }.grep(/def (get|go|put)\b/).map { "          #{_1.strip}" }
    puts said.lines.grep(/probe\.rb:\d/).map { "        ! #{_1.strip[0, 220]}" } unless ok
  end
end
