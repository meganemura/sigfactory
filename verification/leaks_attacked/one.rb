# frozen_string_literal: true

# bundle exec ruby -W0 one.rb CHECKOUT FORMS.rb NAME
#
# What `rbs` decides for the code of one form with no written line, and what
# `check` and `assumed` say of it with the lines.
checkout, file, name = ARGV
ARGV.replace([checkout, file, "\\A\\b\\B"])
load "#{__dir__}/run.rb"
_, ruby, rbs, = FORMS.find { _1[0] == name }
Dir.mktmpdir do |dir|
  write = ->(texts) { texts.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) } }
  write.({ "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "Steepfile" => STEEPFILE, "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" })
  Shop.sigfactory(dir, "rbs")
  puts "RBS", Dir["#{dir}/sig/sigfactory/**/*.rbs"].flat_map { File.readlines(_1) }.grep(/@|def /)
  write.({ "sig/hand/desk.rbs" => rbs })
  Shop.sigfactory(dir, "rbs")
  %w[check assumed].each { |command| _, out, err = Shop.sigfactory(dir, command); puts command.upcase, out.lines.grep(/lib|hand/).first(8), err.lines.last(2) }
end
