# frozen_string_literal: true

# Runs each group of FORMS in a copy of an app of its own. A group is a name, the files to write, and the class whose methods without a parameter
# are asked: the class of what Ruby gives, beside the type sigfactory writes, and what its check says of the files. HOLE is a value the type does not hold.
#
#   APP=<a shop> CHECKOUT=<sigfactory> FORMS=forms.rb bundle exec ruby run.rb [WORD]
require "json"
require "tmpdir"
require "fileutils"
require "open3"

CHECKOUT, APP = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
WORK = Queue.new
eval(File.read(ENV.fetch("FORMS"))).each { WORK << _1 if ARGV.empty? || _1[0].include?(ARGV[0]) } # rubocop:disable Security/Eval
WORK.close
$stdout.sync = true
PLAIN = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }.merge("RAILS_ENV" => "development")
SHOW = <<~'R'
  made = -> { OWNER.new.tap { |o| if o.respond_to?(:set_request!) then o.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for("/"))); o.set_response!(ActionDispatch::Response.new) end } }
  show = ->(v, deep = 1) { Module === v ? "singleton(#{v})" : v.nil? ? "nil" : v.class.to_s + (deep > 0 && (Array === v || Hash === v) ? "[" + (Hash === v ? v.values : v).map { |e| show.(e, deep - 1) }.uniq.join(", ") + "]" : "") }
  OWNER.instance_methods(false).each { |m| next if OWNER.instance_method(m).arity != 0; puts "\nREAL #{m} " + (begin; show.(made.().public_send(m)); rescue Exception => e; "raised #{e.class}: #{e.message[0, 60]}"; end) }
R

def command(dir, name)
  Open3.capture2e("ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", name, chdir: dir).first
end

Array.new(4) do
  Thread.new do
    while (name, files, owner = WORK.pop)
      Dir.mktmpdir do |dir|
        FileUtils.cp_r("#{APP}/.", dir)
        File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
        files.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
        real, = Open3.capture2e(PLAIN, "bin/rails", "runner", "require \"rspec/core\"; Dir[\"spec/support/*.rb\"].sort.each { |one| load(File.expand_path(one)) }; RSpec.describe(\"x\") { it { 1 } }\n" + SHOW.gsub("OWNER", owner), chdir: dir)
        said = command(dir, "rbs")
        file = "#{dir}/.sigfactory/results.json"
        rows = File.exist?(file) ? JSON.parse(File.read(file))["methods"].select { _1["owner"] == "::#{owner}" }.to_h { [_1["name"], _1] } : {}
        out = ["== #{name}#{" NO RESULTS #{said.lines.last(2).join[0, 200]}" if rows.empty?}"]
        found = real.scan(/^REAL (\S+) (.*)/)
        out << "   nothing ran: #{real.lines.first(2).join[0, 200]}" if found.empty?
        found.each { |m, value| out << "   #{m.ljust(22)} #{value.ljust(44)} #{rows.dig(m, "type") || "untyped (#{rows.dig(m, "reason").to_s[0, 90]})"}" }
        JSON.parse(File.read(file))["parameters"].select { |r| files.each_value.any? { |x| x.match?(/class #{r["owner"].delete_prefix("::")}\b/) } }.each { |r| out << "   given #{r["owner"]}##{r["method"] || r["name"]}(#{r["parameter"]}) #{r["type"] || "untyped (#{r["reason"].to_s[0, 110]})"}" } if File.exist?(file)
        command(dir, "check").lines.grep(/#{files.keys.map { Regexp.escape(_1) }.join("|")}/).each { out << "      #{_1.strip[0, 210]}" }
        puts out
      end
    end
  end
end.each(&:join)
