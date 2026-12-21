# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "concern_trace"

class ConcernTraceTest < Minitest::Test
  Probe = VerifiedChanges::ConcernTrace
  SRC = <<~RUBY
    module Tracing
      extend ActiveSupport::Concern
      included do
        before_action :first
        register { :opaque }
        prepend_before_action :last, only: :show
      end
    end
    class Parent < ActionController::Base
      include Tracing
    end
    class Child < Parent
    end
  RUBY

  def test_count_declarations_once
    Dir.mktmpdir do |root|
      dir = File.join(root, "app/controllers")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "sample.rb"), SRC)
      report = Probe.report(root)
      assert_equal 2, report[:affected_names]
      assert_equal 1, report[:distinct_first_blocks]
      assert_equal 2, report[:known_declarations]
      assert_equal({ block_macro: 1 }, report[:gaps])
      assert_equal 2, Probe.inventory_includes(root)[:counts]["unsupported included declarations"]
    end
  end

  def test_keep_positions_and_duplicates
    nodes = Prism.parse("before_action :x; register; before_action :x").value.statements.body
    trace = Probe.project_statements(nodes)
    assert_equal ["x", nil, "x"], trace.map { _1&.at(1) }
    Probe.verify_traces([trace, trace.compact, [], [nil]])
  end
end
