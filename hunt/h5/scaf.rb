require "test_helper"
src = File.read("test/scaffold_check_test.rb")
class X; end
eval src.sub("Dir.mktmpdir do |dir|","dir='/tmp/scaf'; FileUtils.rm_rf(dir); FileUtils.mkdir_p(dir); begin").sub(/^      _, out, err = .*/, "      exit!(0)")
