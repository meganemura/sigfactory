# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "package_returns"

class PackageReturnsTest < Minitest::Test
  def test_package_and_owner_must_match
    Dir.mktmpdir do |dir|
      table = {}
      %w[Shop Cart].each do |name|
        root = File.join(dir,name)
        Dir.mkdir(root)
        Dir.mkdir(File.join(root,"lib"))
        Dir.mkdir(File.join(root,"sig"))
        File.write(File.join(root,"lib","prices.rb"),"")
        table[name] = {"methods"=>{"price"=>["/runbox/gems/#{name}/lib/prices.rb",1,"price"]}}
      end
      File.write(File.join(dir,"Shop/sig/prices.rbs"),"class Shop\n  def price: () -> Integer\nend\nclass Cart\n  def price: () -> Integer\nend\n")
      capture_io do
        assert_equal Set[["::Shop",false,"price"]],Chain::PackageReturns.inventory(table,dir)
      end
    end
  end
end
