# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# A zoned time holds its time in @time and @utc, and what created_at.hour
# gives is what that time gives. Each test hands Workspace#written_variables
# one text and asks whether it may write one of the two on a zoned time.
# Many classes of an application have a @time of their own, which is another
# object's.
class ZonedVariablesTest < Minitest::Test
  ZONED = "ActiveSupport::TimeWithZone"
  MEMBERS = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activesupport/zoned_reads") }.flat_map(&:typed)
  HOUR = Sigfactory::Contracts.shipped.select { _1.name == "activesupport/zoned_reads: #{ZONED}#hour" }

  # The names of the two variables that the text may write there.
  def written(text, path: "app/models/late.rb")
    Dir.mktmpdir do |root|
      full = File.join(root, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text)
      Sigfactory::Workspace.new(root, contracts: HOUR).send(:written_variables, path.start_with?("app/") ? [path] : [], Shop.facts).keys & %w[@time @utc]
    end
  end

  # before? and after? give a bool whatever the time is, or raise.
  def test_each_method_that_reads_the_time_names_both_variables
    assert_equal %w[after? before?], MEMBERS.reject { _1.variables == %w[@time @utc] }.map(&:name).sort
  end

  def test_a_write_on_a_zoned_time_in_plain_sight_takes_the_type_away
    {
      "def go(at) = at.instance_variable_set(:@time, 1)" => ["@time"],
      "def go(at) = at.instance_variable_set('@utc', 1)" => ["@utc"],
      "def go(at) = at.send(:instance_variable_set, :@utc, 1)" => ["@utc"],
      "def go(at) = at.instance_eval { @time = 1 }" => ["@time"],
      "def go(at) = at.instance_exec(1) { |one| @utc ||= one }" => ["@utc"],
      "#{ZONED}.class_eval { def keep(one) = @time = one }" => ["@time"],
      "class #{ZONED}\n  def keep(one)\n    @time, @utc = one\n  end\nend" => %w[@time @utc],
      "#{ZONED}.attr_writer :time" => ["@time"],
      "#{ZONED}.class_eval { attr_accessor :utc }" => ["@utc"],
      "module Odd\n  def keep(one) = @time = one\nend\n#{ZONED}.include(Odd)" => ["@time"],
      "def go(at) = %w[time].each { at.instance_variable_set(\"@\#{_1}\", 1) }" => ["@time"]
    }.each { |text, names| assert_equal names, written(text).sort, text }
    assert_equal ["@time"], written("def go(at) = at.instance_variable_set(:@time, 1)", path: "lib/tasks/odd.rake")
  end

  def test_a_variable_of_an_object_of_the_apps_own_keeps_the_type
    [
      "class Late\n  def initialize = @time = Time.now\nend",
      "class Late\n  attr_accessor :time, :utc\nend",
      "class Late < ApplicationRecord\n  def stamp = @time = Time.now\nend",
      "class Late\n  def at(name, value) = instance_variable_set(\"@\#{name}\", value)\nend",
      "def go(at) = at.instance_variable_get(:@time)"
    ].each { |text| assert_empty written(text), text }
  end
end
