# ruby mkshop.rb CHECKOUT DIR
Dir.chdir(ARGV[0]); $LOAD_PATH.unshift("#{ARGV[0]}/test", "#{ARGV[0]}/lib")
dir = ARGV[1]; ARGV.clear
require "test_helper"
Minitest.singleton_class.define_method(:autorun) {} rescue nil
FileUtils.mkdir_p(dir); Shop.copy(dir, database: true); puts Dir.children(dir).join(" ")
exit!(0)
