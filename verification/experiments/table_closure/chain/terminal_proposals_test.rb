# frozen_string_literal: true

require "minitest/autorun"
require_relative "terminal_proposals"

class TerminalProposalsTest < Minitest::Test
  def test_ambiguous_receiver_requires_agreement
    screen = Chain::TerminalProposals
    edge = Chain::Edge.new(:return,"root",nil,nil,[:free_result],nil)
    calls = [["root",%w[first to_s]],["other",%w[last]]]
    assert_equal :scalar,screen.proposal(screen.terminal(edge,calls))
    calls << ["root",%w[last to_s]]
    assert_equal "to_s",screen.terminal(edge,calls)
    calls << ["root",%w[empty?]]
    assert_equal :unmapped,screen.proposal(screen.terminal(edge,calls))
    assert_equal :boolean,screen.proposal("empty?")
    assert_equal :other,screen.proposal("fetch")
  end
end
