# ruby build.rb APP: writes every form into a copy of the fixture shop
require File.expand_path("forms.rb", __dir__); require "fileutils"
app=ARGV[0]
FORMS.each{|f| File.write("#{app}/app/services/gf_#{f[:name]}.rb", f[:text].gsub(/;\s*/,"\n")+"\n"); f[:files].each{|p,t| FileUtils.mkdir_p(File.dirname("#{app}/#{p}")); File.write("#{app}/#{p}",t+"\n")}}
# every class of a form's file stands in one file, which the autoloader does not know by name
File.write("#{app}/config/initializers/zz_gf.rb", "Rails.autoloaders.main.ignore(Dir[Rails.root.join('app/services/gf_*.rb')])\nDir[Rails.root.join('app/services/gf_*.rb')].sort.each { require _1 }\n")
