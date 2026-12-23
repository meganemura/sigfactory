require "json"
load "./cases.rb"
%w[lib sig].each { |d| Dir["#{d}/*"].each { File.delete(_1) } }
CASES.each_with_index { |(_, (code, sig)), at|
  File.write("lib/c#{at}.rb", "class C#{at}\n#{code}\nend\n")
  File.write("sig/c#{at}.rbs", "class C#{at}\n#{sig}  def go: (?untyped c) -> ::Sentinel\nend\n") }
File.write("sig/s.rbs", "class Sentinel\nend\n")
File.write("Steepfile", "target :a do\n  check 'lib'\n  signature 'sig'\n  configure_code_diagnostics(Steep::Diagnostic::Ruby.all_error)\nend\n")
out = `BUNDLE_GEMFILE=#{ENV.fetch("SIGFACTORY")}/Gemfile bundle exec steep check -j3 2>&1`
got = {}
out.scan(/lib\/c(\d+)\.rb:\d+:\d+: \[\w+\] Cannot allow method body have type `(.*?)` because declared as type `::Sentinel`/) { got[_1.to_i] = _2 }
CASES.each_with_index { |(name, _), at|
  load "./lib/c#{at}.rb"
  v = begin; Object.const_get("C#{at}").new.go.inspect; rescue Exception => e; e.class; end
  puts format("%-30s %-44s %s", name, got[at] || "(untyped or fits)", v.to_s[-40..] || v) }
