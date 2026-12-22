# frozen_string_literal: true

# The syntax proof alone cannot establish dispatch on an unsaved record.
# Exercise the booted writer and the checker as well as the pure scan.
require "test_helper"
require "hegel"
require "sigfactory/accessor_callers"

class AccessorCallersTest < Minitest::Test
  include Hegel::Syntax::Methods

  BASE = "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\nend\n"
  MODEL = "class Order < ApplicationRecord\n  attr_accessor :editor\nend\n"
  FACTORY = <<~RUBY
    class Customer < ApplicationRecord
      def label
        item = Order.new
        item.editor = "west"
        item.editor
      end
    end
  RUBY

  def sites(source)
    Sigfactory::AccessorCallers.stores({ "a.rb" => BASE + MODEL, "b.rb" => source }, "Order", "editor")
  end

  def test_every_store_requires_a_separate_line
    Hegel.test(test_cases: 20, seed: 47) do |tc|
      values = tc.draw(arrays(sampled_from(["1", ":north", '"west"']), min_size: 1, max_size: 8))
      writes = values.map { "item.editor = #{_1}" }
      assert_equal values.each_index.map { ["b.rb", _1 + 4] }, sites(FACTORY.sub('item.editor = "west"', writes.join("\n")))
      assert_empty sites(FACTORY.sub('item.editor = "west"', writes.join("; "))) if writes.size > 1
    end
  end

  def test_unknown_and_indirect_stores
    assert_equal [["b.rb", 4]], sites(FACTORY)
    [
      "item.send(:editor=, 1)", "item.public_send(key, 1)", "item.method(:editor=).call(1)",
      "item.assign_attributes(editor: 1)", "item.attributes = attrs", "item.update(params.permit(:editor))",
      "item.editor = unknown", "item.editor ||= 1", "item.editor, x = 1, 2",
      "item.instance_variable_set(:@editor, 1)", "def item.editor=(x) = nil", "yield item"
    ].each do |extra|
      assert_empty sites(FACTORY.sub("item.editor\n", "#{extra}\n    item.editor\n")), extra
    end
    assert_empty sites(FACTORY.sub("Order.new", "Order.new(editor: 1)"))
    assert_empty sites(FACTORY + "class Order; def editor=(x); @editor = 1; end; end")
    assert_empty sites(FACTORY + "class Express < Order; end")
    assert_empty sites(FACTORY.sub("item.editor\n", "item\n"))
  end

  def test_fresh_record
    previous = ENV["SIGFACTORY_ACCESSOR_CALLERS"]
    skip Shop.missing if Shop.missing
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      # Leave only the three classes the proof covers in this copy: a file
      # under vendor/ counts as any other the app can load, and the shop's
      # application loads the one there.
      Dir[File.join(dir, "{app,test,config/initializers,vendor}/**/*.rb")].each { File.unlink(_1) }
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub(/^require_relative .*vendor.*\n/, ""))
      FileUtils.cp(File.join(__dir__, "support/rails.rbs"), File.join(dir, "sig/rails.rbs"))
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\nSigfactory.check_db = false\n")
      File.write(File.join(dir, "app/models/application_record.rb"), BASE)
      File.write(File.join(dir, "app/models/order.rb"), MODEL)
      caller_path = File.join(dir, "app/models/customer.rb")
      File.write(caller_path, FACTORY)
      ENV["SIGFACTORY_ACCESSOR_CALLERS"] = nil
      assert_nil reader(dir)
      ENV["SIGFACTORY_ACCESSOR_CALLERS"] = "1"
      assert_equal "::String | nil", reader(dir)
      File.write(caller_path, FACTORY.sub("item.editor\n", "item.assign_attributes(editor: 1)\n    item.editor\n"))
      assert_nil reader(dir)
    end
  ensure
    ENV["SIGFACTORY_ACCESSOR_CALLERS"] = previous
  end

  def reader(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    results = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json")))
    results.fetch("methods").find { _1["owner"] == "::Order" && _1["name"] == "editor" }.fetch("type")
  end
end
