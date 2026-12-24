# Runs each case's expression in a folder of its own: the class it gives.
require "tmpdir"; load ARGV[0]
CASES.each { |n, files, run, _| Dir.mktmpdir { |d| files.each { |p, t| require "fileutils"; FileUtils.mkdir_p(File.dirname("#{d}/#{p}")); File.write("#{d}/#{p}", t) }; r, w = IO.pipe; pid = fork { r.close; $stderr.reopen("/dev/null"); w << ((require "#{d}/probe.rb"; eval(run).class) rescue "#{$!.class}: #{$!.message[0, 70]}"); w.close; exit!(0) }; w.close; Process.wait(pid); puts "#{n.ljust(48)} #{r.read}" } }
