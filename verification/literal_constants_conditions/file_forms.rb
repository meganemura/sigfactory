# frozen_string_literal: true

# Asks a candidate checkout which files of an app it reads: each case is a
# folder with app/plan.rb (Plan::LIMIT = 90) and the files given, and the
# line says what Workspace#literal_constants keeps of the Integer the
# booted app would report. The last two cases also run the folder in Ruby.
# Run it from the candidate's checkout:
#
#   bundle exec ruby -Ilib PATH/file_forms.rb
require "sigfactory/workspace"
require "tmpdir"
require "fileutils"
require "rbconfig"

ENV["SIGFACTORY_LITERAL_CONSTANTS"] = "1"
big = "Plan.const_set(Plan.constants.first, 'x')\n" + ("# padding\n" * 110_000)
F = {
  "control" => { "app/x.rb" => "p 1" },
  "control: computed const_set in a small file" => { "lib/reset.rb" => "Plan.const_set(Plan.constants.first, 'x')\n" },
  "B1 the same write in a Ruby file over 1 MB" => { "lib/reset.rb" => big },
  "B2 a NUL in the first 200 bytes (Ruby stops reading there)" => { "lib/reset.rb" => "Plan.const_set(Plan.constants.first, 'x')\n\0\n" },
  "B3 a seed file over 1 MB that assigns" => { "db/seeds.rb" => "Plan::LIMIT = 'x'\n" + ("# padding\n" * 110_000) },
  "B4 .gemfile read by eval_gemfile" => { "Gemfile" => "eval_gemfile 'gemfiles/extra.gemfile'\n", "gemfiles/extra.gemfile" => "Plan.constants.each { |c| Plan.const_set(c, 'x') }\n" },
  "B5 asset ending, loaded by a method object" => { "config/limits.txt" => "Plan.constants.each { |c| Plan.const_set(c, 'x') }\n", "app/y.rb" => "method(:load).call('config/limits.txt')" },
}
F.each do |n, h|
  Dir.mktmpdir do |t|
    d = File.join(t, "app0"); FileUtils.mkdir_p(File.join(d, "app"))
    File.write(File.join(d, "app/plan.rb"), "class Plan\n  LIMIT = 90\nend\n")
    h.each { |p, s| f = File.join(d, p); FileUtils.mkdir_p(File.dirname(f)); File.binwrite(f, s) }
    puts "#{n}: #{Sigfactory::Workspace.new(d).send(:literal_constants, { "Plan::LIMIT" => "Integer" }) rescue $!.class}"
  end
end

# A source file in Shift_JIS, as its magic comment says. The second byte of
# the character 0x95 0x5C is a backslash, so a reader that takes the bytes
# for UTF-8 sees the closing quote as an escaped one, and the code after it
# as the inside of a string.
hidden = { "assignment" => "Plan::LIMIT = 'x'", "const_set of a listed name" => "Plan.const_set(Plan.constants.first, 'x')" }
hidden.each do |label, code|
  Dir.mktmpdir do |t|
    d = File.join(t, "app0"); FileUtils.mkdir_p(File.join(d, "app")); FileUtils.mkdir_p(File.join(d, "lib"))
    File.write(File.join(d, "app/plan.rb"), "class Plan\n  LIMIT = 90\nend\n")
    File.binwrite(File.join(d, "lib/legacy.rb"), "# encoding: Shift_JIS\nA = \"\x95\\\"; #{code}; C = \".size # \"\n".b)
    kept = Sigfactory::Workspace.new(d).send(:literal_constants, { "Plan::LIMIT" => "Integer" })
    File.write(File.join(d, "main.rb"), "require_relative 'app/plan'\nrequire_relative 'lib/legacy'\np Plan::LIMIT\n")
    ran = IO.popen([RbConfig.ruby, "-W0", "main.rb", chdir: d, err: [:child, :out]], &:read).strip
    puts "#{label}: rule keeps #{kept.inspect}, Ruby gives #{ran}"
  end
end
