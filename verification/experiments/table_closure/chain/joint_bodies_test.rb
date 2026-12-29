# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_bodies"

class JointBodiesTest < Minitest::Test
  def test_expression_identity_in_unique_method_body
    scan = Chain::JointBodies.new
    scan.scan(Prism.parse("class Shop; def a; price; end; def b; price; end; end").value)
    a,b = scan.defs.keys
    edges = %i[expression external_call external_call].map { |s| Chain::Edge.new(:return,nil,nil,s,[],nil) }
    contexts = {}.compare_by_identity
    edges.zip([a,a,b]).each { |e,k| contexts[e] = [k,scan.defs[k].first.body.body.first] }
    scan.instance_variable_set(:@body_contexts,contexts)
    assert_equal :same, scan.body_overlap(edges.take(2))
    assert_equal :partial, scan.body_overlap(edges)
    assert_equal :separate, scan.body_overlap([edges.first,edges.last])
    contexts[edges.last][0] = a
    assert_equal :unknown, scan.body_overlap(edges)
  end
end
