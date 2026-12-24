# SHOP=<a copy of the fixture shop with its schema loaded> ruby real.rb FILE...: the value of each form in a real booted shop, one process and one clean copy each
require "fileutils"
FileUtils.mkdir_p("/tmp/unshared-real")
ARGV.each_slice(2).flat_map { |pair|
  pair.map { |f| Thread.new { m = Module.new; m.module_eval(File.read(f)); n = File.basename(f, "_shop_cases.rb"); app = "/tmp/unshared-real/#{n}"
    system("cp", "-a", ENV.fetch("SHOP"), app) unless File.exist?(app)
    m::SHOP["write"].each { |p, t| FileUtils.mkdir_p(File.dirname("#{app}/#{p}")); File.write("#{app}/#{p}", t) }
    code = "begin; v = #{m::RUN}; puts \"=> \#{v.class} \#{v.inspect[0,60]}\"; rescue Exception => e; puts \"=> ERR \#{e.class} \#{e.message[0,120]}\"; end"
    out = IO.popen({ "BUNDLE_GEMFILE" => "#{app}/Gemfile", "RAILS_ENV" => "development" }, ["bin/rails", "runner", code], chdir: app, err: %i[child out], &:read)
    puts "#{n.ljust(26)} #{out[/^=> .*/] || out.lines.first(2).join}" } }.each(&:join) }
