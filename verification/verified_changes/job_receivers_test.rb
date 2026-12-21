# frozen_string_literal: true

require "minitest/autorun"
require_relative "job_receivers"

class JobReceiversTest < Minitest::Test
  Probe = VerifiedChanges::JobReceivers

  def origin(lines)
    tree = Prism.parse("class Example; def f; #{lines}; end; end")
    assert tree.success?
    GeneratedConstructors.walk(tree.value) do |node, parents|
      next unless node.is_a?(Prism::CallNode) && node.name == :perform_later
      return Probe.origin(node, parents, :Item)
    end
    flunk
  end

  def test_sources
    send_call = "Job.perform_later(@item)"
    assert_equal :matching_constant, origin("@item = Item.new; #{send_call}")
    assert_equal :different_constant, origin("@item = Other.new; #{send_call}")
    assert_equal :indirect, origin("@item = scope.new; #{send_call}")
    assert_equal :ambiguous_write, origin("@item = Item.new; @item = nil; #{send_call}")
    assert_equal :ambiguous_write, origin("#{send_call}; @item = Item.new")
    assert_equal :ambiguous_write, origin("@item = Item.new if ready; #{send_call}")
    assert_equal :unsupported, origin("Job.perform_later(*items)")
  end

  def test_paths
    Probe.verify_jobs([0, 1])
  end
end
