# frozen_string_literal: true

# Prints what a form of s/ gives when it runs:
#   SHOP=<copy of the shop with its database> ruby real.rb s/NAME_shop_cases.rb
require "fileutils"
load ARGV[0]
app = "/tmp/rs-#{File.basename(ARGV[0], "_shop_cases.rb")}"
system("cp", "-a", ENV.fetch("SHOP"), app) unless File.exist?(app)
SHOP["write"].each { |path, text| FileUtils.mkdir_p(File.dirname("#{app}/#{path}")); File.write("#{app}/#{path}", text) }
late = SHOP["write"].keys.grep(%r{\Alib/}).map { "require #{"#{app}/#{_1}".inspect}\n" }.join
File.write("#{app}/run.rb", "Go rescue nil\nCrate rescue nil\n#{late}value = begin\n  #{RUN}\nrescue Exception => e\n  e\nend\nputs \"=> \#{value.class} \#{value.inspect[0, 90]}\"\n")
out = IO.popen({ "BUNDLE_GEMFILE" => nil, "RAILS_ENV" => "development" }, ["bin/rails", "runner", "run.rb"], chdir: app, err: %i[child out], &:read)
puts "#{File.basename(app)} #{out.lines.grep(/=>|Error/).first(2).map(&:strip).join(" | ")[0, 200]}"
