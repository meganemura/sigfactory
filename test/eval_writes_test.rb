# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"

class EvalWritesTest < Minitest::Test
  def test_macro_body_is_still_scanned
    key = "SIGFACTORY_EVAL_WRITES"
    previous = ENV[key]
    src = <<~'SOURCE'
      class Parcel
        def self.build(name)
          class_eval "def #{name} = @label"
        end
        build :title
      end
    SOURCE
    scan = ->(text) { Sigfactory::Workspace.variable_sets({ "parcel.rb" => text }) }
    ENV[key] = "0"
    assert_equal "parcel.rb:3", scan.call(src)[1]
    ENV[key] = "1"
    assert_nil scan.call(src)[1]
    assert_equal({ "@label" => "parcel.rb:3" }, scan.call(src.sub("@label", "(@label = 1)"))[0])
    [
      src.sub(":title", "name"),
      src.sub("build(name)", "build(name, other: (name = :changed))"),
      src.sub("build :title", "build :title; build(*args)"),
      src.sub("build :title", "build :title; alias_method :copy, :build"),
      src.sub("build :title", "build :title; method(:build)"),
      src.sub(":title", '"title"'),
      src.sub(":title", ":title; build :more"),
      src.sub("class_eval", "name = :other; class_eval"),
      src.sub('#{name}', '#{name.upcase}'),
      src.sub("@label", "instance_variable_set(which, 1)"),
      src.sub("def #", "run; def #"),
      src.sub("@label", "("),
      src.sub("build :title", "build :title; send(selector, :other)")
    ].each { |text| refute_nil scan.call(text)[1], text }
  ensure
    ENV[key] = previous
  end
end
