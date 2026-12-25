# frozen_string_literal: true

# Writes the signatures of each group of forms.rb in a copy of a shop whose
# Coupon includes Zpriced, and prints whether Coupon's record interface says
# that Coupon alone stands behind it.
#   APP=<a shop> CHECKOUT=<sigfactory> bundle exec ruby run.rb [WORD]
require "tmpdir"
require "fileutils"
require "open3"

app, checkout = ENV.fetch("APP"), ENV.fetch("CHECKOUT")
work = Queue.new
eval(File.read("#{__dir__}/forms.rb")).each { work << _1 if ARGV.empty? || _1[0].include?(ARGV[0]) } # rubocop:disable Security/Eval
work.close
$stdout.sync = true
Array.new(3) do
  Thread.new do
    while (name, files, = work.pop)
      Dir.mktmpdir do |dir|
        FileUtils.cp_r("#{app}/.", dir)
        coupon = "#{dir}/app/models/coupon.rb"
        File.write(coupon, File.read(coupon).sub("class Coupon < ApplicationRecord\n", "\\0  include Zpriced\n"))
        files.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
        said, done = Open3.capture2e("ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: dir)
        lines = File.readlines(Dir["#{dir}/sig/sigfactory/**/coupon.rbs"].first)
        at = lines.index { _1.match?(/interface (::)?(Coupon::)?_Record\b/) }
        puts "#{name.ljust(28)} #{done.success? ? (at ? (lines[at - 1].include?("implemented_by") ? "named: #{lines[at - 1].strip}" : "not named") : "no interface") : said.lines.last(2).join}"
      end
    end
  end
end.each(&:join)
