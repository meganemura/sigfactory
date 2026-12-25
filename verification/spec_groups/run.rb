# frozen_string_literal: true

# Runs forms of RSpec groups in copies of a shop. A form is a file of examples that hands a value to Coupon.take_WORD: the class of what
# rspec passes at run time, beside the type that sigfactory gives the parameter.
#
#   APP=<a shop> CHECKOUT=<sigfactory> bundle exec ruby run.rb forms.rb [WORDS]
require "json"
require "tempfile"
require "tmpdir"
require "fileutils"
require "open3"

CHECKOUT, APP = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
PLAIN = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }
RIGHT = "RSpec.describe \"right\" do\n  let(:zright) { \"a\" }\n  before { Coupon.take_right(zright) }\n  it { true }\nend\n"
TRACE = "TracePoint.new(:call) { |t| t.method_id.start_with?(\"take_\") && $stderr.puts(\"\\nREAL \#{t.method_id} \#{t.binding.local_variable_get(:given).then { Class === _1 ? \"singleton(\#{_1})\" : _1.class }}\") }.enable\n"
forms, alone = eval(File.read(ARGV.fetch(0))) # rubocop:disable Security/Eval
asked = ARGV[1]&.split(",")
work = Queue.new
shops = forms.each_slice(7).map(&:to_h) + alone.map { |word, form| { word => form } }
shops = shops.map { |one| one.select { |word, _| asked.nil? || asked.include?(word) } }.reject(&:empty?)
shops.each { work << _1 }
$stdout.sync = true

# A form that closes the rule for the whole shop hides the others: then the halves run again.
left = shops.size
lock = Mutex.new
done = lambda do |more|
  lock.synchronize do
    more.each { work << _1 }
    left += more.size - 1
    work.close if left.zero?
  end
end
done.([]) if shops.empty?

Array.new(3) do
  Thread.new do
    while (shop = work.pop)
      Dir.mktmpdir do |dir|
        FileUtils.cp_r("#{APP}/.", dir)
        File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
        write = ->(path, text) { FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
        write.("spec/rails_helper.rb", "ENV[\"RAILS_ENV\"] ||= \"development\"\nrequire_relative \"../config/environment\"\nrequire \"rspec/rails\"\n")
        words = ["right", *shop.keys]
        coupon = File.read("#{dir}/app/models/coupon.rb")
        write.("app/models/coupon.rb", coupon.sub(/^  # A class-level switch/) { words.map { |word| "  def self.take_#{word}(given) = given || nil\n" }.join + "\n#{$&}" })
        write.("spec/models/right_spec.rb", "require \"rails_helper\"\n\n#{RIGHT}")
        shop.each do |word, (_, text, files)|
          write.("spec/models/#{word}_spec.rb", "require \"rails_helper\"\n\n#{text.gsub("WORD", word)}")
          (files || {}).each { |path, more| write.(path.gsub("WORD", word), more.gsub("WORD", word)) }
        end
        Tempfile.create(["trace", ".rb"]) do |trace|
          trace.write(TRACE)
          trace.flush
          real, = Open3.capture2e(PLAIN.merge("RAILS_ENV" => "development"), "bundle", "exec", "rspec", "-r", trace.path, "spec/models", chdir: dir)
          # The helper that the maker of the rule used: it requires nothing of the app by a path.
          write.("spec/rails_helper.rb", "require \"rspec/rails\"\n")
          said, = Open3.capture2e("ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "rbs", chdir: dir)
          file = "#{dir}/.sigfactory/results.json"
          rows = File.exist?(file) ? JSON.parse(File.read(file))["parameters"] : []
          ran = real.scan(/^REAL take_(\S+) (.*)/).group_by(&:first).transform_values { |all| all.map(&:last).uniq.join(", ") }
          out = ["== #{shop.size > 1 ? "together" : shop.keys.first}#{" NO RESULTS #{said.lines.last(2).join[0, 200]}" if rows.empty?}"]
          words.each do |word|
            row = rows.find { (_1["method"] || _1["name"]) == "self.take_#{word}" }
            type = row&.fetch("type", nil)
            wrong = type && ran[word] && !ran[word].split(", ").all? { |one| type.include?(one) || one == "NilClass" && type.match?(/nil|\?/) }
            out << "  #{wrong ? "WRONG" : "     "} #{word.ljust(6)} #{(shop[word]&.first || "right").ljust(58)} #{(ran[word] || "not run").ljust(18)} #{type || "untyped (#{row ? row["reason"].to_s[0, 110] : "no row"})"}"
          end
          out << real.lines.grep(/Error|error/).first(3).map { "      #{_1.strip[0, 160]}" }.join("\n") if words.any? { ran[_1].nil? }
          closed = rows.none? { _1["method"] == "self.take_right" && _1["type"] } && shop.size > 1
          puts out unless closed
          done.(closed ? shop.each_slice((shop.size + 1) / 2).map(&:to_h) : [])
        end
      end
    end
  end
end.each(&:join)
