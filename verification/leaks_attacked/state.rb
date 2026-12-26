# frozen_string_literal: true

# bundle exec ruby -W0 state.rb CHECKOUT FORMS.rb...
#
# After `rbs`, does `assumed --leaks` leave each file of sig/ and .sigfactory/
# as it was? Prints the files that differ. Also prints a digest of what `rbs`
# wrote for all forms, to compare two checkouts.
require "digest"
checkout, *files = ARGV
ARGV.replace([checkout, files.first, "\\A\\b\\B"])
load "#{__dir__}/run.rb"
all = files.flat_map { |file| Object.send(:remove_const, :FORMS); load file; FORMS }
written = +""
different = 0
all.each do |name, ruby, rbs, *|
  Dir.mktmpdir do |dir|
    { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs, "Steepfile" => STEEPFILE, "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) }
    Shop.sigfactory(dir, "rbs")
    read = -> { Dir.glob("#{dir}/{sig,.sigfactory}/**/*").select { File.file?(_1) }.sort.to_h { [_1.delete_prefix(dir), File.binread(_1)] } }
    before = read.()
    written << name << before.select { |path, _| path.start_with?("/sig/") }.inspect
    next if ENV["RBS_ONLY"]

    Shop.sigfactory(dir, "assumed", "--leaks")
    after = read.()
    changed = (before.keys | after.keys).reject { before[_1] == after[_1] }
    different += 1 if changed.any?
    puts "#{name}: #{changed.inspect}" if changed.any?
  end
end
puts "#{all.size} forms, #{different} changed by --leaks, rbs #{Digest::SHA256.hexdigest(written)[0, 16]}"
