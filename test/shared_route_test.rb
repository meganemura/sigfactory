# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/workspace"

class SharedRouteTest < Minitest::Test
  Space = Data.define(:name, :kind, :includes, :prepends)
  Patch = Data.define(:name, :ancestors)
  Facts = Data.define(:namespaces, :outside, :patches, :expansions)
  Member = Data.define(:method_name)

  class Workspace < Sigfactory::Workspace
    attr_accessor :sources

    def other_texts(*) = sources
  end

  def test_an_object_can_gain_a_route_reader_through_another_module
    workspace = Workspace.new(Dir.pwd)
    4.times do |depth|
      names = ["RouteReader", *Array.new(depth) { |i| "Shared#{i}" }]
      mods = names.map.with_index { |name, i| Space.new(name, "module", i.zero? ? [] : [names[i - 1]], []) }
      facts = Facts.new(mods, [], [Patch.new("OrdersController", names.reverse)],
                        { "route_parameters" => [{ "controller" => "RouteReader" }] })
      source = names.map.with_index do |name, i|
        "module #{name}; #{i.zero? ? '' : "include #{names[i - 1]}"}; end"
      end
      source << "class OrdersController; include #{names.last}; end"
      handed = ["extend(M)", "obj.extend(M)", "Class.new.include(M)", "other = M", "def run = Object.new.extend(M)"]
      kept = ["puts :ok", "# extend(M)", "class Other; end", "obj.extend(Unrelated)"]
      (handed + kept).each do |code|
        workspace.sources = { "app.rb" => source.join("\n"), "extra.rb" => code.gsub(/\bM\b/, names.last) }
        found = workspace.send(:handed_concerns, [Member.new("RouteReader#params")], facts)
        expected = handed.include?(code) ? { "RouteReader#params" => "extra.rb" } : {}
        assert_equal expected, found, workspace.sources.inspect
      end
    end
  end
end
