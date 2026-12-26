# frozen_string_literal: true

# bundle exec ruby -W0 run.rb CHECKOUT FORMS.rb [PATTERN]
#
# Each form is an invented gem whose signature has one line that Ruby breaks
# while every other line holds. `sigfactory assumed --leaks` has to print a
# row for that line. FORMS is a list of [name, code, signature, subject,
# expression]: the subject as the command names it, and an expression that
# is true where Ruby breaks the line. The code is a text, or a Hash of texts
# by path.
checkout, file, pattern = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
require "json"
require "tmpdir"
load file

GEMSPEC = "Gem::Specification.new do |s|\n  s.name = \"desk\"\n  s.version = \"0.1.0\"\n  s.summary = \"An invented gem\"\n  s.authors = [\"Nobody\"]\n  s.files = Dir[\"lib/**/*.rb\"]\nend\n"
STEEPFILE = "target :lib do\n  check \"lib\"\n  signature \"sig\"\n  library \"json\"\nend\n"
forms = FORMS.select { _1[0].match?(pattern || //) }
queue = Queue.new
forms.each_with_index { |form, at| queue << [at, form] }
said = {}
Array.new(4) do
  Thread.new do
    while (at, form = (queue.pop(true) rescue nil))
      name, ruby, rbs, subject, wrong = form
      said[at] = Dir.mktmpdir do |dir|
        { "desk.gemspec" => GEMSPEC, **(ruby.is_a?(Hash) ? ruby : { "lib/desk.rb" => ruby }), "sig/hand/desk.rbs" => rbs, "Steepfile" => STEEPFILE, "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }.each do |path, text|
          FileUtils.mkdir_p(File.dirname("#{dir}/#{path}"))
          File.write("#{dir}/#{path}", text)
        end
        broken = IO.popen([{ "RUBYOPT" => nil }, RbConfig.ruby, "-W0", "-rjson", "-I#{dir}/lib", "-e", "require 'desk'; p((#{wrong}) ? true : false)"], err: %i[child out], chdir: dir, &:read).strip
        _, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
        rows = out.lines.map { JSON.parse(_1) }
        mine = rows.select { _1["subject"] == subject }
        verdict = if broken == "false" then mine.empty? ? "ok, holds" : "row, holds"
                  elsif broken != "true" then "raised"
                  else mine.empty? ? "MISSED" : "named"
                  end
        text = "#{verdict.ljust(10)} #{name}: " + (verdict == "raised" ? broken.lines.first.to_s[0, 160] : mine.first(3).map { "#{_1["kind"]} #{_1["at"]} #{_1["what"].to_s[0, 110]}" }.join(" // "))
        text += "\n   other rows: #{rows.first(3).map { "#{_1["subject"]}: #{_1["what"].to_s[0, 90]}" }.join(" // ")} | #{err.lines.last.to_s.strip[0, 200]}" if verdict == "MISSED"
        text
      end
    end
  end
end.each(&:join)
forms.each_index { puts said[_1] }
puts said.values.map { _1[/\A[A-Za-z]+/] }.tally.inspect
