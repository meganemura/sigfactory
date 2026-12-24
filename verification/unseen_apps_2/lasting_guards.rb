# frozen_string_literal: true

# What `sigfactory check` says where a call after a test makes the tested variable nil again, with the
# forms of lasting_guard_cases.rb. Ruby runs each first: `raises` is a real NoMethodError on nil, and a
# check that says nothing there missed it. Run from a checkout: `bundle exec ruby lasting_guards.rb [form...]`.
require "tmpdir"
require "bundler"

ENV["ONLY"] = ARGV.join(",")
load File.join(__dir__, "lasting_guard_cases.rb")
checkout = Dir.pwd
CASES.each do |name, source, value|
  text = source.gsub(/^( +)(@\w+)$/, "\\1\\2.size")
  Dir.mktmpdir do |dir|
    Dir.mkdir("#{dir}/lib")
    Dir.mkdir("#{dir}/config")
    File.write("#{dir}/lib/desk.rb", text)
    File.write("#{dir}/desk.gemspec", "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\"; s.summary = \"d\"; s.authors = [\"d\"]; s.files = [\"lib/desk.rb\"] }\n")
    File.write("#{dir}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
    ran = IO.popen(["ruby", "-W0", "-e", "#{text}\nbegin; #{value}; print \"runs\"; rescue NoMethodError; print \"raises\"; end"], &:read).lines.last.to_s
    said = IO.popen(["sh", "-c", "cd #{dir} && ruby -I#{checkout}/lib #{checkout}/exe/sigfactory init >/dev/null 2>&1; rm -f .sigfactory/baseline.json; ruby -I#{checkout}/lib #{checkout}/exe/sigfactory check 2>&1"], &:read)
    lines = said.lines.grep(/desk\.rb:\d+:.*size/)
    puts "#{ran == "raises" && lines.empty? ? "MISSED" : "right "}  #{ran}, #{lines.empty? ? "nothing said" : lines.first.strip[0, 110]}  #{name}"
    $stdout.flush
    puts said if ENV["ALL"]
  end
end
