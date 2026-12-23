load File.join(__dir__, "cases.rb")
require "fileutils"
FileUtils.mkdir_p(%w[lib sig])
File.write("lib/pair.rb", "class Pair\n  def to_ary = [\"a\", :b]\nend\n")
File.write("sig/s.rbs", "class Sentinel\nend\nclass Pair\n  def to_ary: () -> [::String, ::Symbol]\nend\n")
CASES.each_with_index { |(_, (code, sig, call)), at|
  File.write("lib/c#{at}.rb", "class C#{at}\n#{code}\ndef go\n#{call}\nend\nend\n")
  File.write("sig/c#{at}.rbs", "class C#{at}\n  @got: untyped\n  #{sig}\n  def go: () -> ::Sentinel\nend\n") }
File.write("Steepfile", "target :a do\n  check 'lib'\n  signature 'sig'\n  configure_code_diagnostics(Steep::Diagnostic::Ruby.all_error)\nend\n")
out = `BUNDLE_GEMFILE=#{ENV.fetch("SIGFACTORY")}/Gemfile bundle exec steep check -j3 2>&1`
got = {}; more = Hash.new { |h, k| h[k] = [] }
out.scan(/lib\/c(\d+)\.rb:(\d+):\d+: \[\w+\] (.*)/) { at, _, m = $1.to_i, $2, $3; m =~ /allow method body have type `(.*?)` because declared as type `::Sentinel`/ ? got[at] = $1 : more[at] << m[0, 110] }
load "./lib/pair.rb"
CASES.each_with_index { |(name, _), at|
  v = begin; load "./lib/c#{at}.rb"; Object.const_get("C#{at}").new.go.inspect; rescue Exception => e; "#{e.class}"; end
  puts format("%-36s %-34s %-14s %s", name, got[at] || "(untyped or fits)", v.to_s[0, 14], more[at].uniq.join(" / ")) }
