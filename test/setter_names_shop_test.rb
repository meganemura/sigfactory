# frozen_string_literal: true

require "test_helper"

# `row.send(name + "=", nil)` beside a booted copy of the shop: it runs a
# method whose name ends so, and no other takes a value from it.
class SetterNamesShopTest < Minitest::Test
  DESK = <<~RUBY
    class Desk < ApplicationRecord
  self.table_name = "customers"
      def weigh(word) = "\#{word}!"
      def seat=(value)
        @seat = value
      end

      def go = weigh("a")
      def sit(row) = (self.seat = 1)
    end
  RUBY
  TASK = ->(call, name = "name + \"=\"") { "def wipe(rows, name)\n  rows.each { |row| row.send(#{name}, nil) }\nend\ntask(:sweep) { #{call} }\n" }

  # What the parameters of weigh and seat= take.
  def taken(files)
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      { "app/models/desk.rb" => DESK, **files }.each { |path, text| Probe.write(dir, path, text) }
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters").select { _1["owner"] == "::Desk" }
      rows.to_h { [_1["method"], _1["type"] || _1["reason"].to_s[/names its method|may hand it a hash/] || _1["reason"]] }.slice("weigh", "seat=")
    end
  end

  OPEN = { "weigh" => "names its method", "seat=" => "names its method" }.freeze
  { "every_caller_writes_a_string" => [{ "lib/tasks/data.rake" => TASK.("wipe(Order.all, \"note\")") }, { "weigh" => "::String", "seat=" => "names its method" }],
    "a_caller_writes_none" => [{ "lib/tasks/data.rake" => TASK.("wipe(Order.all, ENV[\"NAME\"])") }, OPEN],
    "another_send_stands_on_the_line" => [{ "lib/tasks/data.rake" => TASK.("wipe(Order.all, \"note\")", "name + \"=\", rows.first.send(ENV[\"NAME\"], 1)") }, { "weigh" => "names its method", "seat=" => "may hand it a hash" }],
    "a_binding_may_write_the_name" => [{ "lib/tasks/data.rake" => TASK.("wipe(Order.all, \"note\")"), "app/models/late.rb" => "class Late\n  def go(&block) = block.binding.local_variable_set(:name, ENV[\"NAME\"])\nend\n" }, OPEN] }.each do |name, (files, types)|
    define_method("test_#{name}") do
      Shop.require!(self)
      assert_equal types, taken(files)
    end
  end
end
