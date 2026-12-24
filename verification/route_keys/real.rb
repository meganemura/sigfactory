# frozen_string_literal: true

# Prints what GoodsController#read_id gives when the form of a case file
# runs: SHOP=<copy of the shop with its database> ruby real.rb s/NAME_shop_cases.rb
require "fileutils"
require "tmpdir"
load ARGV[0]
app = "#{Dir.tmpdir}/route-#{File.basename(ARGV[0], "_shop_cases.rb")}"
system("cp", "-a", ENV.fetch("SHOP"), app) unless File.exist?(app)
SHOP["write"].each { |path, text| FileUtils.mkdir_p(File.dirname("#{app}/#{path}")); File.write("#{app}/#{path}", text) }
SHOP["insert"].each do |path, anchor, text|
  whole = File.read("#{app}/#{path}")
  File.write("#{app}/#{path}", whole.sub(anchor) { text + anchor }) unless whole.include?(text)
end
steps = RUN == :test ? [] : RUN.split("; ").map { |step| step.start_with?("GET ") ? "Rack::MockRequest.new(Rails.application).get(#{step.delete_prefix("GET ").inspect}, \"HTTP_HOST\" => \"localhost\")" : step }
steps = SHOP["write"].keys.grep(/_test\.rb/).map { "require #{"#{app}/#{_1}".inspect}" } if RUN == :test
File.write("#{app}/run.rb", <<~RUBY)
  TracePoint.new(:return) { |at| puts "=> \#{at.return_value.class} \#{at.return_value.inspect[0, 60]}" if at.method_id == :read_id }.enable
  begin
    #{steps.join("\n  ")}
  rescue Exception => e
    puts "raised \#{e.class} \#{e.message[0, 200]}"
  end
RUBY
out = IO.popen({ "BUNDLE_GEMFILE" => nil, "RAILS_ENV" => "development" }, ["bin/rails", "runner", "run.rb"], chdir: app, err: %i[child out], &:read)
puts "#{File.basename(app)} #{out.lines.grep(/^=>|^raised|Error/).first(3).map(&:strip).join(" | ")[0, 260]}"
