# frozen_string_literal: true

# Runs each form in a copy of the shop of its own: the class that the group's `shown` gives when RSpec runs it, and the
# type sigfactory writes for it. APP is a copy of test/fixture/shop that requires action_controller/railtie, has a test
# database in config/database.yml, and sets Sigfactory.infer_types and Sigfactory.check_tests.
#
#   APP=<shop> CHECKOUT=<sigfactory> [FORMS=test_only_forms.rb] bundle exec ruby run.rb [WORD]
HERE = __dir__
require "json"
require "tmpdir"
require "fileutils"
require "open3"
SHOP_DIR, CO = ENV.fetch("APP"), ENV.fetch("CHECKOUT"); only = ARGV[0]
q = Queue.new; eval(File.read("#{__dir__}/#{ENV["FORMS"] || "forms.rb"}")).each { q << _1 if only.nil? || _1[0].include?(only) }; q.close
plain = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }.merge("RAILS_ENV" => "test")
$stdout.sync = true
Array.new((ENV["N"] || 4).to_i) { Thread.new { while (name, files = q.pop)
  Dir.mktmpdir do |d|
    FileUtils.cp_r("#{SHOP_DIR}/.", d)
    conf = files["conf"]
    files.each { |p, t| next if p == "conf"; FileUtils.mkdir_p(File.dirname("#{d}/#{p}")); File.write("#{d}/#{p}", t) }
    File.write("#{d}/spec/rails_helper.rb", "ENV[\"RAILS_ENV\"] ||= \"test\"\nrequire_relative \"../config/environment\"\nrequire \"rspec/rails\"\nrequire_relative \"support/odd\"\nRSpec.configure do |config|\n  config.use_active_record = false\n  config.infer_spec_type_from_file_location!\n  #{conf}\nend\n")
    said, = Open3.capture2e(plain, "bundle", "exec", "rspec", "spec/helpers/parcel_labels_helper_spec.rb", chdir: d)
    real = said.scan(/^REAL (.*)/).flatten.uniq.join("|"); real = "error #{said[/(?:Error|error)[^\n]*/]}"[0, 120] if real.empty?
    out, = Open3.capture2e("ruby", "-W0", "-I#{CO}/lib", "#{CO}/exe/sigfactory", "rbs", chdir: d)
    rows = JSON.parse(File.read("#{d}/.sigfactory/results.json"))["methods"].select { _1["name"] == "shown" } rescue []
    type = rows.map { _1["type"] || "untyped" }.uniq.join(" / "); type = "no row #{out.lines.last(2).join[0,200]}" if rows.empty?
    puts "#{name.ljust(56)} | real #{real} | #{type}#{" | #{rows[0]["reason"].to_s[0, 150]}" if ENV["WHY"] && rows[0]}"
  end
end } }.each(&:join)
