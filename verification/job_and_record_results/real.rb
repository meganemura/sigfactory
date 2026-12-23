require "fileutils"; f = ARGV[0]; load f; app = "/tmp/v2/jr-#{File.basename(f, "_shop_cases.rb")}"
system("cp", "-a", ENV.fetch("SHOP"), app) unless File.exist?(app)
SHOP["write"].each { |p, t| FileUtils.mkdir_p(File.dirname("#{app}/#{p}")); File.write("#{app}/#{p}", t) }
out = IO.popen({ "BUNDLE_GEMFILE" => nil, "RAILS_ENV" => "development" }, ["bin/rails", "runner", "begin; v = JobProbe.p1; puts \"=> \#{v.class} \#{v.inspect[0,40]}\"; rescue Exception => e; puts \"=> \#{e.class} \#{e.message[0, 100]}\"; end"], chdir: app, err: %i[child out], &:read)
puts "#{File.basename(f)} #{out[/^=> .*/] || out.lines.first}"
